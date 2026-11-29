-- ===========================================================================
-- 0099 — مُنتقي السنتر عند دخول البوابات (3A-957 — الخيار «أ»: توحيد
-- الدخول فقط، قرار المالك 2026-11-29).
--
-- المشكلة: portal_login (0041/0043/0056) يطابق اسم الدخول + كلمة السر
-- عبر كل المدرسين؛ فإذا كان الطالب مسجلاً عند أكثر من مدرس/سنتر بنفس
-- اسم الدخول ونفس كلمة السر، وقع فرع الخطأ التوجيهي الموثق
-- «multiple accounts match» وطُلب منه استخدام رابطه — حتى لو كان
-- يعرف كلمة سره ويريد الدخول.
--
-- التغيير (الخيار أ فقط — لا توحيد بيانات ولا هويات؛ الخياران ب/ج
-- فيز 3 بقرار المالك):
-- 1) portal_login: جسم 0056 حرفياً مع تغييرين فقط — حلقة المطابقة
--    تجمع معرّفات الحسابات المطابقة، وفرع «أكثر من حساب» يرجع بدل
--    الخطأ حمولة اختيار {needs_choice, choices}: قائمة السناتر
--    المطابقة (اسم المدرس + اسم الطالب عند هذا السنتر لحساب الطالب).
--    لا تُفتح جلسة ولا يُصفَّر عدّاد في هذا الفرع — لم يختر أحد بعد.
--    مسارا الصفر/واحد مطابقان لـ 0056 حرفياً (عدّاد الفشل والقفل
--    والجلسة عبر portal_issue_session).
-- 2) portal_login_choose (جديدة): إكمال الدخول بعد الاختيار — تعيد
--    تشغيل نفس مطابقة 0056 بنفس الاعتماد (اسم الدخول + كلمة السر)،
--    وتشترط أن يكون الحساب المختار ضمن المطابقات المتحقق منها فعلاً،
--    ثم تصفّر عدّاده وتفتح جلسته عبر portal_issue_session — نفس عقد
--    نجاح portal_login حرفياً. أي اختيار خارج المطابقات = خطأ الاعتماد
--    العام نفسه، بلا أي معلومة عن الحسابات المطابقة.
--
-- الأمان: كلمة السر تُتحقق خادمياً (bcrypt) في النداءين معاً — قائمة
-- السناتر لا تظهر إلا بعد تحقق كلمة السر من كل حساب فيها، والحمولة
-- لا تحمل إلا بيانات عرض عامة (اسم المدرس ظاهر أصلاً في صفحته
-- العامة). القفل وعدّاد الفشل يعملان في النداءين كما في 0056.
--
-- ⚠️ هجرة كود فقط — لا تُطبَّق على الإنتاج بقاعدة تجميد الفيز؛
-- التطبيق عند بوابة تجميد فيز 2 + QA. (حتى تطبيقها يبقى سلوك
-- العميل الحالي: خطأ «multiple accounts match» التوجيهي المصمم.)
-- ===========================================================================

-- ---------------------------------------------------------------------------
-- الدخول العام — جسم 0056 حرفياً مع تغييرين: جمع معرّفات المطابقات
-- في الحلقة، وفرع التعدد يرجع قائمة اختيار بدل خطأ التوجيه.
-- ---------------------------------------------------------------------------
create or replace function public.portal_login(
  p_username text,
  p_password text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_phone text := public.portal_norm_phone(p_username);
  v_code text := upper(btrim(coalesce(p_username, '')));
  v_match public.portal_accounts;
  v_match_count int := 0;
  v_match_ids uuid[] := '{}';
  cand public.portal_accounts;
begin
  if p_password is null or length(p_password) = 0 then
    return jsonb_build_object('error', 'invalid credentials');
  end if;

  for cand in
    select * from public.portal_accounts
    where is_active
      and (
        username = v_phone
        or username = v_code
        or (
          role = 'student'
          and length(v_phone) >= 10
          and exists (
            select 1 from public.students s
            where s.id = portal_accounts.student_id
              and public.portal_norm_phone(s.phone) = v_phone
          )
        )
      )
    limit 10
  loop
    if cand.locked_until is not null and cand.locked_until > now() then
      continue;
    end if;
    if crypt(p_password, cand.password_hash) = cand.password_hash then
      v_match := cand;
      v_match_count := v_match_count + 1;
      v_match_ids := array_append(v_match_ids, cand.id);
    end if;
  end loop;

  if v_match_count = 0 then
    -- عدّاد فشل على كل الحسابات النشطة المرشحة (باسم الدخول أو بهاتف
    -- الطالب) وقفل 15 دقيقة عند بلوغ 8 محاولات متراكمة — التحديث يسبق
    -- الإرجاع ولا يتبعه أي رفع (إصلاح 0043).
    update public.portal_accounts
    set failed_attempts = failed_attempts + 1,
        locked_until = case
          when failed_attempts + 1 >= 8 then now() + interval '15 minutes'
          else locked_until
        end,
        updated_at = now()
    where is_active
      and (
        username = v_phone
        or username = v_code
        or (
          role = 'student'
          and length(v_phone) >= 10
          and exists (
            select 1 from public.students s
            where s.id = portal_accounts.student_id
              and public.portal_norm_phone(s.phone) = v_phone
          )
        )
      )
      and (locked_until is null or locked_until <= now());
    return jsonb_build_object('error', 'invalid credentials');
  end if;

  if v_match_count > 1 then
    -- 3A-957 (الخيار أ): بدل خطأ التوجيه «multiple accounts match»،
    -- أعد قائمة السناتر المطابقة ليختار صاحب الحساب سنتره بنفسه، ثم
    -- يكمل الدخول عبر portal_login_choose بنفس الاعتماد. لا جلسة
    -- هنا ولا تصفير عدّاد — الاختيار لم يحدث بعد.
    return jsonb_build_object(
      'needs_choice', true,
      'choices', (
        select coalesce(jsonb_agg(jsonb_build_object(
          'account_id', a.id,
          'teacher_id', a.teacher_id,
          'teacher_name', t.display_name,
          'role', a.role,
          'student_name', case
            when a.role = 'student' then (
              select s.name from public.students s where s.id = a.student_id
            )
            else null
          end
        ) order by t.display_name, a.created_at), '[]'::jsonb)
        from public.portal_accounts a
        join public.teachers t on t.id = a.teacher_id
        where a.id = any (v_match_ids)
      )
    );
  end if;

  update public.portal_accounts
  set failed_attempts = 0,
      locked_until = null,
      last_login_at = now(),
      updated_at = now()
  where id = v_match.id;

  return public.portal_issue_session(v_match.id);
end $$;

grant execute on function public.portal_login(text, text) to anon, authenticated;

-- ---------------------------------------------------------------------------
-- إكمال الدخول بعد اختيار السنتر: نفس مطابقة portal_login (0056)
-- بنفس الاعتماد، والحساب المختار يجب أن يكون ضمن المطابقات المتحقق
-- منها في هذا النداء نفسه — فلا يمكن تحويل الاختيار إلى تجاوز لكلمة
-- السر، ولا استخدامه لفتح جلسة حساب لم تُثبت كلمة سره هنا.
-- ---------------------------------------------------------------------------
create or replace function public.portal_login_choose(
  p_username text,
  p_password text,
  p_account_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_phone text := public.portal_norm_phone(p_username);
  v_code text := upper(btrim(coalesce(p_username, '')));
  v_match_count int := 0;
  v_match_ids uuid[] := '{}';
  cand public.portal_accounts;
begin
  if p_password is null or length(p_password) = 0 or p_account_id is null then
    return jsonb_build_object('error', 'invalid credentials');
  end if;

  for cand in
    select * from public.portal_accounts
    where is_active
      and (
        username = v_phone
        or username = v_code
        or (
          role = 'student'
          and length(v_phone) >= 10
          and exists (
            select 1 from public.students s
            where s.id = portal_accounts.student_id
              and public.portal_norm_phone(s.phone) = v_phone
          )
        )
      )
    limit 10
  loop
    if cand.locked_until is not null and cand.locked_until > now() then
      continue;
    end if;
    if crypt(p_password, cand.password_hash) = cand.password_hash then
      v_match_count := v_match_count + 1;
      v_match_ids := array_append(v_match_ids, cand.id);
    end if;
  end loop;

  if v_match_count = 0 then
    -- نفس عدّاد فشل portal_login حرفياً (0056).
    update public.portal_accounts
    set failed_attempts = failed_attempts + 1,
        locked_until = case
          when failed_attempts + 1 >= 8 then now() + interval '15 minutes'
          else locked_until
        end,
        updated_at = now()
    where is_active
      and (
        username = v_phone
        or username = v_code
        or (
          role = 'student'
          and length(v_phone) >= 10
          and exists (
            select 1 from public.students s
            where s.id = portal_accounts.student_id
              and public.portal_norm_phone(s.phone) = v_phone
          )
        )
      )
      and (locked_until is null or locked_until <= now());
    return jsonb_build_object('error', 'invalid credentials');
  end if;

  if not (p_account_id = any (v_match_ids)) then
    -- كلمة السر صحيحة لحساب آخر غير المختار (أو الحساب المختار لم
    -- يعد مطابقاً): خطأ الاعتماد العام نفسه — لا جلسة ولا معلومة.
    return jsonb_build_object('error', 'invalid credentials');
  end if;

  update public.portal_accounts
  set failed_attempts = 0,
      locked_until = null,
      last_login_at = now(),
      updated_at = now()
  where id = p_account_id;

  return public.portal_issue_session(p_account_id);
end $$;

grant execute on function public.portal_login_choose(text, text, uuid) to anon, authenticated;
