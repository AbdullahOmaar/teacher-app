-- ============================================================================
-- 0156 — سكيما النسخ الاحتياطي في ريبو التطوير (مطابقة للي على production)
-- ============================================================================
--
-- ليه الملف ده موجود: جدول `public.backup_runs` ودالة `public.backup_health()`
-- والـpolicy والمنح اتعملوا على production، ونصّهم في الريبو موجود في النسخة
-- المستقرة (`mister-teachers-app/teacher-app`) في `0154_backup_runs_and_second_scheduler.sql`.
-- ريبو التطوير مكانش فيه حاجة منهم، فأي تشغيل migrations من الريبو مكانش شايفهم.
--
-- الرقم 0156 (مش 0154): 0154 و0155 مستخدمين بالفعل في النسخة المستقرة.
--
-- الشكل هنا **مطابق لـproduction بالحرف**: نفس الأعمدة والقبود (checks) ·
-- نفس اسم الفهرس · نفس الـpolicy · نفس توقيع الدالة
-- `(source, last_success_at, hours_ago)` ونفس الجسم ونفس `search_path`.
--
-- آمن يتنفّذ أكتر من مرة: `if not exists` · `drop policy if exists` ·
-- `create or replace function` (التوقيع نفسه فمفيش خطأ) · `grant` متكرر.
--
-- **مش** فيه هنا `cron.schedule` بتاع النسخ ولا التنبيه — دول موجودين في
-- production في الـmigration بتاع النسخة المستقرة، وبيعتمدوا على URL وسر
-- production، ومكانهم مش في ريبو التطوير.

begin;

create table if not exists public.backup_runs (
  id             uuid primary key default gen_random_uuid(),
  source         text not null check (source in ('github', 'pg_cron', 'manual')),
  started_at     timestamptz not null default now(),
  finished_at    timestamptz,
  status         text not null default 'running'
                   check (status in ('running', 'success', 'failed')),
  archive_sha256 text,
  archive_bytes  bigint,
  drive_mister_id text,
  drive_company_id text,
  mail_mister_ok  boolean,
  mail_company_ok boolean,
  error          text
);

-- لو الجدول كان موجود بشكل جزئي: نكمّل الناقص من غير ما نلمس الموجود
alter table public.backup_runs add column if not exists source           text;
alter table public.backup_runs add column if not exists started_at       timestamptz default now();
alter table public.backup_runs add column if not exists finished_at      timestamptz;
alter table public.backup_runs add column if not exists status           text default 'running';
alter table public.backup_runs add column if not exists archive_sha256   text;
alter table public.backup_runs add column if not exists archive_bytes    bigint;
alter table public.backup_runs add column if not exists drive_mister_id  text;
alter table public.backup_runs add column if not exists drive_company_id text;
alter table public.backup_runs add column if not exists mail_mister_ok   boolean;
alter table public.backup_runs add column if not exists mail_company_ok  boolean;
alter table public.backup_runs add column if not exists error            text;

create index if not exists backup_runs_started_idx
  on public.backup_runs (started_at desc);

alter table public.backup_runs enable row level security;

-- سطح أدمن منصة فقط للقراءة؛ الكتابة من الدالة بمفتاح الخدمة.
drop policy if exists backup_runs_admin_read on public.backup_runs;
create policy backup_runs_admin_read on public.backup_runs
  for select using (public.is_platform_admin());

-- آخر نسخة ناجحة لكل مصدر، وعمرها بالساعات.
create or replace function public.backup_health()
returns table (source text, last_success_at timestamptz, hours_ago numeric)
language sql
stable
security definer
set search_path = public, extensions
as $$
  with last_ok as (
    select b.source, max(b.finished_at) as ts
      from public.backup_runs b
     where b.status = 'success'
     group by b.source
  )
  select s.source,
         l.ts,
         round(extract(epoch from (now() - l.ts)) / 3600.0, 1)
    from (values ('github'), ('pg_cron')) as s(source)
    left join last_ok l on l.source = s.source;
$$;

revoke execute on function public.backup_health() from public, anon;
grant execute on function public.backup_health() to authenticated, service_role;

grant select on public.backup_runs to authenticated;
grant all on public.backup_runs to service_role;

commit;
