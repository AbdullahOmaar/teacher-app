-- ============================================================================
-- 0139 — إشعار «فاتورة جديدة» ما يفضلش على فاتورة ملغاة (D146).
-- ----------------------------------------------------------------------------
-- العيب: بوابة ولي الأمر كانت بتفضل تعرض «فاتورة جديدة» لفواتير اتلغت
-- (زين: إشعارين لطالب TEST-QA3). السبب إن الإشعار بيتولد مرة واحدة على
-- إنشاء الفاتورة (0050، trigger invoices_guardian_notify_trg) ومحدش
-- بيشيله لما الفاتورة تتلغي، والبوابة بتقرأ guardian_notifications زي ما هي.
--
-- الحل: trigger على تحديث حالة الفاتورة — لما تتحول لـ 'voided' يتحذف
-- إشعار الفاتورة دي. الحذف آمن: التنبيه مالوش أي قيمة بعد الإلغاء،
-- وسجل الحدث نفسه محفوظ في activity log (payment_voided / invoice_voided).
-- ومعه تنظيف لمرة واحدة للإشعارات القديمة اللي اتبعتت قبل المهاجرة.
--
-- ⛔ قاعدة تجميد الفيز (أمر مالك 2026-11-25): مهاجرة كود فقط — لا تُطبَّق
-- على أي قاعدة إلا عند البوابة.
-- ترتيب التطبيق: بعد 0132 (سياسة الاحتفاظ) و0124 (عمود status).
-- ============================================================================

create or replace function public.invoices_drop_voided_notifications()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.status = 'voided' and old.status is distinct from 'voided' then
    delete from public.guardian_notifications
    where invoice_id = new.id
      and kind = 'invoice_issued';
  end if;
  return new;
end $$;

drop trigger if exists invoices_drop_voided_notifications_trg on public.invoices;
create trigger invoices_drop_voided_notifications_trg
  after update of status on public.invoices
  for each row execute function public.invoices_drop_voided_notifications();

-- تنظيف لمرة واحدة: إشعارات فواتير ملغاة موجودة بالفعل
delete from public.guardian_notifications n
using public.invoices i
where n.invoice_id = i.id
  and n.kind = 'invoice_issued'
  and i.status = 'voided';
