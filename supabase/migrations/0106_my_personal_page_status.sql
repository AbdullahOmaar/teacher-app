-- ===========================================================================
-- 0106 — حالة الصفحة الشخصية لصاحبها (إصلاح MR-D71)
--
-- العيب: صفحة إدارة الصفحة الشخصية كانت بتعرض الرابط العام جاهزًا
-- وبتقدّم المحرّر كاملًا لأي مدرّس — حتى غير المستحق للصفحة أصلًا
-- (الاستحقاق: باقة pro/pilot أو تجاوز ‏personal_page — ‏0074) —
-- فالمدرّس بيشارك رابطًا بيفتح للزائر «الصفحة غير متاحة» وهو فاكر
-- إن صفحته شغالة. العميل ما يقدرش يعرف الاستحقاق لأن
-- ‏teacher_has_personal_page مش قابلة لنداء العميل بالتصميم.
--
-- الدالة دي هي نافذة المالك على حالته هو بس: مصادق فقط، وبتحسب
-- كل حاجة خادميًا (الاستحقاق بنفس دالة 0074 + وجود الصف + الظهور +
-- السلاج). غير المالك (معرّف مدرّس تاني) بياخد أصفارًا — لا تسريب
-- لحالة أي مدرّس آخر. الزائر/anon ممنوع تمامًا (الصفحة العامة ليها
-- ‏public_teacher_profile القائمة وحدها).
-- ===========================================================================

create or replace function public.my_personal_page_status(p_teacher_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public', 'extensions'
as $$
declare
  v_profile public.teacher_profiles;
begin
  if not public.is_teacher_owner(p_teacher_id) then
    return jsonb_build_object(
      'entitled', false,
      'has_profile', false,
      'is_public', false,
      'slug', null
    );
  end if;

  select * into v_profile
    from public.teacher_profiles
   where teacher_id = p_teacher_id;

  return jsonb_build_object(
    'entitled', public.teacher_has_personal_page(p_teacher_id),
    'has_profile', found,
    'is_public', coalesce(v_profile.is_public, false),
    'slug', v_profile.slug
  );
end;
$$;

revoke all on function public.my_personal_page_status(uuid) from public;
revoke execute on function public.my_personal_page_status(uuid) from anon;
grant execute on function public.my_personal_page_status(uuid) to authenticated;
