-- ============================================================================
-- 0157 — المصادر المراقَبة للنسخ + دالة كشف التأخر
-- ============================================================================
--
-- الاتنين موجودين على production ومش موجودين في أي migration في الريبو:
--   • public.backup_watched_sources (جدول + RLS + policy)
--   • public.backup_stale_sources(p_max_hours integer default 26)
--
-- الشكل هنا مأخوذ من production مباشرةً (information_schema + pg_get_functiondef)
-- ومطابق بالحرف. آمن يتنفّذ أكتر من مرة.
--
-- ملاحظة: الجداول المؤقتة `_backup_*_20261211` اللي على production **مش**
-- هنا — دول نسخ مؤقتة من مسح بيانات ١١ ديسمبر، مش جزء من السكيما.
--
-- التطبيق على production مش اتعمل. الملف ده تسجيل للسكيما بس.

begin;

create table if not exists public.backup_watched_sources (
  source   text primary key,
  added_at timestamptz not null default now(),
  note     text
);

do $do$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'backup_watched_sources_source_check'
  ) then
    execute $c$
      alter table public.backup_watched_sources
        add constraint backup_watched_sources_source_check
        check (source = any (array['github'::text, 'pg_cron'::text]))
    $c$;
  end if;
end
$do$;

alter table public.backup_watched_sources enable row level security;

drop policy if exists backup_watched_sources_admin_read on public.backup_watched_sources;
create policy backup_watched_sources_admin_read on public.backup_watched_sources
  for select
  using (public.is_platform_admin());

create or replace function public.backup_stale_sources(p_max_hours integer default 26)
returns table (source text, last_success_at timestamptz, hours_ago numeric)
language sql
stable
security definer
set search_path = public, extensions
as $fn$
  select h.source, h.last_success_at, h.hours_ago
    from public.backup_health() h
   where h.last_success_at is null
      or h.hours_ago > p_max_hours;
$fn$;

revoke execute on function public.backup_stale_sources(integer) from public, anon;
grant execute on function public.backup_stale_sources(integer) to authenticated, service_role;

grant select on public.backup_watched_sources to authenticated;
grant all on public.backup_watched_sources to service_role;

insert into public.backup_watched_sources (source, note)
values ('pg_cron', 'المصدر الشغّال — 03:00 UTC (05:00 القاهرة) يوميًا')
on conflict (source) do nothing;

commit;
