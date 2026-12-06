-- ============================================================================
-- اختبار انحدار — 0135 إصلاح منح جدولية: قراءة/كتابة العميل كمصرّح
--
-- التشغيل (قاعدة scratch محلية فقط — لا ديمو ولا إنتاج):
--   1) طبّق سلسلة المهاجرات كاملة حتى 0135 بتسلسل الإنتاج المُثبَت
--      (~/workspace/invocation-rehearsal/apply_chain.sh — مرّر 0135 كمعامل
--      ثالث، أو طبّقها يدوياً بعد 0128).
--   2) psql -d <scratch> -v ON_ERROR_STOP=1 -f هذا الملف
-- النجاح = كل أسطر PASS والخروج بصفر. أي فشل يرفع استثناء FAIL.
-- كل الاختبار داخل معاملة واحدة تُراجَع (rollback) في النهاية — لا
-- يترك أي أثر في القاعدة.
-- ملحوظة: الملف يثبّت auth.uid() على مدرس اختبار ثابت (نفس stub بروفة
-- الاستدعاء) لأن سياسات RLS تعتمد عليه؛ الـ stub داخل الاختبار حصراً.
-- ============================================================================

begin;

-- البذر: مدرس + ولي + مجموعة + طالب + حصة + تقييم (كمشرف — RLS لا
-- يقيّد postgres، فالبذر مباشر ثم تُفحص العمليات كمصرّح).
create or replace function auth.uid() returns uuid
  language sql stable as $f$ select '01350000-0000-0000-0000-000000000001'::uuid $f$;
insert into auth.users (id) values ('01350000-0000-0000-0000-000000000001');
insert into public.teachers (id, owner_user_id, display_name)
values ('01350000-0000-0000-0000-000000000001',
        '01350000-0000-0000-0000-000000000001', 'table grants test');
insert into public.guardians (id, teacher_id, display_name, phone)
values ('01350000-0000-0000-0000-000000000010',
        '01350000-0000-0000-0000-000000000001', 'guardian one', '01000000001');
insert into public.teacher_settings (
  teacher_id, whatsapp_template, center_share_percent, reminder_minutes,
  theme, push_daily_digest_enabled, push_daily_digest_time, show_mascot,
  portal_link_ttl_days, portal_guardian_show_attendance,
  portal_guardian_show_scores, portal_guardian_show_notes,
  portal_guardian_show_money, portal_guardian_show_groups,
  portal_student_show_schedule, portal_student_show_homework,
  portal_student_show_grades, portal_student_show_money
) values (
  '01350000-0000-0000-0000-000000000001', 'default', 0, 60,
  'light', false, '08:00', true,
  30, true, true, true, true, true, true, true, true, true
);

-- 1) مصفوفة المنح: كل (جدول، عملية) ممنوحة في 0135 يجب أن يملكها
--    authenticated، ولا عملية إضافية على تلك الجداول.
do $$
declare
  v_expected text[][] := array[
    ['activity_log','SELECT'],['activity_log','INSERT'],
    ['assessment_questions','SELECT'],['assessment_questions','INSERT'],
    ['assessment_questions','UPDATE'],['assessment_questions','DELETE'],
    ['assessments','SELECT'],['assessments','INSERT'],
    ['assessments','UPDATE'],['assessments','DELETE'],
    ['at_risk_followups','SELECT'],['at_risk_followups','INSERT'],
    ['attendance','SELECT'],['attendance','INSERT'],
    ['attendance','UPDATE'],['attendance','DELETE'],
    ['daily_closings','SELECT'],['daily_closings','INSERT'],
    ['daily_closings','UPDATE'],
    ['enrollments','SELECT'],['enrollments','INSERT'],
    ['enrollments','UPDATE'],['enrollments','DELETE'],
    ['enrolment_links','SELECT'],['enrolment_links','INSERT'],
    ['enrolment_links','UPDATE'],
    ['exam_attempts','SELECT'],['exam_attempts','INSERT'],
    ['expenses','SELECT'],['expenses','INSERT'],
    ['expenses','UPDATE'],['expenses','DELETE'],
    ['group_waitlist','SELECT'],['group_waitlist','INSERT'],
    ['group_waitlist','DELETE'],
    ['groups','SELECT'],['groups','INSERT'],['groups','UPDATE'],['groups','DELETE'],
    ['guardian_access_tokens','SELECT'],['guardian_access_tokens','INSERT'],
    ['guardian_access_tokens','UPDATE'],
    ['guardian_notifications','SELECT'],['guardian_notifications','INSERT'],
    ['guardian_notifications','DELETE'],
    ['guardian_students','SELECT'],['guardian_students','INSERT'],
    ['guardian_students','UPDATE'],
    ['guardians','SELECT'],['guardians','INSERT'],
    ['holidays','SELECT'],['holidays','INSERT'],
    ['holidays','UPDATE'],['holidays','DELETE'],
    ['invoice_balances','SELECT'],
    ['invoice_lines','SELECT'],['invoice_lines','INSERT'],
    ['invoices','SELECT'],['invoices','INSERT'],['invoices','DELETE'],
    ['monthly_profit','SELECT'],
    ['online_exam_tokens','SELECT'],['online_exam_tokens','INSERT'],
    ['online_exam_tokens','UPDATE'],
    ['online_exams','SELECT'],['online_exams','INSERT'],
    ['online_exams','UPDATE'],['online_exams','DELETE'],
    ['payment_proofs','SELECT'],['payment_proofs','INSERT'],
    ['payment_proofs','UPDATE'],
    ['payments','SELECT'],['payments','INSERT'],['payments','UPDATE'],
    ['portal_accounts','SELECT'],
    ['push_delivery_log','SELECT'],
    ['push_digest_log','SELECT'],
    ['push_subscriptions','SELECT'],['push_subscriptions','INSERT'],
    ['push_subscriptions','UPDATE'],
    ['receipt_counters','SELECT'],['receipt_counters','INSERT'],
    ['receipt_counters','UPDATE'],
    ['recurring_expenses','SELECT'],['recurring_expenses','INSERT'],
    ['recurring_expenses','UPDATE'],['recurring_expenses','DELETE'],
    ['scores','SELECT'],['scores','INSERT'],['scores','UPDATE'],['scores','DELETE'],
    ['sessions','SELECT'],['sessions','INSERT'],
    ['sessions','UPDATE'],['sessions','DELETE'],
    ['student_access_tokens','SELECT'],['student_access_tokens','INSERT'],
    ['student_access_tokens','UPDATE'],
    ['student_attendance_stats','SELECT'],
    ['student_balances','SELECT'],
    ['student_notes','SELECT'],['student_notes','INSERT'],
    ['students','SELECT'],['students','INSERT'],
    ['students','UPDATE'],['students','DELETE'],
    ['teacher_members','SELECT'],['teacher_members','INSERT'],
    ['teacher_members','UPDATE'],['teacher_members','DELETE'],
    ['teacher_settings','SELECT'],['teacher_settings','INSERT'],
    ['teacher_settings','UPDATE'],
    ['teachers','SELECT'],['teachers','INSERT'],['teachers','UPDATE']
  ];
  v_row text[];
  v_missing int := 0;
begin
  foreach v_row slice 1 in array v_expected loop
    if not has_table_privilege('authenticated',
        'public.' || v_row[1], v_row[2]) then
      v_missing := v_missing + 1;
      raise warning 'FAIL: authenticated lacks % on %', v_row[2], v_row[1];
    end if;
  end loop;
  if v_missing > 0 then
    raise exception 'FAIL: % expected grants missing for authenticated', v_missing;
  end if;
  raise notice 'PASS: grant matrix % pairs for authenticated (1)',
    array_length(v_expected, 1);
end $$;

-- 2) anon لا يملك أي عملية على أي جدول من جداول 0135 (الدفاع بالعمق).
do $$
declare
  v_tables text[] := array[
    'activity_log','assessment_questions','assessments','at_risk_followups',
    'attendance','daily_closings','enrollments','enrolment_links',
    'exam_attempts','expenses','group_waitlist','groups',
    'guardian_access_tokens','guardian_notifications','guardian_students',
    'guardians','holidays','invoice_balances','invoice_lines','invoices',
    'monthly_profit','online_exam_tokens','online_exams','payment_proofs',
    'payments','portal_accounts','push_delivery_log','push_digest_log',
    'push_subscriptions','receipt_counters','recurring_expenses','scores',
    'sessions','student_access_tokens','student_attendance_stats',
    'student_balances','student_notes','students','teacher_members',
    'teacher_settings','teachers'];
  v_t text;
  v_op text;
  v_leaks int := 0;
begin
  foreach v_t in array v_tables loop
    foreach v_op in array array['SELECT','INSERT','UPDATE','DELETE'] loop
      if has_table_privilege('anon', 'public.' || v_t, v_op) then
        v_leaks := v_leaks + 1;
        raise warning 'FAIL: anon can % on %', v_op, v_t;
      end if;
    end loop;
  end loop;
  if v_leaks > 0 then
    raise exception 'FAIL: anon holds % privileges on 0135 tables', v_leaks;
  end if;
  raise notice 'PASS: anon holds nothing on 0135 tables (2)';
end $$;

-- 3) push_digest_log: الاستثناء أُغلق في 0136 — INSERT ممنوح الآن
--    مع سياسة push_digest_log_member_insert (مالك/عضو). كان مستثناً
--    عمداً في 0135 (بلا سياسة INSERT)؛ هذا القسم يثبّت الحالة الجديدة.
do $$
declare v_n int;
begin
  if not has_table_privilege('authenticated', 'public.push_digest_log', 'INSERT') then
    raise exception 'FAIL: push_digest_log INSERT missing (0136)';
  end if;
  if not has_table_privilege('authenticated', 'public.push_digest_log', 'SELECT') then
    raise exception 'FAIL: push_digest_log SELECT missing';
  end if;
  select count(*) into v_n from pg_policies
   where schemaname = 'public'
     and tablename = 'push_digest_log'
     and policyname = 'push_digest_log_member_insert'
     and cmd = 'INSERT';
  if v_n <> 1 then
    raise exception 'FAIL: push_digest_log_member_insert policy missing (0136)';
  end if;
  raise notice 'PASS: push_digest_log INSERT granted with member policy (3)';
end $$;

-- 4) استدعاءات حية كمصرّح (SET LOCAL ROLE) — قيمة/رفض مصمم، لا 42501.
set local role authenticated;

-- 4a) قراءة صف المدرس نفسه + المناظر الفارغة.
do $$
declare v_n int;
begin
  select count(*) into v_n from public.teachers
   where id = '01350000-0000-0000-0000-000000000001'::uuid;
  if v_n <> 1 then raise exception 'FAIL: teachers self select returned %', v_n; end if;
  perform 1 from public.invoice_balances limit 1;
  perform 1 from public.student_balances limit 1;
  perform 1 from public.monthly_profit limit 1;
  perform 1 from public.student_attendance_stats limit 1;
  perform 1 from public.push_digest_log limit 1;
  perform 1 from public.portal_accounts limit 1;
  raise notice 'PASS: authenticated reads own teacher row + 4 views + push_digest_log + portal_accounts (4a)';
end $$;

-- 4b) مجموعة: إدراج ثم تحديث ثم حذف (I+U+D).
insert into public.groups (id, teacher_id, name, billing_type, price, days,
  start_time, duration_minutes, links, slots)
values ('01350000-0000-0000-0000-000000000101',
  '01350000-0000-0000-0000-000000000001', 'g1', 'monthly_fixed', 100,
  array[6], '10:00', 60, '{}', '{}');
update public.groups set name = 'g1-renamed'
 where id = '01350000-0000-0000-0000-000000000101';
delete from public.groups
 where id = '01350000-0000-0000-0000-000000000101';
do $$ begin raise notice 'PASS: groups insert/update/delete as authenticated (4b)'; end $$;

-- 4c) طالب + حصة + حضور + درجة ثم حذف الدرجة (I عبر الجداول المرتبطة).
insert into public.groups (id, teacher_id, name, billing_type, price, days,
  start_time, duration_minutes, links, slots)
values ('01350000-0000-0000-0000-000000000102',
  '01350000-0000-0000-0000-000000000001', 'g2', 'monthly_fixed', 100,
  array[6], '10:00', 60, '{}', '{}');
insert into public.students (id, teacher_id, public_code, name)
values ('01350000-0000-0000-0000-000000000201',
  '01350000-0000-0000-0000-000000000001', 'ST-1', 'student one');
insert into public.sessions (id, teacher_id, group_id, session_date,
  start_time, duration_minutes, kind, status)
values ('01350000-0000-0000-0000-000000000301',
  '01350000-0000-0000-0000-000000000001',
  '01350000-0000-0000-0000-000000000102', current_date, '10:00', 60,
  'regular', 'scheduled');
insert into public.attendance (teacher_id, session_id, student_id, status)
values ('01350000-0000-0000-0000-000000000001',
  '01350000-0000-0000-0000-000000000301',
  '01350000-0000-0000-0000-000000000201', 'p');
insert into public.assessments (id, teacher_id, group_id, title, type,
  assess_date, max_score, pass_score)
values ('01350000-0000-0000-0000-000000000401',
  '01350000-0000-0000-0000-000000000001',
  '01350000-0000-0000-0000-000000000102', 'quiz one', 'exam',
  current_date, 100, 50);
insert into public.scores (teacher_id, assessment_id, student_id, score, source)
values ('01350000-0000-0000-0000-000000000001',
  '01350000-0000-0000-0000-000000000401',
  '01350000-0000-0000-0000-000000000201', 80, 'manual');
delete from public.scores
 where assessment_id = '01350000-0000-0000-0000-000000000401';
do $$ begin raise notice 'PASS: students/sessions/attendance/assessments/scores live flow as authenticated (4c)'; end $$;

-- 4d) رمز بوابة ولي أمر: إدراج ثم قراءة ثم إلغاء (I+S+U).
insert into public.guardian_access_tokens
  (teacher_id, guardian_id, student_id, token_hash, expires_at)
values ('01350000-0000-0000-0000-000000000001',
  '01350000-0000-0000-0000-000000000010',
  '01350000-0000-0000-0000-000000000201',
  'deadbeef', now() + interval '30 days');
do $$
declare v_n int;
begin
  select count(*) into v_n from public.guardian_access_tokens
   where teacher_id = '01350000-0000-0000-0000-000000000001'::uuid;
  if v_n <> 1 then raise exception 'FAIL: guardian_access_tokens select returned %', v_n; end if;
  update public.guardian_access_tokens set revoked_at = now()
   where teacher_id = '01350000-0000-0000-0000-000000000001'::uuid;
  raise notice 'PASS: guardian_access_tokens insert/select/update as authenticated (4d)';
end $$;

-- 4e) مصروف: إدراج ثم حذف؛ وإعدادات المدرس: تحديث صف مزروع.
insert into public.expenses (teacher_id, expense_date, category, amount)
values ('01350000-0000-0000-0000-000000000001', current_date, 'أخرى', 5);
delete from public.expenses
 where teacher_id = '01350000-0000-0000-0000-000000000001' and category = 'أخرى';
update public.teacher_settings set theme = 'dark'
 where teacher_id = '01350000-0000-0000-0000-000000000001';
do $$ begin raise notice 'PASS: expenses insert/delete + teacher_settings update as authenticated (4e)'; end $$;

-- 5) استدعاء سلبي: جدول لم يُمنح في 0135 (platform_admins — خدمة فقط)
--    يبقى مرفوضاً كمصرّح (42501)، فالمنح لم يفتح ما لا يلزم.
do $$
begin
  if has_table_privilege('authenticated', 'public.platform_admins', 'SELECT') then
    raise exception 'FAIL: authenticated can SELECT platform_admins';
  end if;
  begin
    perform 1 from public.platform_admins limit 1;
    raise exception 'FAIL: platform_admins read succeeded as authenticated';
  exception when insufficient_privilege then
    raise notice 'PASS: platform_admins stays denied for authenticated (5)';
  end;
end $$;

rollback;
