-- ===========================================================================
-- 0141 — الادعاء لا يعيد ضبط كلمة سر حساب شغّال (ثغرة أمنية)
--
-- المشكلة: portal_account_claim_student / portal_account_claim_guardian
-- (0041 ← 0044 ← 0056) بتقبل أي رابط حي، وبتنادي
-- portal_account_apply_password اللي بيعمل «إنشاء أو إعادة ضبط» — فهو
-- بيكتب password_hash جديد فوق الحساب القائم، ويفكّ القفل (failed_attempts=0،
-- locked_until=null) ويرجّع is_active=true. النتيجة: أي حد معاه رابط بوابة
-- حي (رابط قديم متشارك على واتساب، لقطة شاشة، جهاز مشترك) يقدر يعيّن
-- كلمة سر جديدة لحساب شغّال من غير ما يعرف القديمة — استيلاء على الحساب.
--
-- التصميم المقصود (0044): الادعاء امتياز الوصول بالرابط، وتغيير كلمة السر
-- بعد الادعاء له طريقه المحروس بالقديمة (portal_account_change_password).
-- الناقص كان: الادعاء نفسه لازم يكون للتعيين **الأول** فقط.
--
-- الإصلاح: قبل أي كتابة، لو فيه حساب قائم على (teacher_id, username) أو
-- هوية موحّدة مربوطة بالطالب/ولي الأمر (0122) → رفض صريح بخطأ ثابت
-- 'account_already_claimed'. إعادة التعيين تبقى من صفحة المدرس
-- (/portal-links) أو بكلمة السر القديمة من داخل البوابة.
--
-- الرابط في حالة الرفض يفضل حي (مايتلغيش) — عشان صاحبه يقدر يستخدمه
-- للتصفح، ولأن إلغاؤه بلا تعيين كلمة سر مش فايدة.
-- ===========================================================================

create or replace function public.portal_account_claim_guardian(
  p_token text,
  p_student_id uuid,
  p_password text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  tok public.guardian_access_tokens;
  v_username text;
  v_id uuid;
begin
  -- رابط حي فقط — جلسة حساب لا تكفي للـ claim (0044)
  if not exists (
    select 1 from public.guardian_access_tokens
    where token_hash = encode(digest(p_token, 'sha256'), 'hex')
      and revoked_at is null
      and expires_at > now()
  ) then
    raise exception 'invalid or expired token';
  end if;

  tok := public.portal_validate_token(p_token, p_student_id);

  select public.portal_norm_phone(g.phone) into v_username
  from public.guardians g
  where g.id = tok.guardian_id;
  if v_username is null or v_username = '' then
    raise exception 'guardian has no phone';
  end if;

  -- 0141: التعيين الأول فقط — ممنوع إعادة ضبط كلمة سر قائمة بالرابط
  if exists (
    select 1 from public.portal_accounts a
    where a.teacher_id = tok.teacher_id and a.username = v_username
  ) or exists (
    select 1 from public.portal_identity_links l
    where l.guardian_id = tok.guardian_id
  ) then
    raise exception 'account_already_claimed' using errcode = 'P0001';
  end if;

  v_id := public.portal_account_apply_password(
    tok.teacher_id, 'guardian', null, tok.guardian_id, v_username, p_password
  );

  -- الرابط أدى دوره (أول دخول): يُبطَل، والتصفح يكمل بجلسة الحساب
  update public.guardian_access_tokens
  set revoked_at = now()
  where id = tok.id and revoked_at is null;

  return public.portal_issue_session(v_id)
    || jsonb_build_object('account_id', v_id);
end $$;

create or replace function public.portal_account_claim_student(
  p_token text,
  p_password text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  r record;
  v_username text;
  v_id uuid;
begin
  -- رابط حي فقط — جلسة حساب لا تكفي للـ claim (0044)
  if not exists (
    select 1 from public.student_access_tokens
    where token_hash = encode(digest(p_token, 'sha256'), 'hex')
      and revoked_at is null
      and expires_at > now()
  ) then
    raise exception 'invalid or expired token';
  end if;

  select * into r from public.student_portal_resolve_token(p_token);

  select upper(s.public_code) into v_username
  from public.students s
  where s.id = r.student_id;
  if v_username is null or v_username = '' then
    raise exception 'student not found';
  end if;

  -- 0141: التعيين الأول فقط — ممنوع إعادة ضبط كلمة سر قائمة بالرابط
  if exists (
    select 1 from public.portal_accounts a
    where a.teacher_id = r.teacher_id and a.username = v_username
  ) or exists (
    select 1 from public.portal_identity_links l
    where l.student_id = r.student_id
  ) then
    raise exception 'account_already_claimed' using errcode = 'P0001';
  end if;

  v_id := public.portal_account_apply_password(
    r.teacher_id, 'student', r.student_id, null, v_username, p_password
  );

  -- الرابط أدى دوره (أول دخول): يُبطَل، والتصفح يكمل بجلسة الحساب
  update public.student_access_tokens
  set revoked_at = now()
  where id = r.token_id and revoked_at is null;

  return public.portal_issue_session(v_id)
    || jsonb_build_object('account_id', v_id);
end $$;

grant execute on function public.portal_account_claim_guardian(text, uuid, text) to anon, authenticated;
grant execute on function public.portal_account_claim_student(text, text) to anon, authenticated;
