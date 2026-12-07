-- ============================================================================
-- 0134 — إصلاح منح EXECUTE لدوال عامة تعمل حياً وتفشل على سلسلة جديدة
-- ----------------------------------------------------------------------------
-- اكتشفته بروفة الاستدعاء الكاملة (2026-12-06، INVOCATION-REHEARSAL):
-- دالتان تُستدعيان من مستدعين مصرّحين وتعملان حياً على الديمو (بمنح يدوية
-- غير مدوّنة)، لكنهما تفشلان بـ 42501 permission denied على سلسلة
-- مهاجرات جديدة من قاعدة فاضية — فأي قاعدة إنتاج جديدة من السلسلة
-- تكسرهما:
--   1) next_receipt_no — يستدعيها عميل الفواتير (apiPayments.ts) كمصرّح.
--      0023 علّقت «تُستدعى من authenticated» ثم سحبت المنح من public/anon
--      ولم تُعِد أي مهاجرة منح authenticated أبداً.
--      الأمان: الدالة security invoker بلا حارس داخلي، لكن الـ INSERT في
--      receipt_counters يخضع لـ RLS وسياسة receipt_counters_owner_all
--      تشترط is_teacher_owner(teacher_id) — فالمستدعي لا يحرق أرقاماً إلا
--      لمدرّسه هو. المنح لـ authenticated يعيد حالة الديمو الحية حرفياً.
--      ملحوظة تحقق (2026-12-06): المنح وحده لا يكفي — الدالة invoker
--      فتستدعي INSERT ... ON CONFLICT DO UPDATE ... RETURNING على
--      receipt_counters كمصرّح، والجدول بلا أي منح جدولية في السلسلة
--      (فالاستدعاء بعد منح EXECUTE وحده يفشل بـ 42501 على الجدول،
--      متحقق على scratch). لذلك تمنح هذه المهاجرة أيضاً SELECT/INSERT/
--      UPDATE على receipt_counters لـ authenticated (بلا DELETE — غير
--      لازم لعمل الدالة)، و RLS هو الحارس على الصفوف.
--   2) generate_group_sessions — يستدعيها مساعد الدردشة عبر callerClient
--      (assistant-chat/index.ts:415) كمصرّح. 0020 سحبت المنح من public/anon
--      بلا إعادة منح.
--      الأمان: الدالة security definer وبداخلها حارس 0020 الصارم (لا مستدعٍ
--      بلا جلسة + مالك أو عضو نشط) — المنح لا يوسّع من يستطيع التنفيذ
--      فعلياً، بل يصلح وصول المستدعي المشروع.
-- التدقيق الشامل (كتالوج proacl بعد السلسلة كاملة + رسم استدعاء مبني على
-- أجسام الدوال + قابلية الوصول من متصفح العميل ودوال Edge):
--   - لا دوال أخرى بنفس النمط: كل دالة يستدعيها العميل/Edge كمصرّح إما
--     ممنوحة لـ authenticated أصلاً، أو security definer يستدعيها المالك،
--     أو تُستدعى عبر مسار definer يمنع الانتقال.
--   - generate_public_code لم تُمنح عمداً: لا مستدعٍ مصرّح لها في الكود
--     (مستدعيها الوحيد محفز students_set_public_code — والمحفزات لا
--     تفحص صلاحية التنفيذ). المنح اليدوي لها على الديمو غير مستخدم.
--   - دوال *_internal الثلاث (واتساب) تبقى service_role وحده (0027) —
--     مستدعوها دوال Edge بمفتاح الخدمة فقط، لا عميل.
--   - دوال RLS المساعدة (is_teacher_owner وغيرها) بلا proacl أي التنفيذ
--     العام الافتراضي، و is_platform_admin ممنوحة لـ authenticated —
--     وكل سياسة تستدعيها على جداول لا يقرأها إلا authenticated.
--   - 49 دالة بلا proacl (تنفيذ عام افتراضي) سُجلت كمتابعة أمنية منفصلة
--     (تضييق السطح) ولم تُمس هنا — خارج نطاق هذا الإصلاح.
--   - انحراف أوسع مكتشف أثناء التحقق (متابعة منفصلة، لم تُضمَّن هنا):
--     منح جدولية يدوية على الديمو غير مدوّنة في السلسلة — القراءة المباشرة
--     للجداول الأساسية كمصرّح تعمل حياً (GET /rest/v1/teachers → 200)
--     وتفشل بـ permission denied على سلسلة جديدة (teachers/students/
--     groups/payments/... بلا أي منح جدولية). إصلاحها يحتاج تدقيقاً
--     مستقلاً جدولاً جدولاً (العمليات التي يحتاجها العميل + تحقق RLS
--     لكل جدول) — لا يُحشر في هذه المهاجرة. الوحيد المضمّن هنا هو
--     receipt_counters لأنه شرط لعمل next_receipt_no نفسه.
-- الإصلاح idempotent: revoke ثم grant على نفس التوقيعات والجدول.
-- ============================================================================

revoke execute on function public.next_receipt_no(uuid, date)
  from public, anon;
grant execute on function public.next_receipt_no(uuid, date)
  to authenticated;
grant select, insert, update on public.receipt_counters to authenticated;

revoke execute on function public.generate_group_sessions(uuid, uuid, date)
  from public, anon;
grant execute on function public.generate_group_sessions(uuid, uuid, date)
  to authenticated;
