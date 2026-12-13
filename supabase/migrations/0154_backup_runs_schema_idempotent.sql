-- 0154 — سكيما النسخ الاحتياطي كاملة ومتكرّرة الأمان (idempotent)
--
-- ليه الملف ده موجود:
-- جدول public.backup_runs ودالة public.backup_health() والـpolicy والمنح
-- اتعملوا على production مباشرة (من غير migration في الريبو). ده معناه إن
-- أي تشغيل migrations من الريبو مكانش عارف إنهم موجودين، وأي migration جديدة
-- بتفترض سكيما نضيفة كانت ممكن تكسرهم أو تمسحهم.
--
-- الملف ده بيثبّت الشكل في الريبو بشكل **آمن يتنفّذ أكتر من مرة**:
--   • create table if not exists  → مش بيمسح جدول موجود
--   • add column if not exists    → مش بيمسح أعمدة موجودة ولا بيغيّر أنواعها
--   • create index if not exists
--   • drop policy if exists + create policy → نفس الاسم، نفس المنطق
--   • grant / revoke             → متكرر بأمان
--   • الدالة بتتعمل **بس لو مش موجودة** (مش بتستبدل نسخة production)
--
-- الحارس الحقيقي للقراءة هو RLS (is_platform_admin())، والمنح بيفتح الباب
-- للـPostgREST بس.

-- ١) الجدول
create table if not exists public.backup_runs (
  id               uuid primary key default gen_random_uuid(),
  source           text,
  started_at       timestamptz not null default now(),
  finished_at      timestamptz,
  status           text,
  archive_sha256   text,
  archive_bytes    bigint,
  drive_mister_id  text,
  drive_company_id text,
  mail_mister_ok   boolean,
  mail_company_ok  boolean,
  error            text
);

-- ١.ب) استكمال أي عمود ناقص لو الجدول كان موجود بشكل جزئي
alter table public.backup_runs add column if not exists source           text;
alter table public.backup_runs add column if not exists started_at       timestamptz not null default now();
alter table public.backup_runs add column if not exists finished_at      timestamptz;
alter table public.backup_runs add column if not exists status           text;
alter table public.backup_runs add column if not exists archive_sha256   text;
alter table public.backup_runs add column if not exists archive_bytes    bigint;
alter table public.backup_runs add column if not exists drive_mister_id  text;
alter table public.backup_runs add column if not exists drive_company_id text;
alter table public.backup_runs add column if not exists mail_mister_ok   boolean;
alter table public.backup_runs add column if not exists mail_company_ok  boolean;
alter table public.backup_runs add column if not exists error            text;

create index if not exists backup_runs_started_at_idx on public.backup_runs (started_at desc);
create index if not exists backup_runs_source_started_idx on public.backup_runs (source, started_at desc);

-- ٢) RLS: القراءة لأدمن المنصة بس
alter table public.backup_runs enable row level security;

drop policy if exists backup_runs_admin_read on public.backup_runs;
create policy backup_runs_admin_read on public.backup_runs
  for select
  to authenticated
  using (public.is_platform_admin());

-- ٣) المنح
grant select on public.backup_runs to authenticated;
grant all on public.backup_runs to service_role;

-- ٤) دالة الحالة — بتتعمل بس لو مش موجودة، فمش بتستبدل نسخة production
do $do$
begin
  if not exists (
    select 1
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname = 'backup_health'
      and p.pronargs = 0
  ) then
    execute $fn$
      create function public.backup_health()
      returns table (
        source              text,
        last_started_at     timestamptz,
        last_success_at     timestamptz,
        last_status         text,
        hours_since_success numeric,
        last_error          text,
        runs_last_7d        bigint
      )
      language plpgsql
      stable
      security definer
      set search_path = public, pg_temp
      as $body$
      begin
        if not public.is_platform_admin() then
          raise exception 'not authorized' using errcode = '42501';
        end if;

        return query
        with agg as (
          select b.source,
                 max(b.started_at) as last_started_at,
                 max(b.finished_at) filter (where b.status = 'success') as last_success_at,
                 count(*) filter (where b.started_at >= now() - interval '7 days') as runs_last_7d
          from public.backup_runs b
          where b.source is not null
          group by b.source
        )
        select a.source,
               a.last_started_at,
               a.last_success_at,
               (select b.status from public.backup_runs b
                 where b.source = a.source
                 order by b.started_at desc limit 1) as last_status,
               case when a.last_success_at is null then null
                    else round(extract(epoch from (now() - a.last_success_at)) / 3600.0, 1)
               end as hours_since_success,
               (select b.error from public.backup_runs b
                 where b.source = a.source and b.status = 'failed'
                 order by b.started_at desc limit 1) as last_error,
               a.runs_last_7d
        from agg a
        order by a.source;
      end;
      $body$;
    $fn$;
  end if;
end
$do$;

-- ٥) منح التنفيذ — بيتنفّذ بس لو فيه دالة بدون باراميترات بالاسم ده
do $do$
begin
  if exists (
    select 1
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname = 'backup_health'
      and p.pronargs = 0
  ) then
    execute 'grant execute on function public.backup_health() to authenticated';
  end if;
end
$do$;
