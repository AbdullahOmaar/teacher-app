-- ============================================================================
-- 0080 — حارس عدم تكرار الدفعة + حدّ معقول لتاريخها (دفعة تست زين ٥،
-- 2026-11-28 — عيوب MR-D12/D13/D14/D18 على بناء الديمو de221a9):
-- • MR-D12 (عالية): ٣ ضغطات سريعة على زر تسجيل الدفعة أنشأت ٣ دفعات
--   بجنيه (إيصالات 2026-0093 لحد 0095). زرّ الواجهة يُقفل أثناء الحفظ،
--   لكن الضمان الصلب هنا: مفتاح عدم تكرار (idempotency key) يولّده العميل
--   لكل محاولة تسجيل، وقيد فرادة (teacher_id, idempotency_key) يرفض أي
--   إدراج ثانٍ بنفس المفتاح — بما فيه سباق ضغطتين متزامنتين أو إعادة
--   إرسال بعد انقطاع الشبكة. إعادة الإرسال بنفس المفتاح تعيد الدفعة
--   القائمة نفسها من طبقة العميل (بلا إدراج جديد وبلا حرق رقم إيصال).
-- • MR-D13: دفعة بتاريخ 31/12/2099 قُبلت. تريجر قبل الإدراج يرفض أي
--   دفعة (غير عكسية) بتاريخ أبعد من الغد — الحدّ «اليوم + يوم» سماح
--   لفرق المنطقة الزمنية بين جهاز المدرس (القاهرة) وقاعدة البيانات
--   (UTC): دفعة «النهاردة» بتوقيت القاهرة قد تكون «بكرة» بتوقيت UTC.
-- • MR-D14: مبلغ صفر — محظور أصلاً بقيد CHECK (amount <> 0) في 0001
--   وبرفض العميل؛ لا حاجة لقيد جديد هنا.
-- • MR-D18: عكس دفعة بتاريخ مستقبلي كان يُسجَّل بتاريخ اليوم فيجعل
--   «المحصّل النهاردة» سالباً. العكس يحمل تاريخ الدفعة الأصلية (تغيير
--   عميل في voidPayment) — لذلك التريجر يُعفي صفوف العكس
--   (reverses_payment_id IS NOT NULL) من حدّ التاريخ، وإلا رفض العكس
--   نفسه. لا أثر رجعي: صفوف الدفعات المستقبلية الموجودة أصلاً (دفعات
--   اختبار زين على الديمو) تبقى كما هي — التريجر يحكم الإدراجات
--   الجديدة فقط، تماماً مثل 0078.
--
-- لماذا الدالة ليست security definer (نمط 0078): الدالة لا تُستدعى إلا
-- عبر الـtrigger عند INSERT في payments — وهو إدراج مقيَّد أصلاً
-- بسياسات RLS (مالك الفاتورة فقط) — ولا تُرجع أي بيانات ولا تعدّل إلا
-- الصف الجاري إدراجه (RETURN NEW أو RAISE). لا منح تنفيذ إضافي ولا أسرار.
-- ============================================================================

alter table public.payments
  add column if not exists idempotency_key text;

create unique index if not exists payments_teacher_idempotency_key_uidx
  on public.payments (teacher_id, idempotency_key)
  where idempotency_key is not null;

create or replace function public.check_payment_date_plausible()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  -- العكس (صف سالب مرتبط بأصلية) يُعفى: تاريخه تاريخ الأصلية نفسها
  -- (MR-D18) — وقد يكون مستقبلياً لدفعات سُجّلت قبل هذا الحدّ.
  if new.reverses_payment_id is not null then
    return new;
  end if;

  -- التاريخ أبعد من الغد مرفوض برسالة عربية صريحة. الحدّ «اليوم + يوم»
  -- سماح لفرق المنطقة الزمنية (القاهرة UTC+2 مقابل UTC في القاعدة).
  if new.paid_on > current_date + interval '1 day' then
    raise exception 'تاريخ الدفعة لا يكون في المستقبل';
  end if;
  return new;
end;
$$;

drop trigger if exists trg_payments_date_guard on public.payments;
create trigger trg_payments_date_guard
  before insert on public.payments
  for each row execute function public.check_payment_date_plausible();
