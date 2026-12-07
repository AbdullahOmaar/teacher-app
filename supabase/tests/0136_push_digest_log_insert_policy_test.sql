-- ============================================================================
-- اختبار انحدار — 0136 سياسة INSERT لـ push_digest_log (متابعة #345)
--
-- التشغيل (قاعدة scratch محلية فقط — لا ديمو ولا إنتاج):
--   1) طبّق سلسلة المهاجرات كاملة حتى 0136 بتسلسل الإنتاج المُثبَت
--      (~/workspace/invocation-rehearsal/apply_chain.sh — مرّر 0136 كمعامل
--      ثالث، أو طبّقها يدوياً بعد 0135).
--   2) psql -d <scratch> -v ON_ERROR_STOP=1 -f هذا الملف
-- النجاح = كل أسطر PASS والخروج بصفر. أي فشل يرفع استثناء FAIL.
-- كل الاختبار داخل معاملة واحدة تُراجَع (rollback) في النهاية — لا
-- يترك أي أثر في القاعدة.
-- ملحوظة: الملف يثبّت auth.uid() على مستخدم اختبار ثابت (نفس stub بروفة
-- الاستدعاء) ويعيد تعريفه بين الأقسام؛ الـ stub داخل الاختبار حصراً.
-- ============================================================================

begin;

-- البذر: مدرسان (T1 مالك U1، T2 مالك U2 غريب عن T1) + عضو نشط U3 في T1.
insert into auth.users (id) values
  ('01360000-0000-0000-0000-000000000001'),
  ('01360000-0000-0000-0000-000000000002'),
  ('01360000-0000-0000-0000-000000000003');
insert into public.teachers (id, owner_user_id, display_name)
values
  ('01360000-0000-0000-0000-000000000001',
   '01360000-0000-0000-0000-000000000001', 'digest policy test t1'),
  ('01360000-0000-0000-0000-000000000002',
   '01360000-0000-0000-0000-000000000002', 'digest policy test t2');
insert into public.teacher_members (teacher_id, user_id, role, status)
values ('01360000-0000-0000-0000-000000000001',
        '01360000-0000-0000-0000-000000000003', 'assistant', 'active');

-- 1) السياسة موجودة والمنح كما هو مقصود: authenticated يملك
--    SELECT+INSERT فقط، وanon لا يملك شيئاً صراحةً (درس فئة #12).
do $$
declare v_n int;
begin
  select count(*) into v_n from pg_policies
   where schemaname = 'public'
     and tablename = 'push_digest_log'
     and policyname = 'push_digest_log_member_insert'
     and cmd = 'INSERT';
  if v_n <> 1 then
    raise exception 'FAIL: push_digest_log_member_insert policy missing';
  end if;
  if not has_table_privilege('authenticated', 'public.push_digest_log', 'SELECT')
     or not has_table_privilege('authenticated', 'public.push_digest_log', 'INSERT') then
    raise exception 'FAIL: authenticated lacks SELECT/INSERT on push_digest_log';
  end if;
  if has_table_privilege('authenticated', 'public.push_digest_log', 'UPDATE')
     or has_table_privilege('authenticated', 'public.push_digest_log', 'DELETE') then
    raise exception 'FAIL: authenticated holds UPDATE/DELETE on push_digest_log';
  end if;
  if has_table_privilege('anon', 'public.push_digest_log', 'SELECT')
     or has_table_privilege('anon', 'public.push_digest_log', 'INSERT')
     or has_table_privilege('anon', 'public.push_digest_log', 'UPDATE')
     or has_table_privilege('anon', 'public.push_digest_log', 'DELETE') then
    raise exception 'FAIL: anon holds a privilege on push_digest_log';
  end if;
  raise notice 'PASS: policy present; authenticated SELECT+INSERT only; anon holds nothing (1)';
end $$;

-- 2) المالك يدرج في سنتره (auth.uid() = U1 مالك T1).
create or replace function auth.uid() returns uuid
  language sql stable as $f$ select '01360000-0000-0000-0000-000000000001'::uuid $f$;
set local role authenticated;
do $$
declare v_n int;
begin
  insert into public.push_digest_log
    (teacher_id, digest_date, sessions_count, overdue_count, overdue_amount)
  values ('01360000-0000-0000-0000-000000000001',
          '2026-12-01', 5, 2, 150.00);
  select count(*) into v_n from public.push_digest_log
   where teacher_id = '01360000-0000-0000-0000-000000000001'::uuid;
  if v_n <> 1 then raise exception 'FAIL: owner insert not visible, got %', v_n; end if;
  raise notice 'PASS: owner inserts own digest row (2)';
end $$;

-- 3) العضو النشط يدرج في سنتره (auth.uid() = U3 عضو T1).
--    ملحوظة تصميم قائمة (0015): القراءة مالك فقط
--    (push_digest_log_owner_select) فالعضو يدرج لكنه لا يرى الصفوف؛
--    التحقق من الثبات هنا يتم كمشرف بعد reset role، لا بقراءة العضو.
reset role;
create or replace function auth.uid() returns uuid
  language sql stable as $f$ select '01360000-0000-0000-0000-000000000003'::uuid $f$;
set local role authenticated;
do $$
begin
  insert into public.push_digest_log
    (teacher_id, digest_date, sessions_count, overdue_count, overdue_amount)
  values ('01360000-0000-0000-0000-000000000001',
          '2026-12-02', 3, 0, 0.00);
  raise notice 'PASS: active member inserts digest row (3)';
end $$;
reset role;
do $$
declare v_n int;
begin
  select count(*) into v_n from public.push_digest_log
   where teacher_id = '01360000-0000-0000-0000-000000000001'::uuid;
  if v_n <> 2 then raise exception 'FAIL: member row not persisted, got %', v_n; end if;
  raise notice 'PASS: member row persisted (3b)';
end $$;

-- 4) الغريب مرفوض: مالك T2 يدرج في سنتر T1 — ومالك T1 يدرج في سنتر T2
--    (عزل السناتر — الرفض 42501 من RLS، لا من المنح).
reset role;
create or replace function auth.uid() returns uuid
  language sql stable as $f$ select '01360000-0000-0000-0000-000000000002'::uuid $f$;
set local role authenticated;
do $$
begin
  insert into public.push_digest_log
    (teacher_id, digest_date, sessions_count, overdue_count, overdue_amount)
  values ('01360000-0000-0000-0000-000000000001',
          '2026-12-03', 1, 0, 0.00);
  raise exception 'FAIL: stranger insert into T1 was allowed';
exception when insufficient_privilege then
  raise notice 'PASS: stranger cannot insert into another centre (4a)';
end $$;

reset role;
create or replace function auth.uid() returns uuid
  language sql stable as $f$ select '01360000-0000-0000-0000-000000000001'::uuid $f$;
set local role authenticated;
do $$
begin
  insert into public.push_digest_log
    (teacher_id, digest_date, sessions_count, overdue_count, overdue_amount)
  values ('01360000-0000-0000-0000-000000000002',
          '2026-12-03', 1, 0, 0.00);
  raise exception 'FAIL: owner insert into another centre was allowed';
exception when insufficient_privilege then
  raise notice 'PASS: owner cannot insert into another centre (4b)';
end $$;

-- 5) anon مرفوض صراحةً: بلا جلسة (auth.uid() = NULL) الإدراج يفشل —
--    لا بالاستنتاج من سحب PUBLIC بل باختبار حي.
reset role;
create or replace function auth.uid() returns uuid
  language sql stable as $f$ select null::uuid $f$;
set local role anon;
do $$
begin
  insert into public.push_digest_log
    (teacher_id, digest_date, sessions_count, overdue_count, overdue_amount)
  values ('01360000-0000-0000-0000-000000000001',
          '2026-12-04', 1, 0, 0.00);
  raise exception 'FAIL: anon insert was allowed';
exception when insufficient_privilege then
  raise notice 'PASS: anon insert rejected live (5)';
end $$;

reset role;
rollback;
