-- ===========================================================================
-- 0108 — دليل الفريق لصاحبه: الاسم الحقيقي + اليوزرنيم لكل عضو
-- (بند مالك 2026-12-01 رقم 23)
--
-- المشكلة: صفوف ‏teacher_members ما فيهاش غير ‏user_id وبريد الدعوة —
-- والواجهة كانت بتعرض للعضو اللي من غير بريد ‏shortId خام مقصوص من
-- معرّفه («مساعد — 53b4911a...612a») فاسم المساعد مش باين ومعرّف
-- داخلي ظاهر في التطبيق. قرار المالك: الأعضاء — وكل سطح — يظهروا
-- بالاسم الحقيقي + اليوزرنيم (@handle) بس، والـID مكانه الوحيد
-- أدمن المنصة.
--
-- الدالة دي هي نافذة صاحب الفريق على فريقه هو بس (نفس نمط 0106):
-- مصادق فقط، وبوّابة ‏is_teacher_owner — معرّف مدرّس أجنبي بيرجع
-- قائمة فاضية (لا تسريب لأسماء/هاندلات أي فريق آخر). بترجع لكل عضو
-- مرتبط بحساب: معرّف العضوية + ‏display_name + ‏handle من ‏teachers.
-- ===========================================================================

create or replace function public.my_team_directory(p_teacher_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public', 'extensions'
as $$
begin
  if not public.is_teacher_owner(p_teacher_id) then
    return '[]'::jsonb;
  end if;

  return coalesce((
    select jsonb_agg(
             jsonb_build_object(
               'member_id', tm.id,
               'display_name', t.display_name,
               'handle', t.handle
             )
             order by tm.created_at
           )
      from public.teacher_members tm
      join public.teachers t
        on t.id = tm.user_id
       and t.deleted_at is null
     where tm.teacher_id = p_teacher_id
       and tm.user_id is not null
  ), '[]'::jsonb);
end;
$$;

revoke all on function public.my_team_directory(uuid) from public;
revoke execute on function public.my_team_directory(uuid) from anon;
grant execute on function public.my_team_directory(uuid) to authenticated;
