-- 0170_down — إزالة حارس محاولات الدخول
-- بيمسح الدالتين والجدول. مفيش أي بيانات تانية بتعتمد عليهم.
begin;
drop function if exists public.login_guard_record(text, boolean);
drop function if exists public.login_guard_check(text);
drop function if exists public.login_email_hash(text);
drop function if exists public.login_client_ip();
drop table if exists public.login_attempts;
commit;
