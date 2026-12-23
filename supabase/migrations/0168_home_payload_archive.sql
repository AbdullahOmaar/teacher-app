-- 0168_home_payload_archive.sql
-- الرئيسية: كارت «فواتير غير مسددة» كان لسه بيعدّ الفواتير المؤرشفة،
-- لأن home_payload بيرجّع صفوف invoice_balances كلها بلا فلتر أرشفة.
-- الفلتر هنا على استعلام الملخص في الدالة بس (المفتاح 'invoice_balances')،
-- والـ view نفسه ما اتلمسش خالص — عشان فلتر «المؤرشفة» في الفواتير
-- وكارت الأرشفة محتاجين المبالغ زي ما هي.
-- idempotent: بيفحص وجود الفلتر الأول قبل ما يعدّل.

do $do$
declare
  d text;
begin
  d := pg_get_functiondef('public.home_payload(uuid,date)'::regprocedure);
  if position('b.archived_at is null' in d) = 0 then
    d := replace(
      d,
      'from public.invoice_balances b where b.teacher_id = p_teacher_id',
      'from public.invoice_balances b where b.teacher_id = p_teacher_id and b.archived_at is null'
    );
    execute d;
  end if;
end $do$;
