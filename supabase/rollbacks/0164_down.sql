-- ============================================================================
-- rollback 0164 — رجوع فوري لحالة 0050 (إشعار على كل فاتورة جديدة)
-- يُنفَّذ فقط لو 0164 سبّب مشكلة: يعيد الدالة القديمة ويشيل trigger السطور.
-- ============================================================================
begin;

drop trigger if exists invoice_lines_guardian_notify_trg on public.invoice_lines;
drop function if exists public.guardian_notify_on_invoice_lines();
drop function if exists public.guardian_sync_invoice_notification(uuid);

-- التعريف الأصلي حرفياً من 0050_guardian_notification_ladder.sql
create or replace function public.guardian_notify_on_invoice()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_guardian_id uuid;
begin
  begin
    select gs.guardian_id into v_guardian_id
    from public.guardian_students gs
    where gs.teacher_id = new.teacher_id
      and gs.student_id = new.student_id
    limit 1;

    insert into public.guardian_notifications
      (teacher_id, student_id, guardian_id, session_id, kind, event_at, invoice_id)
    values
      (new.teacher_id, new.student_id, v_guardian_id, null, 'invoice_issued', now(), new.id)
    on conflict (invoice_id, kind) where invoice_id is not null do nothing;
  exception when others then
    null;
  end;
  return new;
end $$;

revoke execute on function public.guardian_notify_on_invoice() from public, anon, authenticated;

commit;
