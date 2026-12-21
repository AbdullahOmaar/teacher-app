-- 0168_down — إرجاع home_payload لحالته قبل فلتر الأرشفة
-- 0168 عدّل نص الدالة بـreplace؛ هنا بنعمل replace عكسي بنفس الطريقة.
-- idempotent: لو الفلتر مش موجود مبيعملش حاجة.
do $do$
declare
  d text;
begin
  d := pg_get_functiondef('public.home_payload(uuid,date)'::regprocedure);
  if position('b.archived_at is null' in d) > 0 then
    d := replace(d, ' and b.archived_at is null', '');
    execute d;
  end if;
end $do$;
