-- ============================================================================
-- 0082 — إنشاء طالب وتسجيله ذرياً (دفعات تست زين 5 — MR-D16):
-- نموذج الطالب كان ينشئ صف الطالب أولاً ثم يسجّله في المجموعات نداءً
-- نداءً؛ فإن رُفض التسجيل (سعة ممتلئة/مجموعة مؤرشفة) بقي الطالب يتيماً
-- بلا مجموعة، والضغطة الثانية كانت تنشئه مكرراً. هذه الدالة تجعل
-- الإنشاء + التسجيل عملية واحدة: أي رفض يتراجع عن الكل — بلا طالب
-- يتيم إطلاقاً. نفس المسار يُستخدم في الاستيراد (ملف/نص سريع) فلا
-- يترك الاستيراد طالباً بلا مجموعة عند فشل تسجيله.
--
-- الضمانات داخل الدالة (معاملة واحدة):
-- • التفويض: المالك أو عضو بـ can_manage_students — بلا جلسة يُرفض الكل.
-- • الاسم غير فارغ (1..200 حرفاً)؛ والموبايلان — عند وجودهما — بنفس
--   قاعدة العميل (normalizeEgyptianPhone): ‏01… / +20… / 0020… / 20…
--   أو الجزء الوطني، ببادئة مصرية صحيحة — وإلا رفض برسالة مميزة.
-- • المجموعة: موجودة لنفس المدرس، غير مؤرشفة، وبها مكان — قفل صف
--   المجموعة (FOR UPDATE) يسرّع فحص السعة ضد تسجيلين متزامنين.
-- • حد الطلاب (0062): تريجر students_limit_trg يبقى الحارس النهائي.
-- • الكود العام: الممرَّر صراحة (الاستيراد ذهاباً وإياباً) يُحترم،
--   والفارغ يولّده تريجر students_set_public_code كاليوم.
--
-- التطبيق عند بوابة تجميد فيز 2 + QA (قاعدة 2026-11-25)؛ قسم authz
-- ‏0082 يتخطى نفسه حتى التطبيق.
-- ============================================================================

create or replace function public.create_student_with_enrollments(
  p_teacher_id uuid,
  p_student jsonb,
  p_enrollments jsonb,
  p_public_code text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_student public.students%rowtype;
  v_enr jsonb;
  v_group_id uuid;
  v_capacity int;
  v_archived timestamptz;
  v_group_name text;
  v_count int;
  v_price numeric;
  v_prepaid int;
  v_name text;
  v_phone text;
  v_guardian_phone text;
  v_digits text;
  v_national text;
begin
  -- الحارس يعمل أيضاً عند غياب الجلسة: بلا auth.uid() يرفض الكل.
  if not (public.is_teacher_owner(p_teacher_id)
          or public.member_has_permission(p_teacher_id, 'can_manage_students')) then
    raise exception 'forbidden';
  end if;

  if p_student is null or jsonb_typeof(p_student) <> 'object' then
    raise exception 'invalid student';
  end if;
  if p_enrollments is not null and jsonb_typeof(p_enrollments) <> 'array' then
    raise exception 'invalid enrollments';
  end if;

  v_name := btrim(coalesce(p_student ->> 'name', ''));
  if char_length(v_name) < 1 or char_length(v_name) > 200 then
    raise exception 'invalid name';
  end if;

  -- موبايل الطالب: نفس قبول العميل — مسافات/شرطات/أقواس تُنزع، ثم
  -- ‏+20/0020/20/0 تُجرَّد للجزء الوطني (10 أرقام تبدأ بـ 1).
  v_phone := regexp_replace(coalesce(p_student ->> 'phone', ''), '[\s\-()]', '', 'g');
  if v_phone <> '' then
    v_digits := v_phone;
    if v_digits like '+%' then
      v_digits := substr(v_digits, 2);
    end if;
    if v_digits !~ '^[0-9]+$' then
      raise exception 'invalid phone';
    end if;
    if left(v_digits, 4) = '0020' then
      v_national := substr(v_digits, 5);
    elsif left(v_digits, 2) = '20' and char_length(v_digits) = 12 then
      v_national := substr(v_digits, 3);
    elsif left(v_digits, 1) = '0' and char_length(v_digits) = 11 then
      v_national := substr(v_digits, 2);
    elsif char_length(v_digits) = 10 then
      v_national := v_digits;
    else
      raise exception 'invalid phone';
    end if;
    if v_national !~ '^1[0125][0-9]{8}$' then
      raise exception 'invalid phone';
    end if;
  end if;

  v_guardian_phone := regexp_replace(coalesce(p_student ->> 'guardian_phone', ''), '[\s\-()]', '', 'g');
  if v_guardian_phone <> '' then
    v_digits := v_guardian_phone;
    if v_digits like '+%' then
      v_digits := substr(v_digits, 2);
    end if;
    if v_digits !~ '^[0-9]+$' then
      raise exception 'invalid guardian phone';
    end if;
    if left(v_digits, 4) = '0020' then
      v_national := substr(v_digits, 5);
    elsif left(v_digits, 2) = '20' and char_length(v_digits) = 12 then
      v_national := substr(v_digits, 3);
    elsif left(v_digits, 1) = '0' and char_length(v_digits) = 11 then
      v_national := substr(v_digits, 2);
    elsif char_length(v_digits) = 10 then
      v_national := v_digits;
    else
      raise exception 'invalid guardian phone';
    end if;
    if v_national !~ '^1[0125][0-9]{8}$' then
      raise exception 'invalid guardian phone';
    end if;
  end if;

  insert into public.students (
    teacher_id, public_code, name, grade, school, phone,
    guardian_name, guardian_phone, level_note, paused
  ) values (
    p_teacher_id,
    nullif(btrim(coalesce(p_public_code, '')), ''),
    v_name,
    nullif(btrim(coalesce(p_student ->> 'grade', '')), ''),
    nullif(btrim(coalesce(p_student ->> 'school', '')), ''),
    nullif(v_phone, ''),
    nullif(btrim(coalesce(p_student ->> 'guardian_name', '')), ''),
    nullif(v_guardian_phone, ''),
    nullif(btrim(coalesce(p_student ->> 'level_note', '')), ''),
    coalesce((p_student ->> 'paused')::boolean, false)
  )
  returning * into v_student;

  for v_enr in select * from jsonb_array_elements(coalesce(p_enrollments, '[]'::jsonb))
  loop
    if jsonb_typeof(v_enr) <> 'object' or v_enr ->> 'group_id' is null then
      raise exception 'invalid enrollment';
    end if;
    begin
      v_group_id := (v_enr ->> 'group_id')::uuid;
    exception when others then
      raise exception 'invalid enrollment';
    end;
    -- قفل صف المجموعة: فحص السعة يتسرّع ضد تسجيلين متزامنين.
    select g.capacity, g.archived_at, g.name
      into v_capacity, v_archived, v_group_name
      from public.groups g
     where g.id = v_group_id
       and g.teacher_id = p_teacher_id
       for update;
    if not found then
      raise exception 'invalid group';
    end if;
    if v_archived is not null then
      raise exception 'group_archived:%s', v_group_name;
    end if;
    if v_capacity is not null then
      select count(*) into v_count
        from public.enrollments e
       where e.teacher_id = p_teacher_id
         and e.group_id = v_group_id;
      if v_count >= v_capacity then
        raise exception 'group_full:%s', v_capacity;
      end if;
    end if;
    if v_enr ->> 'price_override' is not null
       and (v_enr ->> 'price_override') !~ '^[0-9]+(\.[0-9]+)?$' then
      raise exception 'invalid price';
    end if;
    v_price := case when v_enr ->> 'price_override' is null
                    then null
                    else (v_enr ->> 'price_override')::numeric end;
    if v_price is not null and v_price < 0 then
      raise exception 'invalid price';
    end if;
    if v_enr ->> 'prepaid_sessions' is not null
       and (v_enr ->> 'prepaid_sessions') !~ '^[0-9]+$' then
      raise exception 'invalid prepaid';
    end if;
    v_prepaid := case when v_enr ->> 'prepaid_sessions' is null
                      then null
                      else (v_enr ->> 'prepaid_sessions')::int end;
    if v_prepaid is not null and v_prepaid < 0 then
      raise exception 'invalid prepaid';
    end if;
    insert into public.enrollments (
      teacher_id, student_id, group_id, price_override, prepaid_sessions
    ) values (
      p_teacher_id, v_student.id, v_group_id, v_price, v_prepaid
    )
    on conflict (student_id, group_id) do update set
      price_override = excluded.price_override,
      prepaid_sessions = excluded.prepaid_sessions;
  end loop;

  return to_jsonb(v_student);
end $$;

revoke execute on function public.create_student_with_enrollments(uuid, jsonb, jsonb, text)
  from public, anon;
grant execute on function public.create_student_with_enrollments(uuid, jsonb, jsonb, text)
  to authenticated;
