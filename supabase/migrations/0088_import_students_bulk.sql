-- ============================================================================
-- 0088 — استيراد جماعي للطلاب (عيب أداء High — MR-D38 / 3A-948، مراجعة
-- سند الشاملة 2026-11-28):
-- استيراد 200 طالب كان يضرب ≈1800 طلب على السيرفر (9–10 للطالب الواحد:
-- فحص حد الطلاب + محاولة RPC ‏0082 + — عند غيابها على الديمو — مسار
-- الرجوع: إدراج طالب + حارسا أرشفة/سعة بـ 5 قراءات + upsert التسجيل).
-- هذه الدالة تأخذ الدفعة كلها في نداء واحد (العميل يقطّعها 50 صفاً
-- للنداء): كل صف في معاملة فرعية (BEGIN/EXCEPTION — ‏SAVEPOINT ضمني)
-- فينشئ الطالب وتسجيلاته أو يفشل وحده برسالة مميزة، بلا توقف لبقية
-- الدفعة وبلا تراجع عن الناجح — نفس دلالات الاستيراد اليوم (MR-D16).
--
-- لا منطق حراسة مكرر هنا عمداً: كل صف يعيد استخدام
-- ‏create_student_with_enrollments ‏(0082) حرفياً — نفس الحراس (المالك
-- أو عضو can_manage_students؛ الاسم 1..200؛ الموبايلان بنفس قاعدة
-- العميل؛ المجموعة موجودة لنفس المدرس غير مؤرشفة وبها مكان بقفل صف
-- FOR UPDATE؛ السعر/الحصص المسبقة؛ حد الطلاب عبر تريجر 0062) — حتى
-- لا يتباعد أي حارس عن نظيره مع الوقت. ما تضيفه هذه الدالة هو العزل
-- بين الصفوف فقط + سقف 100 صف للنداء الواحد (دفاعاً عن معاملة طويلة؛
-- العميل يقطّع عند 50).
--
-- الضمانات داخل الدالة (معاملة واحدة للدفعة، ومعاملة فرعية لكل صف):
-- • التفويض: المالك أو عضو بـ can_manage_students — بلا جلسة يُرفض الكل.
-- • صف فاشل (سعة/أرشفة/حد/هاتف/كود مكرر/مدخلات باطلة) يُسجَّل
--   ‏{ok:false, error:<marker>} ويكمل الباقي؛ الكود المكرر يُميَّز
--   ‏'duplicate_code' صراحة (انتهاك فرادة 23505) بدل نص قيد خام.
-- • الناتج: ‏{results: [{row_number, ok, student_id, public_code,
--   error}]} بنفس ترتيب الصفوف المدخلة — العميل يحوّل العلامات لرسائل
--   عربية بنفس مترجم 0082 (mapCreateStudentWithEnrollmentsError).
--
-- التطبيق عند بوابة تجميد فيز 2 + QA (قاعدة 2026-11-25)؛ قسم authz
-- ‏0088 يتخطى نفسه حتى التطبيق.
-- ============================================================================

create or replace function public.import_students_bulk(
  p_teacher_id uuid,
  p_rows jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_row jsonb;
  v_result jsonb := '[]'::jsonb;
  v_item jsonb;
  v_student jsonb;
  v_row_number int;
  v_code text;
begin
  -- الحارس يعمل أيضاً عند غياب الجلسة: بلا auth.uid() يرفض الكل.
  if not (public.is_teacher_owner(p_teacher_id)
          or public.member_has_permission(p_teacher_id, 'can_manage_students')) then
    raise exception 'forbidden';
  end if;

  if p_rows is null or jsonb_typeof(p_rows) <> 'array' then
    raise exception 'invalid rows';
  end if;
  if jsonb_array_length(p_rows) > 100 then
    raise exception 'too_many_rows';
  end if;

  for v_row in select * from jsonb_array_elements(p_rows)
  loop
    v_row_number := coalesce((v_row ->> 'row_number')::int, 0);
    v_code := nullif(btrim(coalesce(v_row ->> 'public_code', '')), '');
    begin
      -- نفس مسار الصف الواحد (0082) حرفياً — بلا منطق حراسة مكرر.
      v_student := public.create_student_with_enrollments(
        p_teacher_id,
        coalesce(v_row -> 'student', '{}'::jsonb),
        coalesce(v_row -> 'enrollments', '[]'::jsonb),
        v_code);
      v_item := jsonb_build_object(
        'row_number', v_row_number,
        'ok', true,
        'student_id', v_student ->> 'id',
        'public_code', v_student ->> 'public_code',
        'error', null);
    exception
      when unique_violation then
        v_item := jsonb_build_object(
          'row_number', v_row_number, 'ok', false,
          'student_id', null, 'public_code', null,
          'error', 'duplicate_code');
      when others then
        v_item := jsonb_build_object(
          'row_number', v_row_number, 'ok', false,
          'student_id', null, 'public_code', null,
          'error', SQLERRM);
    end;
    v_result := v_result || v_item;
  end loop;

  return jsonb_build_object('results', v_result);
end $$;

revoke execute on function public.import_students_bulk(uuid, jsonb)
  from public, anon;
grant execute on function public.import_students_bulk(uuid, jsonb)
  to authenticated;
