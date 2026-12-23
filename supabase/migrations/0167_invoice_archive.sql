-- ===========================================================================
-- تطبيق المدرس — 0167_invoice_archive.sql
-- أرشفة الفواتير (طلب المالك 2026-12-18): الفاتورة المؤرشفة تختفي من
-- القائمة الافتراضية ومن الإجماليات، ويظل سجلها المالي كاملاً في
-- invoices / invoice_lines / payments. **لا حذف ولا تعديل لأي مبلغ.**
--
-- النطاق صغير بقصد (قاعدة الداتابيز على حد الخطة — بودي 2026-12-18):
--   • عمود واحد على invoices (archived_at، null = غير مؤرشفة).
--   • إعادة إنشاء view ‏invoice_balances بنفس تعريف 0086 حرفياً + عمود
--     archived_at فقط — القراءة المتسامحة في التطبيق تتخطى العمود لو
--     المهاجرة لسه ما اشتغلتش.
--   • دالة واحدة set_invoice_archived(uuid, boolean) بحارس المالك.
-- المهاجرة idempotent: كل عبارة تقبل التشغيل أكثر من مرة.
-- ===========================================================================

alter table public.invoices
  add column if not exists archived_at timestamptz;

comment on column public.invoices.archived_at is
  'وقت أرشفة الفاتورة — null = ظاهرة. الأرشفة تخفيها من القوائم والإجماليات ولا تحذف أي صف مالي.';

-- فهرس جزئي: استعلامات «المؤرشفة» فقط، وبلا كلفة على الفواتير الحية
create index if not exists invoices_archived_idx
  on public.invoices (teacher_id, archived_at)
  where archived_at is not null;

-- نفس تعريف 0086 حرفياً + archived_at — بلا أي تغيير في حساب المبالغ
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
  i.void_reason,
  i.archived_at
from public.invoices i
left join (select invoice_id, sum(amount) as total from public.invoice_lines group by invoice_id) l on l.invoice_id = i.id
left join (select invoice_id, sum(amount) as paid from public.payments group by invoice_id) p on p.invoice_id = i.id;

-- ── RPC ‏set_invoice_archived ─────────────────────────────────────────────
-- الأرشفة/إلغاء الأرشفة للمالك وحده (نفس نمط void_invoice في 0086):
-- search_path مثبّت + حارس is_teacher_owner + فحص صريح لغياب auth.uid().
-- إلغاء الأرشفة يعيد الفاتورة كما كانت: archived_at = null فقط.
create or replace function public.set_invoice_archived(
  p_invoice_id uuid,
  p_archived boolean
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_teacher_id uuid;
begin
  if p_invoice_id is null then
    raise exception 'invoice_not_found';
  end if;

  select teacher_id into v_teacher_id
  from public.invoices
  where id = p_invoice_id;

  if v_teacher_id is null then
    raise exception 'invoice_not_found';
  end if;
  -- الحارس يعمل أيضاً عند غياب auth.uid() (نمط 0026)
  if auth.uid() is null or not public.is_teacher_owner(v_teacher_id) then
    raise exception 'not_invoice_owner';
  end if;

  update public.invoices
  set archived_at = case
        when p_archived then coalesce(archived_at, now())
        else null
      end
  where id = p_invoice_id;
end;
$$;

revoke all on function public.set_invoice_archived(uuid, boolean) from public;
grant execute on function public.set_invoice_archived(uuid, boolean) to authenticated;
