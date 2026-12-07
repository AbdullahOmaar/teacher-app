-- ============================================================================
-- اختبار انحدار — 0132 احتفاظ إشعارات أولياء الأمور
--
-- التشغيل (قاعدة scratch محلية فقط — لا ديمو ولا إنتاج):
--   1) طبّق stubs بيئة Supabase ثم سلسلة المهاجرات كاملة حتى 0132
--      (نفس بروفة ~/workspace/prod-rehearsal/run_chain.sh).
--   2) psql -d <scratch> -v ON_ERROR_STOP=1 -f هذا الملف
-- النجاح = خمسة أسطر PASS والخروج بصفر. أي فشل يرفع استثناء FAIL.
-- كل الاختبار داخل معاملة واحدة تُراجَع (rollback) في النهاية — لا
-- يترك أي أثر في القاعدة.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- البذر: مدرس + مجموعة + طالب + حصتان (أعمدة إلزامية فقط)
-- ----------------------------------------------------------------------------
insert into auth.users (id) values ('01320000-0000-0000-0000-000000000001');
insert into public.teachers (id, owner_user_id, display_name)
values ('01320000-0000-0000-0000-000000000001',
        '01320000-0000-0000-0000-000000000001', 'retention test');
insert into public.groups (id, teacher_id, name, start_time)
values ('01320000-0000-0000-0000-000000000101', '01320000-0000-0000-0000-000000000001', 'g1', '10:00');
insert into public.students (id, teacher_id, name)
values ('01320000-0000-0000-0000-000000000201', '01320000-0000-0000-0000-000000000001', 's1');
insert into public.sessions (id, teacher_id, group_id, session_date, start_time)
values ('01320000-0000-0000-0000-000000000301', '01320000-0000-0000-0000-000000000001',
        '01320000-0000-0000-0000-000000000101', current_date, '10:00'),
       ('01320000-0000-0000-0000-000000000302', '01320000-0000-0000-0000-000000000001',
        '01320000-0000-0000-0000-000000000101', current_date, '12:00');

-- إشعارات حية:
--  401 غير مقروء قديم جداً (200 يوم)      → يبقى حياً أبداً
--  402 مقروء منذ 31 يوماً                 → يُؤرشف
--  403 مقروء منذ 10 أيام                  → يبقى حياً
--  404 مقروء منذ 29 يوماً                  → يبقى حياً (داخل النافذة)
insert into public.guardian_notifications
  (id, teacher_id, student_id, session_id, kind, event_at, read_at, created_at)
values
  ('01320000-0000-0000-0000-000000000401', '01320000-0000-0000-0000-000000000001',
   '01320000-0000-0000-0000-000000000201', '01320000-0000-0000-0000-000000000301',
   'arrived', now() - interval '200 days', null, now() - interval '200 days'),
  ('01320000-0000-0000-0000-000000000402', '01320000-0000-0000-0000-000000000001',
   '01320000-0000-0000-0000-000000000201', '01320000-0000-0000-0000-000000000301',
   'left', now() - interval '31 days', now() - interval '31 days', now() - interval '31 days'),
  ('01320000-0000-0000-0000-000000000403', '01320000-0000-0000-0000-000000000001',
   '01320000-0000-0000-0000-000000000201', '01320000-0000-0000-0000-000000000301',
   'absence', now() - interval '10 days', now() - interval '10 days', now() - interval '10 days'),
  ('01320000-0000-0000-0000-000000000404', '01320000-0000-0000-0000-000000000001',
   '01320000-0000-0000-0000-000000000201', '01320000-0000-0000-0000-000000000302',
   'arrived', now() - interval '29 days', now() - interval '29 days', now() - interval '29 days');

-- صفوف أرشيف قائمة:
--  501 مؤرشف منذ 181 يوماً → يُحذف نهائياً
--  502 مؤرشف منذ 100 يوم  → يبقى
insert into public.guardian_notifications_archive
  (id, teacher_id, student_id, session_id, kind, event_at, read_at, created_at, archived_at)
values
  ('01320000-0000-0000-0000-000000000501', '01320000-0000-0000-0000-000000000001',
   '01320000-0000-0000-0000-000000000201', '01320000-0000-0000-0000-000000000301',
   'arrived', now() - interval '200 days', now() - interval '190 days',
   now() - interval '200 days', now() - interval '181 days'),
  ('01320000-0000-0000-0000-000000000502', '01320000-0000-0000-0000-000000000001',
   '01320000-0000-0000-0000-000000000201', '01320000-0000-0000-0000-000000000301',
   'left', now() - interval '120 days', now() - interval '110 days',
   now() - interval '120 days', now() - interval '100 days');

-- ----------------------------------------------------------------------------
-- التشغيلة الأولى + التحقق (الربط بمعرّف التشغيلة الراجع — حتمي، لأن
-- now() ثابت داخل المعاملة فلا ترتيب زمني بين صفَّي الملخص)
-- ----------------------------------------------------------------------------
create temp table _run1 on commit drop as
  select public.run_guardian_notification_retention() as result;

do $$
declare
  v_live int;
  v_archive int;
  v_run public.guardian_notification_retention_runs;
begin
  -- PASS 1: غير المقروء القديم لم يُمسّ
  if not exists (select 1 from public.guardian_notifications
                 where id = '01320000-0000-0000-0000-000000000401') then
    raise exception 'FAIL: unread old notification was touched';
  end if;
  raise notice 'PASS 1: unread notification untouched';

  -- PASS 2: المقروء منذ 31 يوماً انتقل للأرشيف وغادر الجدول الحي
  if exists (select 1 from public.guardian_notifications
             where id = '01320000-0000-0000-0000-000000000402') then
    raise exception 'FAIL: 31-day-read notification still live';
  end if;
  if not exists (select 1 from public.guardian_notifications_archive
                 where id = '01320000-0000-0000-0000-000000000402'
                   and archived_at is not null) then
    raise exception 'FAIL: 31-day-read notification not in archive';
  end if;
  raise notice 'PASS 2: read 31d archived';

  -- PASS 3: داخل النافذة (10 و29 يوماً) يبقى حياً
  select count(*) into v_live from public.guardian_notifications
  where id in ('01320000-0000-0000-0000-000000000403',
               '01320000-0000-0000-0000-000000000404');
  if v_live <> 2 then
    raise exception 'FAIL: in-window read notifications moved (live=%)', v_live;
  end if;
  raise notice 'PASS 3: in-window reads stay live';

  -- PASS 4: المؤرشف منذ 181 يوماً حُذف، ومنذ 100 يوم باقٍ
  if exists (select 1 from public.guardian_notifications_archive
             where id = '01320000-0000-0000-0000-000000000501') then
    raise exception 'FAIL: 181-day archive row not purged';
  end if;
  if not exists (select 1 from public.guardian_notifications_archive
                 where id = '01320000-0000-0000-0000-000000000502') then
    raise exception 'FAIL: 100-day archive row wrongly purged';
  end if;
  raise notice 'PASS 4: archive purge window correct';

  -- PASS 5: صف الملخص مكتوب بأرقام التشغيلة الصحيحة
  select * into v_run from public.guardian_notification_retention_runs
  where id = (select (result->>'run_id')::uuid from _run1);
  if v_run is null then
    raise exception 'FAIL: no summary row written';
  end if;
  if v_run.archived_count <> 1 or v_run.deleted_count <> 1 then
    raise exception 'FAIL: summary counts wrong (archived=%, deleted=%)',
      v_run.archived_count, v_run.deleted_count;
  end if;
  if v_run.live_rows_after <> v_run.live_rows_before - 1 then
    raise exception 'FAIL: summary live rows inconsistent (before=%, after=%)',
      v_run.live_rows_before, v_run.live_rows_after;
  end if;
  if v_run.total_bytes_before <= 0 or v_run.total_bytes_after <= 0 then
    raise exception 'FAIL: summary byte totals not recorded';
  end if;
  raise notice 'PASS 5: summary row correct';
end $$;

-- ----------------------------------------------------------------------------
-- التشغيلة الثانية: idempotent — صفر نقل وصفر حذف ولا تغيير في الصفوف
-- ----------------------------------------------------------------------------
create temp table _run2 on commit drop as
  select public.run_guardian_notification_retention() as result;

do $$
declare
  v_run public.guardian_notification_retention_runs;
  v_archive int;
begin
  select * into v_run from public.guardian_notification_retention_runs
  where id = (select (result->>'run_id')::uuid from _run2);
  if v_run.archived_count <> 0 or v_run.deleted_count <> 0 then
    raise exception 'FAIL: second run not a no-op (archived=%, deleted=%)',
      v_run.archived_count, v_run.deleted_count;
  end if;
  select count(*) into v_archive from public.guardian_notifications_archive
  where id in ('01320000-0000-0000-0000-000000000402',
               '01320000-0000-0000-0000-000000000502');
  if v_archive <> 2 then
    raise exception 'FAIL: archive contents changed on second run (rows=%)', v_archive;
  end if;
  raise notice 'PASS 6: second run is a no-op (idempotent)';
end $$;

rollback;

-- ============================================================================
-- نهاية الاختبار — 6 فحوص: غير مقروء لا يُمس · مقروء 31 يوماً يُؤرشف ·
-- داخل النافذة يبقى · أرشيف 181 يوماً يُحذف · ملخص صحيح · إعادة تشغيل
-- no-op. (المعاملة رُوجعت — القاعدة كما كانت.)
-- ============================================================================
