-- ===========================================================================
-- 0104 — «معرّف حسابي» هو اسم المستخدم نفسه (بند مالك 2026-12-01)
--
-- قرار المالك: المعرّف الذي يشاركه المدرّس عشان مدرّس تاني يضيفه كمساعد
-- في فريقه ما يبقاش كوداً عشوائي الشكل (A8CF-C920-DD1D) — يبقى اسم
-- المستخدم (@handle — 0085) نفسه هو المعرّف المعروض والقابل للنسخ
-- والمشاركة، وآلية الإضافة في صفحة الفريق تعتمد اسم المستخدم.
--
-- الدالة دي هي حلّالة الاسم: اسم مستخدم (بـ@ أو من غيرها، بأي حالة
-- أحرف) ← حساب صاحبه (owner_user_id) واسمه المعروض والاسم نفسه.
-- SECURITY DEFINER لأن صفوف teachers محمية بـRLS (المدرّس لا يقرأ
-- صفوف غيره) — والدالة ترجع أقل قدر لازم للإضافة المقصودة: معرّف
-- الحساب + الاسم المعروض + الاسم نفسه. الاسم معرّف عام بالتصميم
-- (نفسه رابط الصفحة الشخصية /t/<handle>) فلا تسريب هنا: دي هي
-- المشاركة المقصودة نفسها.
--
-- المنح: authenticated بس (الإضافة فعل مدرّس مسجّل) — anon مسحوب
-- صراحةً + المنح الافتراضي من PUBLIC مسحوب. بلا تغيير في أي جدول
-- أو سياسة: الإدراج في teacher_members يفضل كما هو عبر المسار
-- القائم (inviteAssistant + فحص teacher_account_exists في 0084).
-- ===========================================================================

create or replace function public.find_account_by_handle(p_handle text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public', 'extensions'
as $$
declare
  v_handle text := lower(btrim(coalesce(p_handle, '')));
  v_row record;
begin
  -- الشكل المعروض «@handle»: شيل @ واحدة من الأول لو موجودة
  if left(v_handle, 1) = '@' then
    v_handle := substr(v_handle, 2);
  end if;

  if v_handle = '' then
    return jsonb_build_object('found', false);
  end if;

  select t.owner_user_id as account_id, t.display_name, t.handle
    into v_row
    from public.teachers t
   where t.handle is not null
     and lower(t.handle) = v_handle
     and t.deleted_at is null
   limit 1;

  if not found then
    return jsonb_build_object('found', false);
  end if;

  return jsonb_build_object(
    'found', true,
    'account_id', v_row.account_id,
    'display_name', v_row.display_name,
    'handle', v_row.handle);
end $$;

revoke all on function public.find_account_by_handle(text) from public;
revoke execute on function public.find_account_by_handle(text) from anon;
grant execute on function public.find_account_by_handle(text) to authenticated;
