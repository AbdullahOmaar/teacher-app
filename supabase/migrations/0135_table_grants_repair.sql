-- ============================================================================
-- 0135 — إصلاح منح جدولية: قراءة/كتابة العميل كمصرّح
-- ----------------------------------------------------------------------------
-- اكتشفته بروفة الاستدعاء الكاملة (2026-12-06، INVOCATION-REHEARSAL):
-- القراءة المباشرة للجداول الأساسية كمصرّح تعمل حياً على الديمو
-- (GET /rest/v1/teachers كمدرّس الديمو → 200، وstudents/groups/
-- guardian_notifications/push_digest_log كذلك — متحقق حياً 2026-12-06)
-- وتفشل بـ permission denied على سلسلة مهاجرات جديدة من قاعدة فاضية
-- (teachers/students/groups/payments/... بلا أي منح جدولية في السلسلة —
-- relacl = <none> على السلسلة، متحقق من الكتالوج) — فأي قاعدة إنتاج
-- جديدة من السلسلة تكسر قراءة/كتابة العميل المباشرة. الديمو الحي فيه
-- منح جدولية يدوية غير مدوّنة في أي مهاجرة.
--
-- التدقيق (جدولاً جدولاً، على السلسلة 0001→0128 + كتالوج pg_policies):
--   - مصدر العمليات: كل استدعاء .from('table') في src/ ودوال Edge التي
--     تعمل بـ callerClient (assistant-chat وreceipt-extract فقط — باقي
--     الدوال بمفتاح الخدمة فلا تحتاج منح authenticated) + الحالات
--     الديناميكية: BACKUP_TABLES في apiBackup.ts (تصدير SELECT +
--     استيراد INSERT + حذف guardian_notifications المولّدة أثناء
--     الاستيراد) + GroupCountTable/StudentCountTable (عدّ SELECT) +
--     دورة حياة رموز البوابتين tokenLifecycle (SELECT/INSERT/UPDATE).
--   - لكل جدول: المنح الممنوحة هنا هي الدنيا اللازمة للعمليات التي
--     يستدعيها العميل فعلاً (لا أوسع) — وكل عملية ممنوحة لها سياسة RLS
--     تغطيها (متحقق من pg_policies)، فالمنح يفتح الباب وRLS هو الحارس
--     على الصفوف (نفس مبدأ 0134).
--   - المناظر الأربعة security_invoker=true (متحقق من الكتالوج) —
--     فـ RLS الجداول الأساسية يسري عبرها، ومنح SELECT عليها كافٍ وآمن.
--   - جداول كانت ممنوحة أصلاً في السلسلة (مثلاً teacher_profile_* و
--     purchases وsales وsuppliers وrole_templates — arwd كاملة) لم تُمس.
--   - receipt_counters: تمنحه 0134 أيضاً (PR #344، غير مدموج بعد) —
--     التكرار هنا عمداً ليبقى 0135 مكتفياً بذاته مهما كان ترتيب الدمج؛
--     الـ GRANT idempotent.
-- المستثنى عمداً (فجوة منفصلة تحتاج مهاجرة سياسات — لا منح بلا سياسة):
--   - push_digest_log: العميل يستورده (INSERT) في النسخة الاحتياطية،
--     لكن لا توجد سياسة INSERT عليه إطلاقاً (push_digest_log_owner_select
--     فقط) — فمنحه INSERT بلا سياسة لن يغيّر شيئاً (RLS يرفض الإدراج).
--     تُمنح SELECT فقط هنا؛ وسياسة الإدراج (مالك/عضو) مهاجرة منفصلة.
-- الإصلاح idempotent: revoke من public/anon ثم grant لـ authenticated —
-- بنفس أسلوب 0134 (0102/0103 سحبتا المنح من anon/public لنفس الدفاع
-- بالعمق — لا قراءة مباشرة لأي جدول هنا تتم بلا جلسة: الصفحات العامة
-- والبوابات تمر عبر RPCs).
-- ============================================================================

-- --- الجداول الأساسية: قراءة/كتابة العميل اليومية ---
revoke all on public.teachers from public, anon;
grant select, insert, update on public.teachers to authenticated;

revoke all on public.teacher_members from public, anon;
grant select, insert, update, delete on public.teacher_members to authenticated;

revoke all on public.teacher_settings from public, anon;
grant select, insert, update on public.teacher_settings to authenticated;

revoke all on public.groups from public, anon;
grant select, insert, update, delete on public.groups to authenticated;

revoke all on public.students from public, anon;
grant select, insert, update, delete on public.students to authenticated;

revoke all on public.guardians from public, anon;
grant select, insert on public.guardians to authenticated;

revoke all on public.guardian_students from public, anon;
grant select, insert, update on public.guardian_students to authenticated;

revoke all on public.enrollments from public, anon;
grant select, insert, update, delete on public.enrollments to authenticated;

revoke all on public.group_waitlist from public, anon;
grant select, insert, delete on public.group_waitlist to authenticated;

revoke all on public.sessions from public, anon;
grant select, insert, update, delete on public.sessions to authenticated;

revoke all on public.sessions from public, anon;
grant select, insert, update, delete on public.sessions to authenticated;

revoke all on public.attendance from public, anon;
grant select, insert, update, delete on public.attendance to authenticated;

revoke all on public.assessments from public, anon;
grant select, insert, update, delete on public.assessments to authenticated;

revoke all on public.assessment_questions from public, anon;
grant select, insert, update, delete on public.assessment_questions to authenticated;

revoke all on public.scores from public, anon;
grant select, insert, update, delete on public.scores to authenticated;

revoke all on public.invoices from public, anon;
grant select, insert, delete on public.invoices to authenticated;

revoke all on public.invoice_lines from public, anon;
grant select, insert on public.invoice_lines to authenticated;

revoke all on public.payments from public, anon;
grant select, insert, update on public.payments to authenticated;

revoke all on public.expenses from public, anon;
grant select, insert, update, delete on public.expenses to authenticated;

revoke all on public.recurring_expenses from public, anon;
grant select, insert, update, delete on public.recurring_expenses to authenticated;

revoke all on public.holidays from public, anon;
grant select, insert, update, delete on public.holidays to authenticated;

revoke all on public.daily_closings from public, anon;
grant select, insert, update on public.daily_closings to authenticated;

revoke all on public.online_exams from public, anon;
grant select, insert, update, delete on public.online_exams to authenticated;

revoke all on public.online_exam_tokens from public, anon;
grant select, insert, update on public.online_exam_tokens to authenticated;

revoke all on public.exam_attempts from public, anon;
grant select, insert on public.exam_attempts to authenticated;

revoke all on public.student_notes from public, anon;
grant select, insert on public.student_notes to authenticated;

revoke all on public.at_risk_followups from public, anon;
grant select, insert on public.at_risk_followups to authenticated;

revoke all on public.activity_log from public, anon;
grant select, insert on public.activity_log to authenticated;

revoke all on public.payment_proofs from public, anon;
grant select, insert, update on public.payment_proofs to authenticated;

revoke all on public.guardian_notifications from public, anon;
grant select, insert, delete on public.guardian_notifications to authenticated;

revoke all on public.portal_accounts from public, anon;
grant select on public.portal_accounts to authenticated;

revoke all on public.enrolment_links from public, anon;
grant select, insert, update on public.enrolment_links to authenticated;

revoke all on public.guardian_access_tokens from public, anon;
grant select, insert, update on public.guardian_access_tokens to authenticated;

revoke all on public.student_access_tokens from public, anon;
grant select, insert, update on public.student_access_tokens to authenticated;

revoke all on public.push_subscriptions from public, anon;
grant select, insert, update on public.push_subscriptions to authenticated;

revoke all on public.push_delivery_log from public, anon;
grant select on public.push_delivery_log to authenticated;

-- push_digest_log: SELECT فقط — لا سياسة INSERT (انظر الترويسة).
revoke all on public.push_digest_log from public, anon;
grant select on public.push_digest_log to authenticated;

-- receipt_counters: تمنحه 0134 أيضاً — التكرار عمداً لاكتفاء 0135 بذاته.
revoke all on public.receipt_counters from public, anon;
grant select, insert, update on public.receipt_counters to authenticated;

-- --- المناظر (security_invoker — RLS الجداول الأساسية يسري عبرها) ---
revoke all on public.invoice_balances from public, anon;
grant select on public.invoice_balances to authenticated;

revoke all on public.student_balances from public, anon;
grant select on public.student_balances to authenticated;

revoke all on public.student_attendance_stats from public, anon;
grant select on public.student_attendance_stats to authenticated;

revoke all on public.monthly_profit from public, anon;
grant select on public.monthly_profit to authenticated;
