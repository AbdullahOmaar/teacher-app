-- ============================================================================
-- 0086 — إلغاء فاتورة صادرة (MR-D29 — Zain batch 5، edit/delete/archive):
-- الفاتورة الصادرة لم يكن لها أي مسار إلغاء/حذف/تعديل. هذه المهاجرة تضيف
-- مسار «إلغاء» صريحاً بلا حذف صامت للسجل المحاسبي:
--
-- • أعمدة جديدة على invoices: ‏status ('issued' | 'voided') +
--   ‏voided_at + ‏void_reason (السبب إلزامي في الـRPC).
-- • القيد الفريد الكامل يستبدل بمؤشر جزئي على الصادرة فقط
--   ‏(WHERE status = 'issued') — فإلغاء فاتورة يفتح إعادة الإصدار
--   لنفس (المدرس، الطالب، المجموعة، الشهر) بلا تعارض.
-- • view ‏invoice_balances يُعاد بناؤه بنفس الأعمدة التسعة وبنفس
--   ترتيبها (الأعمدة الجديدة مُلحقة في النهاية حتى يبقى
--   ‏CREATE OR REPLACE صالحاً بلا DROP): الفاتورة الملغاة تتصفّر
--   (إجمالي/مدفوع/رصيد = 0) فتخرج من المستحقات تلقائياً.
-- • RPC ‏void_invoice(p_invoice_id, p_reason): ‏security definer
--   بـsearch_path مثبّت + حارس is_teacher_owner؛ يرفض: فاتورة غائبة،
--   فاتورة ملغاة أصلاً، فاتورة عليها دفعات (المدفوع > 0 — اعكس
--   الدفعات أولاً)، سبب فارغ. الإلغاء نهائي ومسجَّل في activity_log
--   بحدث 'invoice_voided' (يُضاف لقائمة CHECK في 0064 — آخر استبدال
--   للقيد — حرفياً بلا أي تغيير آخر).
--
-- حدود موثقة (لا تغيير سلوك خارجها):
-- • الفاتورة الصادرة سجل محاسبي ثابت — لا تعديل سعر ولا إعادة
--   تسعير (MR-D30 — الحل واجهة فقط: تلميح في نموذج المجموعة).
-- • لا أثر رجعي: كل الفواتير القائمة تبقى 'issued'.
-- • المدفوع يُحسب بمجموع كل صفوف الدفعات بلا فلتر (مرآة الـview):
--   دفعة مُعكَسَة + صفها السالب = صفر — فإلغاء فاتورة دُفعت ثم
--   عُكست دفعاتها بالكامل مسموح.
-- • generateInvoices يستثني الملغاة من فحص «صادرة بالفعل» (تغيير
--   عميل في apiGenerate — المهاجرة لا تمس توليد الفواتير).
-- ============================================================================

-- ── أعمدة الحالة على invoices ──────────────────────────────────────────────
alter table public.invoices
  add column if not exists status text not null default 'issued'
    check (status in ('issued', 'voided')),
  add column if not exists voided_at timestamptz,
  add column if not exists void_reason text;

-- ── القيد الفريد: من كامل إلى جزئي (الصادرة فقط) ───────────────────────────
do $$
begin
  if exists (
    select 1 from pg_constraint
    where conname = 'invoices_teacher_id_student_id_group_id_period_month_key'
  ) then
    alter table public.invoices
      drop constraint invoices_teacher_id_student_id_group_id_period_month_key;
  end if;
end $$;

create unique index if not exists invoices_issued_unique
  on public.invoices (teacher_id, student_id, group_id, period_month)
  where status = 'issued';

-- ── view ‏invoice_balances: الملغاة تتصفّر + الأعمدة الجديدة في النهاية ────
create or replace view public.invoice_balances with (security_invoker = true) as
select
  i.id as invoice_id,
  i.teacher_id,
  i.student_id,
  i.group_id,
  i.period_month,
  case when i.status = 'voided' then 0 else coalesce(l.total, 0) end as total,
  case when i.status = 'voided' then 0 else coalesce(p.paid, 0) end as paid,
  case when i.status = 'voided' then 0
    else coalesce(l.total, 0) - coalesce(p.paid, 0) end as balance,
  (case when i.status = 'voided' then 0
    else coalesce(l.total, 0) - coalesce(p.paid, 0) end) <= 0 as is_paid,
  i.status,
  i.voided_at,
  i.void_reason
from public.invoices i
left join (select invoice_id, sum(amount) as total from public.invoice_lines group by invoice_id) l on l.invoice_id = i.id
left join (select invoice_id, sum(amount) as paid from public.payments group by invoice_id) p on p.invoice_id = i.id;

-- ── RPC ‏void_invoice ──────────────────────────────────────────────────────
create or replace function public.void_invoice(
  p_invoice_id uuid,
  p_reason text
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_teacher_id uuid;
  v_status text;
  v_paid numeric(12,2);
begin
  if p_invoice_id is null then
    raise exception 'invoice_not_found';
  end if;
  if p_reason is null or btrim(p_reason) = '' then
    raise exception 'void_reason_required';
  end if;

  select teacher_id, status into v_teacher_id, v_status
  from public.invoices
  where id = p_invoice_id;

  if v_teacher_id is null then
    raise exception 'invoice_not_found';
  end if;
  -- الحارس يعمل أيضاً عند غياب auth.uid() (نمط 0026): ‏NULL = uuid
  -- يعطي NULL، وIF NULL لا يرفع — فالفحص الصريح للغياب إلزامي هنا.
  if auth.uid() is null or not public.is_teacher_owner(v_teacher_id) then
    raise exception 'not_invoice_owner';
  end if;
  if v_status = 'voided' then
    raise exception 'invoice_already_voided';
  end if;

  select coalesce(sum(amount), 0) into v_paid
  from public.payments
  where invoice_id = p_invoice_id;

  if v_paid > 0 then
    raise exception 'invoice_has_payments';
  end if;

  update public.invoices
  set status = 'voided',
      voided_at = now(),
      void_reason = btrim(p_reason)
  where id = p_invoice_id;
end;
$$;

-- ── حدث التدقيق 'invoice_voided' في activity_log ──────────────────────────
-- القائمة الحية هي قائمة 0064 حرفياً (آخر استبدال للقيد) + الحدث الجديد
-- فقط — لا إضافة ولا حذف غيره: أي قائمة أخرى كانت ستسقط أحداثاً يسجّلها
-- التطبيق اليوم (مثلاً 'student_unarchived' من setStudentPaused).
do $$
begin
  if exists (
    select 1 from pg_constraint
    where conname = 'activity_log_event_type_check'
  ) then
    alter table public.activity_log drop constraint activity_log_event_type_check;
  end if;
end $$;

alter table public.activity_log
  add constraint activity_log_event_type_check
  check (event_type in (
    'payment_created', 'payment_voided',
    'invoice_created', 'invoice_voided', 'invoices_generated',
    'attendance_saved',
    'member_invited', 'member_joined', 'member_removed',
    'member_invite_cancelled', 'member_permissions_updated',
    'member_suspended', 'member_reactivated',
    'proof_approved', 'proof_rejected',
    'student_deleted', 'student_archived', 'student_unarchived',
    'group_deleted', 'group_archived', 'group_unarchived',
    'cashbox_closed'
  ));
