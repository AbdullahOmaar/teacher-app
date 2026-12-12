-- ===========================================================================
-- 0150 — إقفال إنشاء حساب برقم فقط على مستوى القاعدة (طلب المالك 2026-12-12 06:00)
--
-- الخلفية: تاب «رقم الهاتف» في شاشة التسجيل كان بيسمح بإنشاء حساب كامل
-- برقم مصري فقط، عبر بريد داخلي مشتق `<أرقام E.164>@phone.mister.app`
-- يُمرَّر لـ `auth.signUp` (src/lib/phone.ts + signUpWithPhonePassword).
-- المطلوب: **التسجيل بإيميل حصراً** (والإيميل فيه رقم اختياري)، مع بقاء
-- **الدخول بالرقم** شغّالاً للحسابات القائمة.
--
-- إخفاء التاب في الواجهة ليس حماية: أي عميل يقدر ينادي auth.signUp بنفس
-- البريد المشتق. فالحارس هنا في القاعدة: أي INSERT على auth.users ببريد
-- ينتهي بـ @phone.mister.app يُرفض قبل إنشائه.
--
-- لا يمسّ الحسابات القائمة: القيد على INSERT فقط، والدخول (SELECT/تحديث
-- كلمة المرور) لا يمرّ من هذا الـtrigger. من سجّل بالرقم قبل 2026-12-12
-- يظل يدخل برقمه وكلمة مروره كما هو.
-- ===========================================================================

create or replace function public.block_phone_only_signup()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.email is not null and lower(new.email) like '%@phone.mister.app' then
    raise exception 'phone_only_signup_disabled' using errcode = 'P0001';
  end if;
  return new;
end $$;

revoke execute on function public.block_phone_only_signup() from public, anon, authenticated;

drop trigger if exists block_phone_only_signup on auth.users;

create trigger block_phone_only_signup
  before insert on auth.users
  for each row
  execute function public.block_phone_only_signup();

comment on function public.block_phone_only_signup() is
  '2026-12-12: يمنع إنشاء حساب جديد ببريد مشتق من رقم (تسجيل برقم فقط). الدخول بالرقم للحسابات القائمة غير متأثر.';
