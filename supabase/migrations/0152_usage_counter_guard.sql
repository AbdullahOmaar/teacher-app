-- 0152: لا يكتب usage_counter_refresh عدّاداً لمدرّس غير موجود.
--
-- المشكلة: حذف حساب مدرّس (حذف مستخدم auth مع cascade على teachers
-- ثم teacher_members) كان يفشل بخطأ
--   23503 usage_counters_teacher_id_fkey
-- لأن ترجر usage_counter_trg على teacher_members ينادي
-- usage_counter_refresh(teacher_id, key) بعد ما صف المدرّس اختفى،
-- فالمعادلة كانت بتحاول insert في usage_counters لمدرّس مش موجود.
--
-- الإصلاح: بوابة واحدة في أول الدالة. مفيش أي تغيير في منطق العدّادات.

create or replace function public.usage_counter_refresh(p_teacher_id uuid, p_key text)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_period date := date_trunc('month', now())::date;
  v_value bigint;
begin
  if not exists (select 1 from public.teachers where id = p_teacher_id) then
    return;
  end if;

  v_value := case p_key
    when 'students_active' then (select count(*) from public.students where teacher_id = p_teacher_id and paused = false)
    when 'team_members' then (select count(*) from public.teacher_members where teacher_id = p_teacher_id)
    when 'storage_bytes' then (select coalesce(sum((metadata ->> 'size')::bigint), 0) from storage.objects where bucket_id = 'payment-proofs' and name like p_teacher_id::text || '/%')
    when 'ai_messages_month' then (select count(*) from public.assistant_runs where teacher_id = p_teacher_id and created_at >= v_period)
    else null end;
  if v_value is null then return; end if;
  insert into public.usage_counters (teacher_id, period_month, counter_key, value)
  values (p_teacher_id, v_period, p_key, v_value)
  on conflict (teacher_id, period_month, counter_key) do update set value = excluded.value, updated_at = now();
end $$;
