-- ============================================================================
-- 0163 — تعيين كلمة سر للبوابة يلغي كل روابط الوصول الحية (QA جولة ٣)
-- ----------------------------------------------------------------------------
-- العيب: portal_account_apply_password (تعيين/إعادة ضبط من شاشة المدرس)
-- وportal_account_change_password (تغيير ذاتي من البوابة) كانوا بيغيّروا
-- password_hash بس. روابط guardian_access_tokens / student_access_tokens
-- فضلت شغالة بعد التعيين — البوابة بتتقفل بكلمة السر وتفضل مفتوحة بالرابط
-- القديم، ومعاها إجراءات مالية (رفع إثبات دفع).
-- الإصلاح هنا: أي تعيين/تغيير لكلمة السر يلغي كل الروابط الحية لنفس الهدف.
-- الفحص الخادمي موجود أصلاً (portal_validate_token بيرفض revoked_at)، فإلغاء
-- الرابط كافٍ لرفض أي إجراء منه على السيرفر — الواجهة بتقرأ الحالة الحقيقية.
-- ============================================================================
begin;

create or replace function public.portal_account_apply_password(
  p_teacher_id uuid,
  p_role text,
  p_student_id uuid,
  p_guardian_id uuid,
  p_username text,
  p_password text
)
returns uuid
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_existing public.portal_accounts;
  v_id uuid;
begin
  if p_password is null or length(p_password) < 6 or length(p_password) > 72 then
    raise exception 'invalid password length';
  end if;

  select * into v_existing
  from public.portal_accounts
  where teacher_id = p_teacher_id and username = p_username;

  if found then
    if v_existing.role <> p_role
       or v_existing.student_id is distinct from p_student_id
       or v_existing.guardian_id is distinct from p_guardian_id then
      raise exception 'username conflict';
    end if;
    update public.portal_accounts
    set password_hash = crypt(p_password, gen_salt('bf', 10)),
        is_active = true,
        failed_attempts = 0,
        locked_until = null,
        updated_at = now()
    where id = v_existing.id
    returning id into v_id;
  else
    insert into public.portal_accounts (
      teacher_id, student_id, guardian_id, role, username, password_hash
    ) values (
      p_teacher_id, p_student_id, p_guardian_id, p_role, p_username,
      crypt(p_password, gen_salt('bf', 10))
    )
    returning id into v_id;
  end if;

  -- (0163) كل الروابط الحية لنفس الهدف تتلغي بمجرد ما الحساب بقى بكلمة سر
  if p_role = 'guardian' and p_guardian_id is not null then
    update public.guardian_access_tokens
    set revoked_at = now()
    where guardian_id = p_guardian_id
      and revoked_at is null;
  elsif p_role = 'student' and p_student_id is not null then
    update public.student_access_tokens
    set revoked_at = now()
    where student_id = p_student_id
      and revoked_at is null;
  end if;

  return v_id;
end $$;

revoke execute on function public.portal_account_apply_password(uuid, text, uuid, uuid, text, text)
  from public, anon, authenticated;

create or replace function public.portal_account_change_password(
  p_session_token text,
  p_old_password text,
  p_new_password text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  acct public.portal_accounts;
  v_hash text := encode(digest(p_session_token, 'sha256'), 'hex');
begin
  acct := public.portal_resolve_session_account(p_session_token);

  if crypt(coalesce(p_old_password, ''), acct.password_hash) <> acct.password_hash then
    raise exception 'invalid credentials';
  end if;

  if p_new_password is null or length(p_new_password) < 6 or length(p_new_password) > 72 then
    raise exception 'invalid password length';
  end if;

  update public.portal_accounts
  set password_hash = crypt(p_new_password, gen_salt('bf', 10)),
      updated_at = now()
  where id = acct.id;

  update public.portal_sessions
  set revoked_at = now()
  where account_id = acct.id
    and revoked_at is null
    and token_hash <> v_hash;

  -- (0163) تغيير كلمة السر يلغي روابط الوصول الحية كمان، لا الجلسات بس
  if acct.role = 'guardian' and acct.guardian_id is not null then
    update public.guardian_access_tokens
    set revoked_at = now()
    where guardian_id = acct.guardian_id
      and revoked_at is null;
  elsif acct.role = 'student' and acct.student_id is not null then
    update public.student_access_tokens
    set revoked_at = now()
    where student_id = acct.student_id
      and revoked_at is null;
  end if;

  return jsonb_build_object('ok', true);
end $$;

grant execute on function public.portal_account_change_password(text, text, text) to anon, authenticated;

commit;
