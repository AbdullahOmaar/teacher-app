-- ===========================================================================
-- 0142 — تاريخ استحقاق للفاتورة (OS-116)
--
-- المشكلة: جدول invoices فيه period_month بس (0001_init.sql:380). الشاشة
-- وقايمة الفواتير وتفاصيل الفاتورة وبوابة ولي الأمر كلهم بيعرضوا الشهر من
-- غير أي تاريخ استحقاق — فولي الأمر مش عارف الفاتورة مستحقة امتى.
--
-- القرار: تاريخ الاستحقاق = آخر يوم في شهر الفاتورة، افتراضيًا. عمود
-- due_date بياخد القيمة دي تلقائيًا عند الإدخال لو محددهاش حد، وبيبقى
-- قابل للتعديل لاحقًا (فاتورة بشروط مختلفة) من غير ما يتغيّر period_month.
--
-- ملاحظات تنفيذ:
-- • الهجرة دي **متشغّلتش** من وكيل البناء — التنفيذ على لينة النشر.
-- • الـbackfill بيحسب آخر يوم الشهر بدقة (date_trunc + interval '1 month
--   - 1 day') عشان فبراير والسنين الكبيسة.
-- • التريجر BEFORE INSERT OR UPDATE، وبيملأ بس لو due_date فاضي — أي قيمة
--   متسجلة بتفضل زي ما هي.
-- ===========================================================================

alter table public.invoices
  add column if not exists due_date date;

-- آخر يوم في شهر الفاتورة
create or replace function public.invoices_set_due_date()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  if new.due_date is null then
    new.due_date := (date_trunc('month', new.period_month)::date + interval '1 month - 1 day')::date;
  end if;
  return new;
end $$;

-- ملاحظة صلاحيات: **مفيش revoke هنا عن قصد.** دالة تريجر بترجع trigger ومش
-- مكشوفة على PostgREST (مش هتتقدر تتنادي من الـAPI)، فسحب EXECUTE مش
-- بيضيف أمان — وبيخاطر بمنع الإطلاق نفسه لو أي مسار بيفحص الصلاحية عند
-- التنفيذ. العمود نفسه محمي بسياسات RLS القائمة على invoices.

drop trigger if exists trg_invoices_set_due_date on public.invoices;
create trigger trg_invoices_set_due_date
  before insert or update of period_month, due_date on public.invoices
  for each row execute function public.invoices_set_due_date();

-- backfill الموجود
update public.invoices
   set due_date = (date_trunc('month', period_month)::date + interval '1 month - 1 day')::date
 where due_date is null;

alter table public.invoices
  alter column due_date set not null;

create index if not exists invoices_due_date_idx on public.invoices (due_date);

-- ---------------------------------------------------------------------------
-- التوافق مع الإصدار القديم (الهجرة تتطبق **قبل** الكود):
-- • العمود بيضاف nullable من غير default → أي INSERT قديم بيكمل.
-- • التريجر بيملأ due_date لأي صف جديد، فـ`set not null` بعد الـbackfill
--   مضمون ما يفشلش على أي إدخال لاحق.
-- • القراءات القديمة بتتجاهل العمود الزيادة (select صريح أو mapping).
-- • الهجرة كلها في معاملة واحدة: backfill ثم not null ذرّيين.
-- • الحالة الوحيدة اللي التريجر مش بيغطيها: إدخال بيتخطى التريجرات
--   (COPY أو session_replication_role=replica) — مش موجود في مسارات التطبيق.
-- ---------------------------------------------------------------------------
-- نهاية 0142 — تاريخ استحقاق الفاتورة (OS-116)
