-- 0147: سعة المجموعة تُنفَّذ على مستوى الجدول نفسه، مش في الدوال بس.
--
-- الجذر (عيب e2e ١١ ديسمبر): الحماية كانت موجودة جوه
-- create_student_with_enrollments وimport_students_bulk_core فقط. أي
-- تسجيل مباشر في جدول enrollments — وهو المسار اللي بيستخدمه
-- upsertEnrollment في الواجهة (تسجيل طالب موجود في مجموعة من صفحة
-- المجموعة أو صفحة الطالب، وقبول طلب حجز) — كان معتمد على حارس عميل
-- فقط. أي عميل تاني، أو سباق بين قراءة العدّ والكتابة، أو عميل بلا
-- الحارس = تسجيل فوق السعة بلا أي رفض.
--
-- القاعدة (نفس قاعدة 0127 الموحّدة): المؤرشف (students.paused) لا يشغل
-- مقعداً؛ السعة null = بلا حد؛ وتحديث تسجيل قائم في نفس المجموعة لا
-- يستهلك مقعداً جديداً. الرفض بنفس إشارة الدوال 'group_full:<السعة>'
-- عشان العميل يترجمها لنفس الرسالة العربية في كل المسارات.

create or replace function public.enforce_group_capacity()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_capacity int;
  v_paused boolean;
  v_active int;
begin
  -- تحديث تسجيل قائم داخل نفس المجموعة (سعر خاص/حصص مسبقة) لا يستهلك مقعداً
  if tg_op = 'UPDATE' and old.group_id = new.group_id then
    return new;
  end if;

  select g.capacity into v_capacity
    from public.groups g
   where g.id = new.group_id
     and g.teacher_id = new.teacher_id;
  if v_capacity is null then
    return new;
  end if;

  select s.paused into v_paused
    from public.students s
   where s.id = new.student_id;
  if coalesce(v_paused, false) then
    return new;
  end if;

  select count(*) into v_active
    from public.enrollments e
    join public.students s on s.id = e.student_id
   where e.group_id = new.group_id
     and e.teacher_id = new.teacher_id
     and s.paused = false
     and e.id <> new.id;

  if v_active >= v_capacity then
    raise exception 'group_full:%s', v_capacity using errcode = 'P0001';
  end if;

  return new;
end;
$$;

drop trigger if exists enrollments_capacity_guard on public.enrollments;
create trigger enrollments_capacity_guard
  before insert or update of group_id on public.enrollments
  for each row execute function public.enforce_group_capacity();

comment on function public.enforce_group_capacity() is
  'سعة المجموعة على مستوى الجدول (0147): يرفض أي تسجيل فوق السعة بإشارة group_full:<السعة>، ويستبعد المؤرشف، ولا يستهلك مقعداً عند تحديث تسجيل قائم.';
