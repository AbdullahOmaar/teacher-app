-- 0167_down — إلغاء أرشفة الفواتير
-- الترتيب مهم: نرجّع الـview لتعريف 0093 الأول (بيقرأ archived_at)،
-- بعدين نشيل الـRPC والفهرس والعمود.
begin;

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
left join lateral (
  select sum(amount) as total
  from public.invoice_lines
  where invoice_id = i.id
) l on true
left join lateral (
  select sum(amount) as paid
  from public.payments
  where invoice_id = i.id
) p on true;

drop function if exists public.set_invoice_archived(uuid, boolean);
drop index if exists public.invoices_archived_idx;
alter table public.invoices drop column if exists archived_at;
commit;
