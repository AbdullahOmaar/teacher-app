-- ============================================================================
-- تطبيق المدرس — 0132_guardian_notification_retention.sql
-- بند تحسينات المالك ٨: سياسة احتفاظ لإشعارات أولياء الأمور — أرشفة
-- ليلية + سجل ملخصات. (الفجوة الموثقة BR2-D05: الجدول كان 188 صفاً،
-- 100% غير مقروءة، وصفر سياسة احتفاظ — يكبر بلا حد.)
--
-- السياسة المعتمدة (قرار داخل التطبيق — تُنفَّذ كما هي):
-- • غير المقروء لا يُمسّ أبداً مهما قَدُم (read_at is null خارج النطاق
--   بنيوياً في كل جمل الدالة).
-- • المقروء منذ أكثر من 30 يوماً (read_at أقدم من الحد) → يُنقل إلى
--   جدول الأرشيف guardian_notifications_archive (نفس الأعمدة +
--   archived_at) ويُحذف من الجدول الحي في نفس الجملة.
-- • المؤرشف منذ أكثر من 180 يوماً (archived_at أقدم من الحد) → يُحذف
--   نهائياً من الأرشيف.
-- • كل تشغيلة تكتب صف ملخص في guardian_notification_retention_runs:
--   كم أُرشف، كم حُذف، وعدد صفوف الجدول الحي وإجمالي حجم الجدولين
--   قبل/بعد.
--
-- الأمان والشكل:
-- • النقل «أرشفة أولاً»: لا حذف نهائي لأي صف حي مباشرة — الصف يمرّ
--   بالأرشيف 180 يوماً على الأقل قبل أي حذف، فالسياسة قابلة للعكس
--   طوال تلك النافذة (إعادة الصف = insert من الأرشيف).
-- • الدالة run_guardian_notification_retention: ‏security definer بـ
--   search_path مثبّت، داخلية (مسحوبة من public/anon/authenticated) —
--   تعمل من pg_cron (بصلاحية مالك القاعدة) أو يدوياً من الأدمن فقط.
-- • الدفعات محدودة (1000 صف × 100 دفعة كحد أقصى في التشغيلة) حتى لا
--   تطول معاملة الليل؛ الباقي ينتظر ليلة الغد بلا ضرر.
-- • الأرشيف بلا القيد الفريد (session, student, kind) عمداً: الصف الحي
--   بعد أرشفته قد يتولد من جديد من مشغّل الحضور (نفس الحصة/الطالب/
--   النوع) ثم يُؤرشف لاحقاً — القيد في الأرشيف كان سيكسر ذلك. مفتاح
--   الأرشيف هو id الأصلي نفسه (محفوظ كما هو).
-- • صفوف guardian_notification_deliveries المرتبطة بإشعار يُؤرشف
--   تُحذف بالـ cascade القائم (سجل تشغيلي قصير العمر بتصميم 0050،
--   خارج نطاق الاحتفاظ — الاحتفاظ هنا للإشعار نفسه لا لسجل قنواته).
-- • FKs الأرشيف تطابق الجدول الحي حرفياً (teacher/student/session
--   cascade، guardian set null، invoice cascade) فتتبع دورة حياة
--   الحساب نفسها (الحذف الناعم من 0075/0091 لا يمسّ أياً منهما).
-- • RLS: قراءة المالك/العضو على أرشيفه (is_teacher_owner /
--   is_teacher_member) + قراءة أدمن المنصة (is_platform_admin) على
--   الأرشيف والملخصات — بنمط 0118. لا سياسات كتابة لأي عميل: الكتابة
--   من الدالة (security definer) حصراً.
-- • الجدولة بنمط المشروع (0015/0094/0097): cron.schedule باسم ثابت
--   يجعل إعادة التطبيق تحديثاً لا تكراراً — ليلاً 02:40 UTC.
-- • كل جملة idempotent (if not exists / drop policy if exists /
--   create or replace / cron باسم ثابت): المهاجرة آمنة في تسلسل
--   إنتاج البروفة المُثبت وإعادة تطبيقها no-op.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- ١) جدول الأرشيف — نفس أعمدة guardian_notifications + archived_at
-- ----------------------------------------------------------------------------
create table if not exists public.guardian_notifications_archive (
  id          uuid primary key,
  teacher_id  uuid not null references public.teachers (id) on delete cascade,
  student_id  uuid not null references public.students (id) on delete cascade,
  guardian_id uuid references public.guardians (id) on delete set null,
  session_id  uuid references public.sessions (id) on delete cascade,
  kind        public.guardian_notification_kind not null,
  event_at    timestamptz not null,
  read_at     timestamptz,
  created_at  timestamptz not null,
  invoice_id  uuid references public.invoices (id) on delete cascade,
  archived_at timestamptz not null default now()
);

create index if not exists guardian_notifs_archive_teacher_idx
  on public.guardian_notifications_archive (teacher_id, created_at desc);
-- فحص الحذف النهائي الليلي يقرأ بهذا الشكل بالضبط
create index if not exists guardian_notifs_archive_archived_idx
  on public.guardian_notifications_archive (archived_at);

alter table public.guardian_notifications_archive enable row level security;

revoke all on public.guardian_notifications_archive from public, anon, authenticated;
grant select on public.guardian_notifications_archive to authenticated;
grant all on public.guardian_notifications_archive to service_role;

drop policy if exists guardian_notifs_archive_owner_select
  on public.guardian_notifications_archive;
create policy guardian_notifs_archive_owner_select
  on public.guardian_notifications_archive
  for select
  using (
    public.is_teacher_owner(teacher_id)
    or public.is_teacher_member(teacher_id)
  );

drop policy if exists guardian_notifs_archive_admin_select
  on public.guardian_notifications_archive;
create policy guardian_notifs_archive_admin_select
  on public.guardian_notifications_archive
  for select
  using (public.is_platform_admin());

-- ----------------------------------------------------------------------------
-- ٢) جدول ملخصات التشغيلات — صف لكل تشغيلة ليلية/يدوية
-- ----------------------------------------------------------------------------
create table if not exists public.guardian_notification_retention_runs (
  id                 uuid primary key default gen_random_uuid(),
  run_at             timestamptz not null default now(),
  archived_count     int not null,
  deleted_count      int not null,
  live_rows_before   bigint not null,
  live_rows_after    bigint not null,
  total_bytes_before bigint not null,
  total_bytes_after  bigint not null
);

alter table public.guardian_notification_retention_runs enable row level security;

revoke all on public.guardian_notification_retention_runs from public, anon, authenticated;
grant select on public.guardian_notification_retention_runs to authenticated;
grant all on public.guardian_notification_retention_runs to service_role;

drop policy if exists guardian_notif_retention_runs_admin_select
  on public.guardian_notification_retention_runs;
create policy guardian_notif_retention_runs_admin_select
  on public.guardian_notification_retention_runs
  for select
  using (public.is_platform_admin());

-- ----------------------------------------------------------------------------
-- ٣) فهرس فحص الاحتفاظ على الجدول الحي: المقروء فقط، بترتيب القراءة
-- ----------------------------------------------------------------------------
create index if not exists guardian_notifs_read_idx
  on public.guardian_notifications (read_at) where read_at is not null;

commit;

begin;

-- ----------------------------------------------------------------------------
-- ٤) دالة الاحتفاظ — نقل دفعات + حذف دفعات + صف ملخص، في معاملة
--    التشغيلة الواحدة. ترجع الملخص jsonb لأي تشغيل يدوي.
-- ----------------------------------------------------------------------------
create or replace function public.run_guardian_notification_retention()
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_now            timestamptz := now();
  v_read_cutoff    timestamptz := v_now - interval '30 days';
  v_archive_cutoff timestamptz := v_now - interval '180 days';
  v_batch          int := 1000;
  v_max_batches    int := 100;
  v_moved          int;
  v_archived       int := 0;
  v_deleted        int := 0;
  v_live_before    bigint;
  v_live_after     bigint;
  v_bytes_before   bigint;
  v_bytes_after    bigint;
  v_run_id         uuid;
begin
  select count(*) into v_live_before from public.guardian_notifications;
  v_bytes_before := pg_total_relation_size('public.guardian_notifications')
                  + pg_total_relation_size('public.guardian_notifications_archive');

  -- النقل: المقروء الأقدم من 30 يوماً فقط — غير المقروء خارج الجملة
  -- بنيوياً (read_at is not null شرط صريح). الأقدم قراءة أولاً.
  for i in 1..v_max_batches loop
    with picked as (
      select id
      from public.guardian_notifications
      where read_at is not null
        and read_at < v_read_cutoff
      order by read_at asc
      limit v_batch
    ),
    moved as (
      insert into public.guardian_notifications_archive
        (id, teacher_id, student_id, guardian_id, session_id, kind,
         event_at, read_at, created_at, invoice_id, archived_at)
      select gn.id, gn.teacher_id, gn.student_id, gn.guardian_id,
             gn.session_id, gn.kind, gn.event_at, gn.read_at,
             gn.created_at, gn.invoice_id, v_now
      from public.guardian_notifications gn
      join picked p on p.id = gn.id
      on conflict (id) do nothing
      returning id
    )
    delete from public.guardian_notifications gn
    using moved m
    where gn.id = m.id;
    get diagnostics v_moved = row_count;
    v_archived := v_archived + v_moved;
    exit when v_moved < v_batch;
  end loop;

  -- الحذف النهائي: المؤرشف الأقدم من 180 يوماً فقط.
  for i in 1..v_max_batches loop
    delete from public.guardian_notifications_archive
    where id in (
      select id
      from public.guardian_notifications_archive
      where archived_at < v_archive_cutoff
      order by archived_at asc
      limit v_batch
    );
    get diagnostics v_moved = row_count;
    v_deleted := v_deleted + v_moved;
    exit when v_moved < v_batch;
  end loop;

  select count(*) into v_live_after from public.guardian_notifications;
  v_bytes_after := pg_total_relation_size('public.guardian_notifications')
                 + pg_total_relation_size('public.guardian_notifications_archive');

  insert into public.guardian_notification_retention_runs
    (run_at, archived_count, deleted_count,
     live_rows_before, live_rows_after, total_bytes_before, total_bytes_after)
  values
    (v_now, v_archived, v_deleted,
     v_live_before, v_live_after, v_bytes_before, v_bytes_after)
  returning id into v_run_id;

  return jsonb_build_object(
    'run_id', v_run_id,
    'run_at', v_now,
    'archived_count', v_archived,
    'deleted_count', v_deleted,
    'live_rows_before', v_live_before,
    'live_rows_after', v_live_after,
    'total_bytes_before', v_bytes_before,
    'total_bytes_after', v_bytes_after
  );
end $$;

-- داخلية: pg_cron (مالك القاعدة) والأدمن اليدوي فقط — لا عميل أبداً
revoke execute on function public.run_guardian_notification_retention()
  from public, anon, authenticated;

commit;

begin;

-- ----------------------------------------------------------------------------
-- ٥) الجدولة الليلية — بنمط المشروع: اسم ثابت = إعادة تطبيق تحديث
-- ----------------------------------------------------------------------------
create extension if not exists pg_cron;

select cron.schedule(
  'guardian-notifications-retention-nightly',
  '40 2 * * *',
  $$select public.run_guardian_notification_retention()$$
);

commit;

-- ============================================================================
-- نهاية 0132 — جدولا guardian_notifications_archive +
-- guardian_notification_retention_runs | دالة
-- run_guardian_notification_retention (داخلية) | وظيفة cron ليلية
-- guardian-notifications-retention-nightly (02:40 UTC) | فهرس
-- guardian_notifs_read_idx على الجدول الحي.
-- ============================================================================
