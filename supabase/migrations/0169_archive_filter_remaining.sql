-- 0169_archive_filter_remaining.sql
-- كمّل فلتر الأرشفة في الأماكن التلاتة اللي فاضلة (الديمو):
--   ١. home_payload → overdue_balances  (كارت «معرّضون للفقد»)
--   ٢. alerts_payload → invoice_balances_due  (الجرس / تنبيه المستحقات)
--   ٣. student_balances view  (رصيد الطالب)
-- الشرط بس اللي بيتغير: archived_at is null. مفيش أي إعادة كتابة لمنطق.
-- الـ invoice_balances view نفسه ما اتلمسش (فلتر «المؤرشفة» محتاج المبالغ).
-- idempotent: كل تعديل محروس بفحص وجود الفلتر قبل التنفيذ.

do $do$
declare
  d text;
begin
  -- ١. home_payload → overdue_balances
  d := pg_get_functiondef('public.home_payload(uuid,date)'::regprocedure);
  if position('and b.period_month < v_ms' in d) > 0
     and d !~ 'b\.teacher_id = p_teacher_id and b\.archived_at is null\s+and b\.balance > 0\s+and b\.period_month < v_ms' then
    d := regexp_replace(
      d,
      'where b\.teacher_id = p_teacher_id(\s+)and b\.balance > 0(\s+)and b\.period_month < v_ms',
      'where b.teacher_id = p_teacher_id and b.archived_at is null\1and b.balance > 0\2and b.period_month < v_ms'
    );
    execute d;
  end if;
end $do$;

do $do$
declare
  d text;
begin
  -- ٢. alerts_payload → invoice_balances_due
  d := pg_get_functiondef('public.alerts_payload(uuid,date)'::regprocedure);
  if d !~ 'from public\.invoice_balances b\s+where b\.teacher_id = p_teacher_id and b\.balance > 0 and b\.archived_at is null' then
    d := regexp_replace(
      d,
      'from public\.invoice_balances b(\s+)where b\.teacher_id = p_teacher_id and b\.balance > 0',
      'from public.invoice_balances b\1where b.teacher_id = p_teacher_id and b.balance > 0 and b.archived_at is null'
    );
    execute d;
  end if;
end $do$;

do $do$
declare
  v text;
begin
  -- ٣. student_balances view (الرصيد = مجموع الفواتير غير المؤرشفة)
  v := pg_get_viewdef('public.student_balances');
  -- pg_get_viewdef بيرجّع الاسم من غير سكيمة (FROM invoice_balances)، فالباترن بيغطي الحالتين
  if position('archived_at' in v) = 0 then
    v := regexp_replace(v, 'FROM (public\.)?invoice_balances', 'FROM public.invoice_balances WHERE archived_at is null', 'i');
    execute 'create or replace view public.student_balances with (security_invoker = true) as ' || v;
  end if;
end $do$;
