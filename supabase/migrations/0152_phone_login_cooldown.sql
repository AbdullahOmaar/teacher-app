-- ===========================================================================
-- 0152 — تبريد الدخول بالرقم: ١٠ دقايق، عدّاد بيصفّر بالنجاح، وretry_after
-- قرار المالك 2026-12-12: التبريد ١٠ دقايق بالظبط (كان ١٥)، على الرقم لا
-- على الـIP، ومفيش أي قفل دائم. المستخدم لازم يعرف يستنى قد إيه.
-- ===========================================================================

-- الحدّ الافتراضي ١٠ دقايق بدل ١٥
create or replace function public.phone_login_rate_ok(
  p_phone text,
  p_window_minutes int default 10,
  p_max_attempts int default 5
)
returns boolean
language sql
security definer
set search_path = public
as $$
  select coalesce((
    select count(*) < p_max_attempts
      from public.phone_login_attempts
     where phone = public.phone_login_norm(p_phone)
       and succeeded = false
       and attempted_at > now() - make_interval(mins => p_window_minutes)
  ), true);
$$;

revoke execute on function public.phone_login_rate_ok(text, int, int) from public, anon, authenticated;

-- الثواني الباقية لحد ما التبريد يخلص (٠ لو مش متبريد)
create or replace function public.phone_login_retry_after(
  p_phone text,
  p_window_minutes int default 10,
  p_max_attempts int default 5
)
returns int
language sql
security definer
set search_path = public
as $$
  select case
    when public.phone_login_rate_ok(p_phone, p_window_minutes, p_max_attempts) then 0
    else coalesce((
      select greatest(0, ceil(extract(epoch from (
        min(s.attempted_at) + make_interval(mins => p_window_minutes) - now()
      ))))::int
        from (
          select attempted_at
            from public.phone_login_attempts
           where phone = public.phone_login_norm(p_phone)
             and succeeded = false
             and attempted_at > now() - make_interval(mins => p_window_minutes)
           order by attempted_at desc
           limit p_max_attempts
        ) s
    ), p_window_minutes * 60)
  end;
$$;

revoke execute on function public.phone_login_retry_after(text, int, int) from public, anon, authenticated;

-- الدالة محتاجة تطبّع الرقم مرة واحدة قبل ما تسجّل المحاولة (وإلا التحايل
-- بصيغة +20 بيلفّ على العدّاد)، وتصفّر العدّاد بعد نجاح الدخول.
grant execute on function public.phone_login_norm(text) to service_role;
grant execute on function public.phone_login_rate_ok(text, int, int) to service_role;
grant execute on function public.phone_login_retry_after(text, int, int) to service_role;
grant select, delete on public.phone_login_attempts to service_role;
