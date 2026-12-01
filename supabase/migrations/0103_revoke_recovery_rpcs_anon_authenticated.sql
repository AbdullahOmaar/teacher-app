begin;

-- ============================================================================
-- 0103 — سحب EXECUTE على دالتي استرداد واتساب الداخليتين (0076) من
-- anon + authenticated (MR-D69 — قرار مدير #283).
--
-- المشكلة: مهاجرة 0076 وثّقت الدالتين «service_role فقط»
-- (REVOKE ALL FROM public + GRANT EXECUTE TO service_role) — لكن الـACL
-- الحي على الديمو فيه منح صريح لـanon وauthenticated على الدالتين
-- (مقروء من pg_proc) — وتشغيلة authz الجولة 4 (2026-12-01) أكدته
-- سلوكيًا: find_auth_user_id_by_phone_internal ترجع 200 للمجهول
-- وللمدرّس، وincrement_recovery_attempts_internal ترجع 200 للمدرّس.
-- فرضية الجذر: CREATE OR REPLACE بيحافظ على الـACL — الدالتان
-- اتطبقتا على الديمو بصيغة أقدم بمنح عام ولم يُعَد تشغيل
-- الـREVOKE/GRANT بتاع 0076 (المهاجرات بتشتغل مرة واحدة).
--
-- الإصلاح: REVOKE EXECUTE من anon + authenticated على الدالتين —
-- فيبقى التنفيذ لـpostgres + service_role بس زي ما 0076 موثّقة.
-- المنادِي الشرعي الوحيد (دالة Edge ‏send-whatsapp-recovery) بيستخدم
-- SUPABASE_SERVICE_ROLE_KEY (متحقق من الكود — index.ts:65) فالسحب
-- لا يكسره؛ ومفيش أي منادٍ عميل في الريبو (بحث كود — متحقق).
--
-- الأثر الأمني (MR-D69 — high): الدالة الأولى بدائية تعداد
-- (auth user id برقم الهاتف — كامنة على الديمو اليوم لصفر هواتف في
-- auth.users، لكن تسجيل الدخول بالهاتف 0056 هيملأ الهواتف) والثانية
-- عدّاد أمني (محاولات الاسترداد — أي مجهول/مدرّس يقدر يستنزف سقفه).
--
-- دفاعية: لو الدالتان مش موجودتين (قاعدة بلا 0076) تبقى no-op
-- بدل ما تكسر سلسلة المهاجرات (نفس نمط 0102).
-- ============================================================================

DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_proc
    WHERE proname = 'find_auth_user_id_by_phone_internal'
      AND pronamespace = 'public'::regnamespace
  ) THEN
    REVOKE EXECUTE ON FUNCTION public.find_auth_user_id_by_phone_internal(text)
      FROM anon, authenticated;
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_proc
    WHERE proname = 'increment_recovery_attempts_internal'
      AND pronamespace = 'public'::regnamespace
  ) THEN
    REVOKE EXECUTE ON FUNCTION public.increment_recovery_attempts_internal(uuid)
      FROM anon, authenticated;
  END IF;
END $$;

commit;

-- ============================================================================
-- نهاية 0103 — سحب تنفيذ anon/authenticated على دالتي 0076 الداخليتين
-- (MR-D69 — قرار #283) | المنح بعدها: postgres + service_role |
-- التحقق: قسم authz ‏0076 (فحوص «cannot execute» الثلاثة) + قراءة
-- الـACL راجعًا + فحص حي بالمفتاح العام (متوقع 403/42501).
-- ============================================================================
