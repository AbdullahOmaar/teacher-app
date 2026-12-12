-- ===========================================================================
-- 0151 — بحث خادمي عن حساب الدخول بالرقم (الدخول بالرقم)
--
-- المشكلة: حسابات المدرسين مسجّلة بإيميل في auth.users، والرقم في
-- public.teachers.phone. فالدخول برقم + باسورد محتاج خطوة خادمية تربط
-- الرقم بالإيميل، من غير ما تكشف الإيميل لأي عميل.
--
-- الحل: دالة security definer واحدة phone_login_email مسحوبة من anon
-- و authenticated، وممنوحة لـ service_role فقط. تُستدعى حصراً من داخل
-- Edge Function phone-login، اللي هي كمان اللي بتتحقق من الباسورد عبر
-- Supabase Auth — فالباسورد ما بيوصلش لقاعدة البيانات هنا خالص.
--
-- حدود المحاولات: جدول phone_login_attempts + دالة phone_login_rate_ok.
-- ===========================================================================

create table if not exists public.phone_login_attempts (
  id           bigserial primary key,
  phone        text not null,
  succeeded    boolean not null default false,
  attempted_at timestamptz not null default now()
);

create index if not exists phone_login_attempts_phone_idx
  on public.phone_login_attempts (phone, attempted_at desc);

alter table public.phone_login_attempts enable row level security;
revoke all on public.phone_login_attempts from public, anon, authenticated;
revoke all on sequence public.phone_login_attempts_id_seq from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- تطبيع الرقم: يقبل 01… / +20… / 0020… / 20… ويرجّع 01xxxxxxxxx أو null.
-- نفس منطق portal_norm_phone بتاعة 0041 — مفيش تطبيعين في النظام.
-- ---------------------------------------------------------------------------
create or replace function public.phone_login_norm(p_phone text)
returns text
language plpgsql
immutable
set search_path = public
as $$
declare
  d text := regexp_replace(coalesce(p_phone, ''), '\D', '', 'g');
begin
  if left(d, 4) = '0020' then
    d := '0' || substr(d, 5);
  elsif left(d, 2) = '20' and length(d) = 12 then
    d := '0' || substr(d, 3);
  end if;
  if d ~ '^01[0125][0-9]{8}$' then
    return d;
  end if;
  return null;
end $$;

revoke execute on function public.phone_login_norm(text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- الإيميل المطابق للرقم — null لو مفيش تطابق أو الرقم غير صالح.
-- يستثني الحسابات المشتقة (@phone.mister.app) لأنها ممنوعة بـ0150.
-- ---------------------------------------------------------------------------
create or replace function public.phone_login_email(p_phone text)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_norm  text := public.phone_login_norm(p_phone);
  v_email text;
begin
  if v_norm is null then
    return null;
  end if;

  select u.email
    into v_email
    from public.teachers t
    join auth.users u on u.id = t.id
   where public.phone_login_norm(t.phone) = v_norm
     and u.email is not null
     and u.email not like '%@phone.mister.app'
   limit 1;

  return v_email;
end $$;

revoke execute on function public.phone_login_email(text) from public, anon, authenticated;
grant execute on function public.phone_login_email(text) to service_role;

-- ---------------------------------------------------------------------------
-- حد المحاولات: 5 محاولات فاشلة / 15 دقيقة لكل رقم.
-- ---------------------------------------------------------------------------
create or replace function public.phone_login_rate_ok(
  p_phone text,
  p_window_minutes int default 15,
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
grant execute on function public.phone_login_rate_ok(text, int, int) to service_role;

comment on function public.phone_login_email(text) is
  '2026-12-12: يربط رقم المدرس (public.teachers.phone) بإيميل حسابه في auth.users. service_role فقط — يُستدعى من Edge Function phone-login.';
