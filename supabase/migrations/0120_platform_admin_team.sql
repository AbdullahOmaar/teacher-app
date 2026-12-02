-- ============================================================================
-- 0120 — فريق أدمن المنصة: منح/سحب صفة الأدمن من اللوحة عبر RPCs موثّقة
--        (فجوة الجرد ❌ #6 — 2026-12-02)
-- ----------------------------------------------------------------------------
-- حتى هذه المهاجرة كان جدول `platform_admins` (0055) يُدار يدوياً فقط:
-- إدراج/حذف بـ service role / SQL بلا جلسة عميل وبلا RPC وبلا واجهة —
-- والأدمن الأول زُرع بـ SQL يدوي (إجراء البذرة في
-- docs/PLATFORM-ADMIN-FOUNDATION.md)، والثاني كذلك. هذه المهاجرة تجعل
-- إدارة الفريق فعل لوحة موثّقاً كبقية أفعال الأدمن:
--
-- • `platform_admin_team()`: قائمة الأدمن الحاليين — user_id وبريد
--   الحساب وبريد المانح وملاحظة المنح وتاريخه وعلم «هذا أنا». البريد
--   يُحلّ داخل الدالة (join على auth.users) لأن العميل لا يقرأ
--   auth.users ولا الجدول نفسه (0055: صفر سياسات عميل — تبقى كما هي؛
--   لا سياسة ولا منحة جدول جديدة هنا إطلاقاً، والوصول عبر هذه الدوال
--   الـ definer وحدها).
-- • `platform_admin_grant(p_email_or_user_id, p_note)`: منح الصفة
--   لحساب مصادقة قائم — المدخل بريد (يُطبَّع: قصّ + حروف صغيرة) أو
--   UUID نصي يُحلّ بالمعرّف. يرفض: حساب غير موجود ('user not found')،
--   وحساب أدمن أصلاً ('already a platform admin'). المانح هو
--   auth.uid() قسراً، وسطر التدقيق `admin_granted` في نفس المعاملة.
-- • `platform_admin_revoke(p_user_id)`: سحب الصفة — يرفض حساباً ليس
--   أدمن ('not a platform admin'). **حارس الأخير (نصّاً): إذا كان عدد
--   صفوف platform_admins ≤ 1 يُرفض السحب دائماً بـ 'cannot revoke the
--   last platform admin' — أياً كان الهدف والفاعل.** هذا الحارس الواحد
--   يغطي الحالتين: سحب آخر أدمن باقٍ مستحيل من أي جلسة، وسحب الأدمن
--   الأخير لنفسه هو نفس الحالة (لا أدمن آخر ينفّذه ولا غير الأدمن
--   يصل للدالة أصلاً). سحب النفس مسموح فقط ما دام باقي أدمن آخر على
--   الأقل. وسطر التدقيق `admin_revoked` في نفس المعاملة.
-- • التدقيق عبر `log_platform_audit()` (0066) — المسار القانوني
--   الوحيد: الفاعل يُختم باسم الجلسة قسراً، والهدف في details
--   (target_user_id + البريد) لأن target_teacher_id محجوز لحسابات
--   المدرسين لا لحسابات المنصة. وبذلك يخرج منح/سحب الأدمن من قائمة
--   «بلا تدقيق بالتصميم» في docs/PLATFORM-ADMIN-AUDIT.md.
-- • بذرة الأدمن الأول تبقى SQL/service role كما هي (لا أدمن قبل
--   الأول أصلاً — مشكلة بيضة ودجاجة لا تحلّها دالة بحارس أدمن)،
--   وهذه الدوال لإدارة الفريق بعد وجود أول أدمن.
--
-- ⛔ قاعدة تجميد الفيز (أمر مالك 2026-11-25): مهاجرة كود فقط — لا
-- تُطبَّق على قاعدة الإنتاج إلا عند تجميد فيز 2 + بوابة QA. العميل
-- يتحمّل غياب دوالها (صفحة الفريق تعرض «قريباً») حتى البوابة. قسم
-- authz الحي الخاص بها في scripts/authz_tests.py يتخطى نفسه بتوثيق
-- صريح ما دامت دوالها غائبة.
-- ترتيب التطبيق بعد 0066 (تعتمد is_platform_admin() من 0055
-- وlog_platform_audit() من 0066 وجدول platform_admins من 0055).
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) قائمة فريق الأدمن — قراءة تجميعية بحارس أدمن صريح
-- ---------------------------------------------------------------------------
create or replace function public.platform_admin_team()
returns jsonb
language plpgsql
stable
security definer
set search_path = public, extensions
as $$
begin
  -- الحارس يعمل أيضاً عند غياب الجلسة: is_platform_admin() ترجع
  -- false بلا auth.uid() فيُرفض الزائر والمدرس على السواء.
  if not public.is_platform_admin() then
    raise exception 'not authorized';
  end if;

  return coalesce((
    select jsonb_agg(row order by row.created_at asc)
      from (
        select
          pa.user_id,
          u.email,
          pa.granted_by,
          gu.email as granted_by_email,
          pa.note,
          pa.created_at,
          (pa.user_id = auth.uid()) as is_self
        from public.platform_admins pa
        join auth.users u on u.id = pa.user_id
        left join auth.users gu on gu.id = pa.granted_by
      ) row
  ), '[]'::jsonb);
end $$;

revoke execute on function public.platform_admin_team() from public, anon;
grant execute on function public.platform_admin_team() to authenticated;

-- ---------------------------------------------------------------------------
-- 2) منح صفة أدمن منصة — حلّ الحساب بالبريد أو المعرّف + سطر تدقيق
-- ---------------------------------------------------------------------------
create or replace function public.platform_admin_grant(
  p_email_or_user_id text,
  p_note text default null
)
returns uuid
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_input text := btrim(coalesce(p_email_or_user_id, ''));
  v_uid uuid;
  v_email text;
begin
  if not public.is_platform_admin() then
    raise exception 'not authorized';
  end if;

  if v_input = '' then
    raise exception 'user not found';
  end if;

  -- المدخل إما UUID نصي (يُحلّ بالمعرّف) أو بريد (يُطبَّع كما في
  -- بوابة 0057: قصّ وحروف صغيرة) — لا مسار ثالث ولا بحث تقريبي.
  if v_input ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
    select id, email into v_uid, v_email
      from auth.users
     where id = v_input::uuid;
  else
    select id, email into v_uid, v_email
      from auth.users
     where lower(email) = lower(v_input);
  end if;

  if v_uid is null then
    raise exception 'user not found';
  end if;

  if exists (select 1 from public.platform_admins where user_id = v_uid) then
    raise exception 'already a platform admin';
  end if;

  insert into public.platform_admins (user_id, granted_by, note)
  values (v_uid, auth.uid(),
          nullif(btrim(coalesce(p_note, '')), ''));

  -- الأثر في سجل تدقيق المنصة — في نفس المعاملة، عبر المسار القانوني.
  perform public.log_platform_audit(
    'admin_granted', null,
    jsonb_build_object('target_user_id', v_uid,
                       'email', v_email,
                       'note', nullif(btrim(coalesce(p_note, '')), '')));

  return v_uid;
end $$;

revoke execute on function public.platform_admin_grant(text, text) from public, anon;
grant execute on function public.platform_admin_grant(text, text) to authenticated;

-- ---------------------------------------------------------------------------
-- 3) سحب صفة أدمن منصة — حارس الأدمن الأخير + سطر تدقيق
-- ---------------------------------------------------------------------------
create or replace function public.platform_admin_revoke(
  p_user_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_email text;
  v_count int;
begin
  if not public.is_platform_admin() then
    raise exception 'not authorized';
  end if;

  select u.email into v_email
    from public.platform_admins pa
    join auth.users u on u.id = pa.user_id
   where pa.user_id = p_user_id;

  if not found then
    raise exception 'not a platform admin';
  end if;

  -- حارس الأخير: منصة بلا أي أدمن تُقفل على الجميع (البوابة ترفض
  -- الكل والاسترداد الوحيد SQL يدوي) — فالسحب الذي يصفّر العدد
  -- مرفوض دائماً، ومنه سحب الأدمن الأخير لنفسه ضمناً.
  select count(*) into v_count from public.platform_admins;
  if v_count <= 1 then
    raise exception 'cannot revoke the last platform admin';
  end if;

  delete from public.platform_admins where user_id = p_user_id;

  -- الأثر في سجل تدقيق المنصة — في نفس المعاملة، عبر المسار القانوني.
  perform public.log_platform_audit(
    'admin_revoked', null,
    jsonb_build_object('target_user_id', p_user_id,
                       'email', v_email));

  return p_user_id;
end $$;

revoke execute on function public.platform_admin_revoke(uuid) from public, anon;
grant execute on function public.platform_admin_revoke(uuid) to authenticated;

commit;

-- ============================================================================
-- نهاية 0120 — بلا جداول جديدة وبلا أي سياسة/منحة جدول (صفر سياسات
-- 0055 على platform_admins كما هو) | دوال: platform_admin_team /
-- platform_admin_grant / platform_admin_revoke. ترتيب التطبيق بعد 0066.
-- ⚠️ غير مطبّقة على الإنتاج — التطبيق عند تجميد فيز 2 + بوابة QA فقط.
-- ⚠️ حارس الأخير: count ≤ 1 ⇒ رفض دائم — يشمل سحب الأخير لنفسه.
-- ============================================================================
