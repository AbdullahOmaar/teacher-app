-- 0170 — حارس محاولات الدخول (طلب مالك 2026-12-18)
--
-- الهدف: ٥ محاولات دخول فاشلة كحد أقصى لكل مستخدم في ١٥ دقيقة، وحد
-- مستقل لكل IP. حدود Supabase Auth المدمجة لكل IP/ساعة مش كافية لوحدها
-- (مفيش حد لكل حساب، ومهاجم بيوزّع المحاولات على IPs).
--
-- التصميم:
--  * login_attempts: سجل المحاولات (بصمة الإيميل مش الإيميل نفسه، والـIP).
--  * login_guard_check(p_email): بيرجّع {allowed, retry_after_seconds}
--    ويقرأ الـIP من ترويسات PostgREST (x-forwarded-for).
--  * login_guard_record(p_email, p_ok): بيسجّل المحاولة ونتيجتها.
--  * الجدول بلا أي صلاحية مباشرة لـanon/authenticated — الوصول عبر الدالتين فقط.
--  * تنظيف تلقائي: أي محاولة أقدم من ٢٤ ساعة تُحذف عند كل فحص (رخيص ومحدود).

create table if not exists public.login_attempts (
  id bigserial primary key,
  email_hash text not null,
  ip text,
  ok boolean not null default false,
  attempted_at timestamptz not null default now()
);

create index if not exists login_attempts_email_time_idx
  on public.login_attempts (email_hash, attempted_at desc);
create index if not exists login_attempts_ip_time_idx
  on public.login_attempts (ip, attempted_at desc);

alter table public.login_attempts enable row level security;
revoke all on public.login_attempts from anon, authenticated;

/** بصمة الإيميل: sha256 للنص المطبَّع (حروف صغيرة، بلا مسافات) */
create or replace function public.login_email_hash(p_email text)
returns text
language sql
immutable
as $$
  select encode(digest(lower(btrim(coalesce(p_email, ''))), 'sha256'), 'hex')
$$;

/** IP الطالب من ترويسات PostgREST (أول عنوان في x-forwarded-for) */
create or replace function public.login_client_ip()
returns text
language plpgsql
stable
as $$
declare
  v_headers json;
  v_ip text;
begin
  begin
    v_headers := current_setting('request.headers', true)::json;
  exception when others then
    v_headers := null;
  end;
  v_ip := coalesce(v_headers->>'x-forwarded-for', v_headers->>'cf-connecting-ip', '');
  v_ip := btrim(split_part(coalesce(v_ip, ''), ',', 1));
  return nullif(v_ip, '');
end
$$;

/**
 * فحص قبل المحاولة: مسموح؟ ولو ممنوع، كام ثانية باقية؟
 * الحد: ٥ محاولات فاشلة / ١٥ دقيقة لكل إيميل، و٢٠ / ١٥ دقيقة لكل IP.
 */
create or replace function public.login_guard_check(p_email text)
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'extensions'
as $$
declare
  c_window constant interval := interval '15 minutes';
  c_email_max constant int := 5;
  c_ip_max constant int := 20;
  v_hash text := public.login_email_hash(p_email);
  v_ip text := public.login_client_ip();
  v_email_fail int;
  v_ip_fail int;
  v_next timestamptz;
begin
  delete from public.login_attempts where attempted_at < now() - interval '24 hours';

  select count(*), min(attempted_at) filter (where true)
    into v_email_fail, v_next
    from public.login_attempts
   where email_hash = v_hash and ok = false and attempted_at > now() - c_window;

  select count(*) into v_ip_fail
    from public.login_attempts
   where v_ip is not null and ip = v_ip and ok = false and attempted_at > now() - c_window;

  if v_email_fail >= c_email_max or v_ip_fail >= c_ip_max then
    return jsonb_build_object(
      'allowed', false,
      'retry_after_seconds', greatest(
        1,
        ceil(extract(epoch from ((v_next + c_window) - now())))::int
      )
    );
  end if;

  return jsonb_build_object('allowed', true, 'retry_after_seconds', 0);
end
$$;

/** تسجيل نتيجة المحاولة (نجاح = بيتشال بيه عدّاد الفشل ضمن النافذة) */
create or replace function public.login_guard_record(p_email text, p_ok boolean)
returns void
language plpgsql
security definer
set search_path to 'public', 'extensions'
as $$
begin
  insert into public.login_attempts (email_hash, ip, ok)
  values (public.login_email_hash(p_email), public.login_client_ip(), coalesce(p_ok, false));

  if coalesce(p_ok, false) then
    update public.login_attempts
       set ok = true
     where email_hash = public.login_email_hash(p_email)
       and ok = false
       and attempted_at > now() - interval '15 minutes';
  end if;
end
$$;

revoke all on function public.login_guard_check(text) from public;
revoke all on function public.login_guard_record(text, boolean) from public;
grant execute on function public.login_guard_check(text) to anon, authenticated;
grant execute on function public.login_guard_record(text, boolean) to anon, authenticated;
