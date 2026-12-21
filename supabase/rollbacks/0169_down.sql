-- 0169_down — إرجاع فلاتر الأرشفة في alerts_payload وstudent_balances
-- 0169 عدّل نص دالتين/فيو بـregex؛ هنا إزالة شرط الأرشفة اللي أضافه.
-- idempotent: لو الشرط مش موجود مبيعملش حاجة.
do $do$
declare
  d text;
begin
  d := pg_get_functiondef('public.alerts_payload(uuid,date)'::regprocedure);
  if position('archived_at is null' in d) > 0 then
    d := regexp_replace(d, '\s+and b\.archived_at is null', '', 'g');
    execute d;
  end if;
end $do$;

do $do$
declare
  v text;
begin
  v := pg_get_viewdef('public.student_balances');
  if position('archived_at' in v) > 0 then
    v := regexp_replace(v, 'FROM public\.invoice_balances WHERE archived_at is null', 'FROM public.invoice_balances', 'i');
    execute 'create or replace view public.student_balances with (security_invoker = true) as ' || v;
  end if;
end $do$;
