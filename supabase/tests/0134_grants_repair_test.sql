-- ============================================================================
-- اختبار انحدار — 0134 إصلاح منح EXECUTE لدوال عامة
--
-- التشغيل (قاعدة scratch محلية فقط — لا ديمو ولا إنتاج):
--   1) طبّق سلسلة المهاجرات كاملة حتى 0134 بتسلسل الإنتاج المُثبَت
--      (~/workspace/invocation-rehearsal/apply_chain.sh — مرّر 0134 كمعامل
--      ثالث، أو طبّقها يدوياً بعد 0128).
--   2) psql -d <scratch> -v ON_ERROR_STOP=1 -f هذا الملف
-- النجاح = 8 أسطر PASS والخروج بصفر. أي فشل يرفع استثناء FAIL.
-- كل الاختبار داخل معاملة واحدة تُراجَع (rollback) في النهاية — لا
-- يترك أي أثر في القاعدة (بما فيه رقم الإيصال والحصة المولّدة).
-- ملحوظة: الملف يثبّت auth.uid() على مدرس اختبار ثابت (نفس stub بروفة
-- الاستدعاء) لأن الحارسين يعتمدان عليه؛ الـ stub داخل الاختبار حصراً.
-- ============================================================================

begin;

-- البذر: مدرس + مجموعة ليوم اليوم + طالب
create or replace function auth.uid() returns uuid
  language sql stable as $f$ select '01340000-0000-0000-0000-000000000001'::uuid $f$;
insert into auth.users (id) values ('01340000-0000-0000-0000-000000000001');
insert into public.teachers (id, owner_user_id, display_name)
values ('01340000-0000-0000-0000-000000000001',
        '01340000-0000-0000-0000-000000000001', 'grants test');
insert into public.groups (id, teacher_id, name, days, start_time)
values ('01340000-0000-0000-0000-000000000101',
        '01340000-0000-0000-0000-000000000001', 'g1',
        array[extract(dow from current_date)::smallint], '10:00');

-- 1) authenticated يملك EXECUTE على next_receipt_no
do $$
begin
  if not has_function_privilege('authenticated',
      'public.next_receipt_no(uuid, date)', 'EXECUTE') then
    raise exception 'FAIL: authenticated lacks EXECUTE on next_receipt_no';
  end if;
  raise notice 'PASS: authenticated can EXECUTE next_receipt_no';
end $$;

-- 2) authenticated يملك EXECUTE على generate_group_sessions
do $$
begin
  if not has_function_privilege('authenticated',
      'public.generate_group_sessions(uuid, uuid, date)', 'EXECUTE') then
    raise exception 'FAIL: authenticated lacks EXECUTE on generate_group_sessions';
  end if;
  raise notice 'PASS: authenticated can EXECUTE generate_group_sessions';
end $$;

-- 3) anon لا يملك EXECUTE على أي منهما (الدفاع بالعمق باقٍ)
do $$
begin
  if has_function_privilege('anon',
      'public.next_receipt_no(uuid, date)', 'EXECUTE') then
    raise exception 'FAIL: anon can EXECUTE next_receipt_no';
  end if;
  if has_function_privilege('anon',
      'public.generate_group_sessions(uuid, uuid, date)', 'EXECUTE') then
    raise exception 'FAIL: anon can EXECUTE generate_group_sessions';
  end if;
  raise notice 'PASS: anon cannot EXECUTE either function';
end $$;

-- 4) دوال *_internal تبقى بلا authenticated (service_role وحده)
do $$
begin
  if has_function_privilege('authenticated',
      'public.resolve_whatsapp_channel_internal(uuid)', 'EXECUTE')
     or has_function_privilege('authenticated',
      'public.get_teacher_whatsapp_token_internal(uuid)', 'EXECUTE')
     or has_function_privilege('authenticated',
      'public.find_auth_user_id_by_phone_internal(text)', 'EXECUTE')
     or has_function_privilege('authenticated',
      'public.increment_recovery_attempts_internal(uuid)', 'EXECUTE') then
    raise exception 'FAIL: authenticated gained EXECUTE on an *_internal function';
  end if;
  raise notice 'PASS: *_internal functions stay service_role-only';
end $$;

-- 5) استدعاء حي كمصرّح: next_receipt_no يرجع رقم إيصال لمدرّسه
set role authenticated;
do $$
declare
  v text;
begin
  select public.next_receipt_no('01340000-0000-0000-0000-000000000001', current_date)
    into v;
  if v is null or v !~ '^[0-9]{4}-[0-9]{4}$' then
    raise exception 'FAIL: next_receipt_no returned %', coalesce(v, '<null>');
  end if;
  raise notice 'PASS: next_receipt_no as authenticated returned %', v;
end $$;

-- 6) استدعاء حي كمصرّح: generate_group_sessions يولّد حصة اليوم
--    (الحارس الداخلي يمر لأن auth.uid() هو مالك المدرس)
do $$
declare
  n int;
begin
  select public.generate_group_sessions(
      '01340000-0000-0000-0000-000000000001',
      '01340000-0000-0000-0000-000000000101', current_date)
    into n;
  if n is null or n < 1 then
    raise exception 'FAIL: generate_group_sessions created % sessions', coalesce(n::text, '<null>');
  end if;
  raise notice 'PASS: generate_group_sessions as authenticated created % session(s)', n;
end $$;

-- 7) authenticated يملك SELECT/INSERT/UPDATE على receipt_counters
--    (شرط عمل next_receipt_no كـ invoker — بلا DELETE)
do $$
begin
  if not has_table_privilege('authenticated', 'public.receipt_counters', 'SELECT')
     or not has_table_privilege('authenticated', 'public.receipt_counters', 'INSERT')
     or not has_table_privilege('authenticated', 'public.receipt_counters', 'UPDATE') then
    raise exception 'FAIL: authenticated lacks table privileges on receipt_counters';
  end if;
  if has_table_privilege('authenticated', 'public.receipt_counters', 'DELETE') then
    raise exception 'FAIL: authenticated gained DELETE on receipt_counters';
  end if;
  raise notice 'PASS: authenticated has SELECT/INSERT/UPDATE (no DELETE) on receipt_counters';
end $$;

-- 8) generate_public_code لم تُمنح لـ authenticated عمداً (محفز فقط)
reset role;
do $$
begin
  if has_function_privilege('authenticated',
      'public.generate_public_code()', 'EXECUTE') then
    raise exception 'FAIL: authenticated gained EXECUTE on generate_public_code';
  end if;
  raise notice 'PASS: generate_public_code stays trigger-only (no authenticated grant)';
end $$;

rollback;
