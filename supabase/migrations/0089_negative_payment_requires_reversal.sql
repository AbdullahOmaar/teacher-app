-- ============================================================================
-- 0089 — الدفعة السالبة لازم ترتبط بعكس صالح (عيب MR-D50 — جولة رفعت 3،
-- 2026-11-29، بناء 22:18:26Z): إدراج خام POST /rest/v1/payments بمبلغ
-- −50 ومن غير reverses_payment_id اتقبل (201) ونقّص مدفوع فاتورة مسددة
-- من 300 لـ250. باقي حسم D1 سليم (الزايد والمكرر ونفس مفتاح عدم التكرار
-- والكتابة لغير المالك كلها اترفضت) — دي الثغرة الأضيق الباقية.
--
-- القاعدة (تريجر قبل الإدراج على payments):
-- • دفعة موجبة: بلا تغيير (يحكمها تريجر 0078).
-- • دفعة سالبة: تُقبل فقط إن كان reverses_payment_id مضبوطاً ويشير
--   لدفعة أصلية موجودة لنفس المدرس ونفس الفاتورة، وبمبلغ يساوي مبلغ
--   الأصلية تماماً (العكس الكامل — المنتج الشرعي الوحيد للدفعات
--   السالبة هو voidPayment). أي دفعة سالبة بلا رابط، أو برابط مكسور،
--   أو لفاتورة/مدرس آخرين، أو بمبلغ غير مطابق تُرفض برسالة عربية.
-- • قيد فرادة جزئي على reverses_payment_id: عكس واحد فقط لكل أصلية
--   (يمنع عكس الأصلية مرتين من الـAPI الخام). آمن على الديمو: لا
--   صفين سالبين يشتركان في نفس الرابط أصلاً (تحقق 2026-11-29).
-- • قفل صف الأصلية FOR UPDATE: يسرّع عكسين متزامنين لنفس الأصلية
--   (نمط 0078 نفسه) فيسقط السباق على قيد الفرادة لا على رصيد خاطئ.
--
-- توافق الاستيراد (النسخ الاحتياطي): الاستيراد كان يُدخل العكسية
-- برابطها فارغاً مؤقتاً ثم يصلحه في المرور الثاني — وهذا الإدراج
-- المؤقت سالب بلا رابط فيرفضه التريجر الجديد. لذلك importBackup
-- (نفس الدفعة) يرتّب صفوف الدفعات (الأصليات أولاً) ويحفظ الرابط
-- عندما تكون الأصلية في نفس النسخة أو موجودة أصلاً — فالعكسية تُدرج
-- برابطها الصحيح من أول مرة.
--
-- حدود موثقة (لا تغيير سلوك خارجها):
-- • لا أثر رجعي: الصف السالب غير المرتبط الموجود أصلاً على الديمو
--   (−50 — دليل MR-D50 نفسه) يبقى كما هو؛ التريجر يحكم الإدراجات
--   الجديدة فقط، تماماً مثل 0078/0080.
-- • لا فحص voided على الأصلية عمداً: الاستيراد يُدخل الأصلية
--   بعلامة voided=true كما في النسخة قبل عكسيتها، ففحص كهذا يكسر
--   الاستيراد؛ والعكس المزدوج مغطى بقيد الفرادة بدلاً منه.
-- • التحديث (UPDATE) لمبلغ دفعة قائم خارج النطاق: التطبيق لا يعدّل
--   مبالغ الدفعات أبداً (التصحيح بعكس سالب فقط) — أي UPDATE لمبلغ
--   سيكون إدراجاً مباشراً خارج التطبيق (سابقة 0078).
--
-- لماذا الدالة ليست security definer (نمط 0078/0080): الدالة لا تُستدعى
-- إلا عبر الـtrigger عند INSERT في payments — وهو إدراج مقيَّد أصلاً
-- بسياسات RLS (مالك الفاتورة فقط) — ولا تُرجع أي بيانات ولا تعدّل إلا
-- الصف الجاري إدراجه (RETURN NEW أو RAISE). لا منح تنفيذ إضافي ولا أسرار.
-- ============================================================================

create or replace function public.check_payment_negative_requires_reversal()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
declare
  v_orig_amount numeric(12,2);
  v_orig_teacher uuid;
  v_orig_invoice uuid;
  v_found boolean;
begin
  -- الموجب (والصفر — محظور أصلاً بقيد CHECK في 0001) بلا قيد هنا.
  if new.amount >= 0 then
    return new;
  end if;

  -- السالب بلا رابط أصلية مرفوض برسالة عربية صريحة.
  if new.reverses_payment_id is null then
    raise exception 'الدفعة السالبة لازم ترتبط بالدفعة الأصلية اللي بتعكسها';
  end if;

  -- قفل صف الأصلية: يسرّع العكس المتزامن لنفس الأصلية.
  select true, amount, teacher_id, invoice_id
    into v_found, v_orig_amount, v_orig_teacher, v_orig_invoice
    from public.payments
    where id = new.reverses_payment_id
    for update;
  if not coalesce(v_found, false) then
    raise exception 'الدفعة الأصلية المرتبطة غير موجودة';
  end if;

  -- الرابط لازم يكون لنفس المدرس ونفس الفاتورة.
  if v_orig_teacher <> new.teacher_id then
    raise exception 'الدفعة الأصلية المرتبطة مش لنفس المدرس';
  end if;
  if v_orig_invoice <> new.invoice_id then
    raise exception 'الدفعة الأصلية المرتبطة مش لنفس الفاتورة';
  end if;

  -- العكس الكامل فقط: المبلغ لازم يساوي مبلغ الأصلية تماماً.
  if new.amount <> -v_orig_amount then
    raise exception 'مبلغ العكس لازم يساوي مبلغ الدفعة الأصلية';
  end if;
  return new;
end;
$$;

-- عكس واحد فقط لكل دفعة أصلية (يمنع العكس المزدوج من الـAPI الخام).
create unique index if not exists payments_reverses_payment_id_uidx
  on public.payments (reverses_payment_id)
  where reverses_payment_id is not null;

drop trigger if exists trg_payments_negative_guard on public.payments;
create trigger trg_payments_negative_guard
  before insert on public.payments
  for each row execute function public.check_payment_negative_requires_reversal();
