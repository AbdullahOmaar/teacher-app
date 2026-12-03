-- ===========================================================================
-- 0121 — بدء محاولة الامتحان بحساب الطالب (قرار المالك 2026-12-03:
-- «الطالب لما يفتح لينك الامتحان يقدر يعمل تسجيل دخول بحسابه — مش
-- الكود بس هو الطريق الوحيد»، إكمال قرار حسابات الطلاب الحقيقية
-- 3A-385).
--
-- المشكلة: exam_start_attempt (0010/0025) لا يعرف إلا كود الطالب
-- (public_code) اعتماداً وحيداً بجانب توكن رابط الامتحان. الطالب
-- صاحب الحساب الحقيقي (portal_accounts — 0040/0041) كان مضطراً
-- لاستخدام الكود رغم امتلاكه حساباً وكلمة سر.
--
-- الحل: دالة أخت لا تستبدل شيئاً —
-- exam_start_attempt_account(p_token, p_session_token):
--   ١) تحلّ جلسة البوابة بالحلّال الداخلي نفسه
--      (portal_resolve_session_account — 0041: هاش SHA-256 +
--      إبطال/انتهاء + نشاط الحساب) — فشلها يُعاد كحمولة
--      {error: 'portal session invalid'} المميَّزة حتى لا يختلط
--      بخطأ رابط الامتحان «invalid or expired token» في واجهة
--      الطالب (الأول يعني: سجّل دخولك من تاني؛ الثاني: الرابط).
--   ٢) الدور طالباً حصراً وله student_id — حساب ولي الأمر لا
--      يخوض الامتحان: {error: 'student account required'}.
--   ٣) نطاق السنتر: مدرّس الحساب يجب أن يكون مدرّس الامتحان —
--      طالب سنتر آخر يُرفض برسالة الرفض المصممة نفسها
--      ('student not in exam group') بلا أي تسريب لمحتوى.
--   ٤) ثم تُفوّض إلى exam_start_attempt نفسها بكود الطالب صاحب
--      الجلسة: كل فحوص مسار الكود (النشر/النافذة/الخنق/الإيقاف/
--      عضوية المجموعة/حد المحاولات/لقطة العرض المخلوطة بلا
--      إجابات صحيحة) تنطبق حرفياً كما هي، والمحاولة ترتبط بصف
--      الطالب نفسه — (teacher_id, public_code) فريد منذ 0001
--      فلا التباس ب طالب آخر.
--
-- الأمان: security definer + search_path مثبّت + تعمل عند غياب
-- auth.uid() (صفحة عامة بـ anon key). التوكن الخام للجلسة لا
-- يُخزّن ولا يُسجّل — الحلّال يقارن بالهاش فقط (نمط 0040).
-- الخنق: التفويض يمر بخنق 0025 نفسه لكل (امتحان + كود) — دخول
-- الحساب لا يفتح باب تخمين موازياً.
-- ===========================================================================

create or replace function public.exam_start_attempt_account(p_token text, p_session_token text)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  acct public.portal_accounts;
  st public.students;
  r record;
begin
  -- ١) الجلسة أولاً: أي فشل فيها (منتهية/مبطلة/حساب معطّل/توكن
  -- فارغ) رسالة واحدة آمنة مميَّزة عن خطأ رابط الامتحان.
  begin
    acct := public.portal_resolve_session_account(p_session_token);
  exception when others then
    return jsonb_build_object('error', 'portal session invalid');
  end;

  -- ٢) حساب الطالب نفسه فقط.
  if acct.role <> 'student' or acct.student_id is null then
    return jsonb_build_object('error', 'student account required');
  end if;

  select * into st from public.students where id = acct.student_id;
  if not found then
    return jsonb_build_object('error', 'student not in exam group');
  end if;

  -- ٣) نطاق السنتر قبل أي تفويض: حلّ التوكن هنا لفحص المدرّس فقط
  -- (خطؤه عند رابط فاسد يصعد كما في مسار الكود حرفياً).
  select * into r from public.exam_resolve_token(p_token);
  if r.teacher_id <> acct.teacher_id then
    return jsonb_build_object('error', 'student not in exam group');
  end if;

  -- ٤) التفويض الكامل لمسار الكود بكود صاحب الجلسة.
  return public.exam_start_attempt(p_token, st.public_code);
end $$;

grant execute on function public.exam_start_attempt_account(text, text) to anon, authenticated;
