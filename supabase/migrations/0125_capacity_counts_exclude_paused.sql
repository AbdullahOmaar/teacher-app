-- 0125: عدّ سعة المجموعات يستبعد الطلاب المؤرشفين (MR-D105) + فصل خطأ
-- طول اسم الطالب عن خطأ غيابه (MR-D107).
--
-- الجذر: عدّادات السعة الخادمية في create_student_with_enrollments
-- وimport_students_bulk_core كانت تعدّ كل التسجيلات — بينما عدّ العميل
-- (MR-D32: fetchActiveEnrollmentCounts) وassertRestoreCapacity يستبعدان
-- المؤرشف (paused). فأرشفة طالب كانت تترك مقعده محجوزاً خادمياً: البطاقة
-- تعرض مقعداً حراً والإضافة تُرفض group_full. القاعدة الموحّدة من هنا:
-- المؤرشف لا يشغل مقعداً في أي مسار قبول (إضافة ذرية/استيراد/إعادة
-- تفعيل). و«name too long» إشارة خادمية مستقلة حتى يعرض العميل رسالة
-- الطول لا رسالة «إلزامي» (0082 كان يرمي invalid name للحالتين).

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
  if char_length(v_name) < 1 then
    raise exception 'invalid name';
  end if;
  if char_length(v_name) > 200 then
    raise exception 'name too long';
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
        join public.students s on s.id = e.student_id
       where e.teacher_id = p_teacher_id
         and e.group_id = v_group_id
         and not s.paused;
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

create or replace function public.import_students_bulk_core(
  p_teacher_id uuid,
  p_rows jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_ent jsonb;
  v_limit int;
  v_running int;
  v_groups jsonb := '{}'::jsonb;
  v_group_counts jsonb := '{}'::jsonb;
  v_existing_codes jsonb := '{}'::jsonb;
  v_admitted_codes jsonb := '{}'::jsonb;
  v_errors jsonb := '{}'::jsonb;
  v_ids jsonb := '{}'::jsonb;
  v_students jsonb := '{}'::jsonb;
  v_rec record;
  v_student jsonb;
  v_enrollments jsonb;
  v_code text;
  v_name text;
  v_phone text;
  v_guardian_phone text;
  v_paused_raw text;
  v_paused boolean;
  v_err text;
  v_enr jsonb;
  v_gid_text text;
  v_gid uuid;
  v_group jsonb;
  v_provisional jsonb;
  v_fallback boolean := false;
  v_item jsonb;
  v_result jsonb := '[]'::jsonb;
  v_single jsonb;
begin
  -- بلا حارس هنا عمداً (0117): الحراسة عند نقطتي الدخول فقط —
  -- import_students_bulk (مالك/عضو) وplatform_import_students_bulk
  -- (أدمن) — والدالة الأساسية بلا منحة تنفيذ لأي دور عميل إطلاقاً،
  -- فلا تُستدعى إلا من داخل دالّتين حارستين security definer.

  if p_rows is null or jsonb_typeof(p_rows) <> 'array' then
    raise exception 'invalid rows';
  end if;
  if jsonb_array_length(p_rows) > 100 then
    raise exception 'too_many_rows';
  end if;

  -- حد الطلاب الفعّال — مرآة حرفية لاستخراج enforce_student_limit ‏(0062).
  if public.is_teacher_owner(p_teacher_id)
     or public.is_platform_admin() then
    v_ent := public.effective_entitlements(p_teacher_id);
    if v_ent is not null then
      v_limit := case
        when (v_ent -> 'limits' -> 'max_students') is null then null
        when jsonb_typeof(v_ent -> 'limits' -> 'max_students') <> 'number' then null
        else floor(((v_ent -> 'limits' ->> 'max_students'))::numeric)::integer
      end;
    end if;
  else
    select case
      when (p.limits -> 'max_students') is null then null
      when jsonb_typeof(p.limits -> 'max_students') <> 'number' then null
      else floor(((p.limits ->> 'max_students'))::numeric)::integer
    end into v_limit
      from public.subscriptions s
      join public.plans p on p.slug = s.plan_slug
     where s.teacher_id = p_teacher_id;
  end if;

  select count(*) into v_running
    from public.students
   where teacher_id = p_teacher_id and paused = false;

  -- أكواد المدرس الحالية (خريطة وجود).
  select coalesce(jsonb_object_agg(s.public_code, 'true'::jsonb), '{}'::jsonb)
    into v_existing_codes
    from public.students s
   where s.teacher_id = p_teacher_id
     and s.public_code is not null;

  -- قفل صفوف المجموعات المستهدفة مرة واحدة (مرتبة — بلا ديدلوك)، ثم
  -- جلب حقائقها وعدّ تسجيلاتها الحالي في استعلام واحد.
  perform 1
    from public.groups g
   where g.teacher_id = p_teacher_id
     and g.id in (
       select distinct (e ->> 'group_id')::uuid
         from jsonb_array_elements(p_rows) r,
              jsonb_array_elements(
                case when jsonb_typeof(r -> 'enrollments') = 'array'
                     then r -> 'enrollments' else '[]'::jsonb end) e
        where (e ->> 'group_id') ~
              '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
     )
   order by g.id
   for update;

  select coalesce(jsonb_object_agg(x.gid, x.obj), '{}'::jsonb),
         coalesce(jsonb_object_agg(x.gid, to_jsonb(x.cnt)), '{}'::jsonb)
    into v_groups, v_group_counts
    from (
      select g.id::text as gid,
             jsonb_build_object(
               'name', g.name,
               'archived', g.archived_at is not null,
               'capacity', g.capacity) as obj,
             (select count(*) from public.enrollments e
                join public.students s on s.id = e.student_id
               where e.teacher_id = p_teacher_id
                 and e.group_id = g.id
                 and not s.paused)::int as cnt
        from public.groups g
       where g.teacher_id = p_teacher_id
         and g.id in (
           select distinct (e ->> 'group_id')::uuid
             from jsonb_array_elements(p_rows) r,
                  jsonb_array_elements(
                    case when jsonb_typeof(r -> 'enrollments') = 'array'
                         then r -> 'enrollments' else '[]'::jsonb end) e
            where (e ->> 'group_id') ~
                  '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
         )
    ) x;

  -- حلقة القرار: متغيرات فقط — لا عبارات SQL داخلها.
  for v_rec in
    select ord::int as idx, elem as row_j
      from jsonb_array_elements(p_rows) with ordinality as t(elem, ord)
     order by ord
  loop
    v_student := coalesce(v_rec.row_j -> 'student', '{}'::jsonb);
    v_enrollments := coalesce(v_rec.row_j -> 'enrollments', '[]'::jsonb);
    v_code := nullif(btrim(coalesce(v_rec.row_j ->> 'public_code', '')), '');
    v_err := null;
    v_paused := false;

    if v_student is null or jsonb_typeof(v_student) <> 'object' then
      v_err := 'invalid student';
    elsif v_enrollments is not null and jsonb_typeof(v_enrollments) <> 'array' then
      v_err := 'invalid enrollments';
    else
      v_name := btrim(coalesce(v_student ->> 'name', ''));
      if char_length(v_name) < 1 or char_length(v_name) > 200 then
        v_err := 'invalid name';
      end if;
      if v_err is null then
        v_phone := regexp_replace(coalesce(v_student ->> 'phone', ''), '[\s\-()]', '', 'g');
        if not public.import_bulk_phone_valid(v_phone) then
          v_err := 'invalid phone';
        end if;
      end if;
      if v_err is null then
        v_guardian_phone := regexp_replace(coalesce(v_student ->> 'guardian_phone', ''), '[\s\-()]', '', 'g');
        if not public.import_bulk_phone_valid(v_guardian_phone) then
          v_err := 'invalid guardian phone';
        end if;
      end if;
      if v_err is null then
        v_paused_raw := v_student ->> 'paused';
        if v_paused_raw is null then
          v_paused := false;
        elsif lower(btrim(v_paused_raw)) in ('true', 't', 'yes', 'y', 'on', '1') then
          v_paused := true;
        elsif lower(btrim(v_paused_raw)) in ('false', 'f', 'no', 'n', 'off', '0') then
          v_paused := false;
        else
          -- نفس رسالة خطأ إلقاء (text)::boolean في 0082 حرفياً.
          v_err := 'invalid input syntax for type boolean: "' || v_paused_raw || '"';
        end if;
      end if;
      if v_err is null and v_limit is not null and v_running >= v_limit then
        v_err := 'limit_reached:max_students';
      end if;
      if v_err is null and v_code is not null
         and (v_existing_codes ? v_code or v_admitted_codes ? v_code) then
        v_err := 'duplicate_code';
      end if;
      if v_err is null then
        v_provisional := '{}'::jsonb;
        for v_enr in select * from jsonb_array_elements(v_enrollments)
        loop
          if jsonb_typeof(v_enr) <> 'object' or v_enr ->> 'group_id' is null then
            v_err := 'invalid enrollment';
            exit;
          end if;
          v_gid_text := v_enr ->> 'group_id';
          if v_gid_text !~
             '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
            v_err := 'invalid enrollment';
            exit;
          end if;
          v_gid := v_gid_text::uuid;
          v_group := v_groups -> v_gid_text;
          -- مفاتيح الخريطة بصيغة uuid القياسية الصغيرة من Postgres.
          if v_group is null then
            v_group := v_groups -> (v_gid::text);
          end if;
          if v_group is null then
            v_err := 'invalid group';
            exit;
          end if;
          if (v_group ->> 'archived')::boolean then
            v_err := 'group_archived:' || (v_group ->> 'name');
            exit;
          end if;
          if v_group ->> 'capacity' is not null
             and ((v_group_counts ->> (v_gid::text))::int
                  + coalesce((v_provisional ->> (v_gid::text))::int, 0))
                 >= (v_group ->> 'capacity')::int then
            v_err := 'group_full:' || (v_group ->> 'capacity');
            exit;
          end if;
          if v_enr ->> 'price_override' is not null
             and (v_enr ->> 'price_override') !~ '^[0-9]+(\.[0-9]+)?$' then
            v_err := 'invalid price';
            exit;
          end if;
          if v_enr ->> 'prepaid_sessions' is not null
             and (v_enr ->> 'prepaid_sessions') !~ '^[0-9]+$' then
            v_err := 'invalid prepaid';
            exit;
          end if;
          v_provisional := jsonb_set(
            v_provisional, array[v_gid::text],
            to_jsonb(coalesce((v_provisional ->> (v_gid::text))::int, 0) + 1));
        end loop;
      end if;
    end if;

    if v_err is null then
      -- قبول: تستهلك المحاكاة (حد + سعات + كود) وتولّد المعرّف.
      if not v_paused then
        v_running := v_running + 1;
      end if;
      if v_code is not null then
        v_admitted_codes := jsonb_set(v_admitted_codes, array[v_code], 'true'::jsonb);
      end if;
      if jsonb_typeof(v_provisional) = 'object' and v_provisional <> '{}'::jsonb then
        -- الدمج بـ|| إلزامي: إعادة بناء الخريطة من مفاتيح v_provisional
        -- وحدها تمسح عدّ باقي المجموعات فيسقط فحص group_full عنها بصمت
        -- (عيب QA على #146) — المفاتيح المحدّثة تغلب والباقي يبقى.
        select v_group_counts || coalesce(jsonb_object_agg(k, to_jsonb(
                 coalesce((v_group_counts ->> k)::int, 0) + (value::text)::int)),
               '{}'::jsonb)
          into v_group_counts
          from jsonb_each_text(v_provisional) as p(k, value);
      end if;
      v_ids := jsonb_set(v_ids, array[v_rec.idx::text], to_jsonb(gen_random_uuid()::text));
    else
      v_errors := jsonb_set(v_errors, array[v_rec.idx::text], to_jsonb(v_err));
    end if;
  end loop;

  -- إدراج الطلاب المقبولين دفعة واحدة (صمّام أمان عند انتهاك فرادة).
  if v_ids <> '{}'::jsonb then
    begin
      insert into public.students (
        teacher_id, id, public_code, name, grade, school, phone,
        guardian_name, guardian_phone, level_note, paused
      )
      select p_teacher_id,
             (v_ids ->> s.idx::text)::uuid,
             s.code,
             s.name,
             nullif(btrim(coalesce(s.student_j ->> 'grade', '')), ''),
             nullif(btrim(coalesce(s.student_j ->> 'school', '')), ''),
             nullif(s.phone, ''),
             nullif(btrim(coalesce(s.student_j ->> 'guardian_name', '')), ''),
             nullif(s.guardian_phone, ''),
             nullif(btrim(coalesce(s.student_j ->> 'level_note', '')), ''),
             s.paused
        from (
          select ord::int as idx,
                 coalesce(elem -> 'student', '{}'::jsonb) as student_j,
                 nullif(btrim(coalesce(elem ->> 'public_code', '')), '') as code,
                 btrim(coalesce(coalesce(elem -> 'student', '{}'::jsonb) ->> 'name', '')) as name,
                 regexp_replace(coalesce(coalesce(elem -> 'student', '{}'::jsonb) ->> 'phone', ''), '[\s\-()]', '', 'g') as phone,
                 regexp_replace(coalesce(coalesce(elem -> 'student', '{}'::jsonb) ->> 'guardian_phone', ''), '[\s\-()]', '', 'g') as guardian_phone,
                 case
                   when coalesce(elem -> 'student', '{}'::jsonb) ->> 'paused' is null then false
                   when lower(btrim(coalesce(elem -> 'student', '{}'::jsonb) ->> 'paused')) in ('true', 't', 'yes', 'y', 'on', '1') then true
                   else false
                 end as paused
            from jsonb_array_elements(p_rows) with ordinality as t(elem, ord)
        ) s
       where v_ids ? s.idx::text;
    exception
      when unique_violation then
        v_fallback := true;
    end;
  end if;

  if v_fallback then
    -- مسار 0082 حرفياً للصفوف المقبولة فقط (حالة شاذة: تصادم كود).
    for v_rec in
      select ord::int as idx, elem as row_j
        from jsonb_array_elements(p_rows) with ordinality as t(elem, ord)
       where v_ids ? ord::text
       order by ord
    loop
      begin
        v_single := public.create_student_with_enrollments(
          p_teacher_id,
          coalesce(v_rec.row_j -> 'student', '{}'::jsonb),
          coalesce(v_rec.row_j -> 'enrollments', '[]'::jsonb),
          nullif(btrim(coalesce(v_rec.row_j ->> 'public_code', '')), ''));
        v_students := jsonb_set(v_students, array[v_rec.idx::text],
          jsonb_build_object('id', v_single ->> 'id',
                             'public_code', v_single ->> 'public_code'));
      exception
        when unique_violation then
          v_errors := jsonb_set(v_errors, array[v_rec.idx::text], to_jsonb('duplicate_code'));
        when others then
          v_errors := jsonb_set(v_errors, array[v_rec.idx::text], to_jsonb(SQLERRM));
      end;
    end loop;
  elsif v_ids <> '{}'::jsonb then
    -- تسجيلات المقبولين دفعة واحدة (تكرار المجموعة داخل الصف: الأخير).
    insert into public.enrollments (
      teacher_id, student_id, group_id, price_override, prepaid_sessions
    )
    select p_teacher_id,
           (v_ids ->> d.idx::text)::uuid,
           d.gid,
           d.price,
           d.prepaid
      from (
        select distinct on (s.idx, g.gid)
               s.idx, g.gid, g.price, g.prepaid
          from (
            select ord::int as idx,
                   coalesce(elem -> 'enrollments', '[]'::jsonb) as enr_j
              from jsonb_array_elements(p_rows) with ordinality as t(elem, ord)
             where v_ids ? ord::text
          ) s,
          lateral (
            select (e.elem ->> 'group_id')::uuid as gid,
                   case when e.elem ->> 'price_override' is null then null
                        else (e.elem ->> 'price_override')::numeric end as price,
                   case when e.elem ->> 'prepaid_sessions' is null then null
                        else (e.elem ->> 'prepaid_sessions')::int end as prepaid,
                   e.ord as eord
              from jsonb_array_elements(s.enr_j) with ordinality as e(elem, ord)
          ) g
         order by s.idx, g.gid, g.eord desc
      ) d
    on conflict (student_id, group_id) do update set
      price_override = excluded.price_override,
      prepaid_sessions = excluded.prepaid_sessions;

    -- الأكواد النهائية (المصرّح بها أو المولّدة من التريجر).
    select coalesce(jsonb_object_agg(x.idx, x.obj), '{}'::jsonb)
      into v_students
      from (
        select s.idx,
               jsonb_build_object('id', st.id::text, 'public_code', st.public_code) as obj
          from (select key::int as idx
                  from jsonb_each_text(v_ids)) s
          join public.students st on st.id = (v_ids ->> s.idx::text)::uuid
      ) x;
  end if;

  -- تجميع النتائج بنفس ترتيب الإدخال وشكل 0088 حرفياً.
  for v_rec in
    select ord::int as idx, elem as row_j
      from jsonb_array_elements(p_rows) with ordinality as t(elem, ord)
     order by ord
  loop
    if v_errors ? v_rec.idx::text then
      v_item := jsonb_build_object(
        'row_number', coalesce((v_rec.row_j ->> 'row_number')::int, 0),
        'ok', false,
        'student_id', null,
        'public_code', null,
        'error', v_errors ->> v_rec.idx::text);
    else
      v_item := jsonb_build_object(
        'row_number', coalesce((v_rec.row_j ->> 'row_number')::int, 0),
        'ok', true,
        'student_id', (v_students -> v_rec.idx::text) ->> 'id',
        'public_code', (v_students -> v_rec.idx::text) ->> 'public_code',
        'error', null);
    end if;
    v_result := v_result || v_item;
  end loop;

  return jsonb_build_object('results', v_result);
end $$;
