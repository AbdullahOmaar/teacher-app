-- ============================================================================
-- 0164 — إشعار «فاتورة جديدة» لا يُنشأ لفاتورة إجماليها صفر أو سالب (QA-3)
-- ----------------------------------------------------------------------------
-- العيب (تقرير زين، جولة ٢/٣): ولي الأمر بيوصله إشعار «فاتورة جديدة»
-- بمبلغ صفر لمجموعة بالحصة قبل أي حضور. السبب: الدالة
-- guardian_notify_on_invoice (0050) بتُدرج إشعاراً على كل صف فاتورة جديد
-- بلا أي نظر للإجمالي — والفاتورة بتتولد صفر لأن مفيش حصص في الشهر لسه.
--
-- الإصلاح: الإشعار بقى مربوط بإجمالي الفاتورة مش بوجود صفها:
-- • invoices (insert): لا إشعار وقت الإنشاء — الصف لحظة إنشائه بلا سطور.
-- • invoice_lines (insert/update/delete): يُعاد حساب الإجمالي لنفس الفاتورة
--   ← إجمالي > 0: إشعار واحد (idempotent بالفهرس الجزئي القائم)؛
--   إجمالي <= 0 أو الفاتورة ملغاة: يُحذف أي إشعار قائم لنفس الفاتورة.
-- • الفاتورة الملغاة (0086) مستثناة صراحةً حتى لو تغيّرت سطورها بعد الإلغاء.
-- لا تغيير في شكل الإشعار ولا في جدول guardian_notifications ولا في أي RLS.
--
-- ملاحظة تنفيذ: لا يُطبَّق هذا الملف إلا بأمر المالك وبعد 0163.
-- ============================================================================
begin;

-- ── ١) مزامنة إشعار الفاتورة مع إجماليها ──────────────────────────────────
create or replace function public.guardian_sync_invoice_notification(p_invoice_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_inv public.invoices;
  v_total numeric(12,2);
  v_guardian_id uuid;
begin
  select * into v_inv from public.invoices where id = p_invoice_id;
  if not found then
    return;
  end if;

  -- الملغاة: لا إشعار مهما كانت سطورها
  if v_inv.status = 'voided' then
    delete from public.guardian_notifications
    where invoice_id = p_invoice_id and kind = 'invoice_issued';
    return;
  end if;

  select coalesce(sum(amount), 0) into v_total
  from public.invoice_lines
  where invoice_id = p_invoice_id;

  if v_total > 0 then
    select gs.guardian_id into v_guardian_id
    from public.guardian_students gs
    where gs.teacher_id = v_inv.teacher_id
      and gs.student_id = v_inv.student_id
    limit 1;

    insert into public.guardian_notifications
      (teacher_id, student_id, guardian_id, session_id, kind, event_at, invoice_id)
    values
      (v_inv.teacher_id, v_inv.student_id, v_guardian_id, null, 'invoice_issued', now(), v_inv.id)
    on conflict (invoice_id, kind) where invoice_id is not null do nothing;
  else
    delete from public.guardian_notifications
    where invoice_id = p_invoice_id and kind = 'invoice_issued';
  end if;
end $$;

revoke execute on function public.guardian_sync_invoice_notification(uuid) from public, anon, authenticated;

-- ── ٢) مسار الفواتير: مزامنة بدل الإدراج الأعمى ───────────────────────────
create or replace function public.guardian_notify_on_invoice()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  begin
    perform public.guardian_sync_invoice_notification(new.id);
  exception when others then
    -- fail-safe مقصود وموثّق (زي 0050): تنبيه فاشل لا يكسر إنشاء الفاتورة
    null;
  end;
  return new;
end $$;

revoke execute on function public.guardian_notify_on_invoice() from public, anon, authenticated;

-- ── ٣) مسار سطور الفاتورة: هو اللي بيقرّر الإشعار ─────────────────────────
create or replace function public.guardian_notify_on_invoice_lines()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  begin
    perform public.guardian_sync_invoice_notification(
      case when tg_op = 'DELETE' then old.invoice_id else new.invoice_id end
    );
  exception when others then
    null;
  end;
  return null;
end $$;

revoke execute on function public.guardian_notify_on_invoice_lines() from public, anon, authenticated;

drop trigger if exists invoice_lines_guardian_notify_trg on public.invoice_lines;
create trigger invoice_lines_guardian_notify_trg
  after insert or update or delete on public.invoice_lines
  for each row execute function public.guardian_notify_on_invoice_lines();

commit;
