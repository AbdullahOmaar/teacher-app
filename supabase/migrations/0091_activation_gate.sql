-- ============================================================================
-- 0091 — بوابة التفعيل: لا كتابة قبل تفعيل الحساب (3A-956)
-- قرار المالك 2026-11-29: قبل التفعيل (teachers.account_activated = false —
-- 0055/0057) الدخول والتصفّح يعملان كالمعتاد (القراءة مفتوحة بالكامل)، لكن
-- أي كتابة على بيانات مساحة العمل مرفوضة خادمياً برسالة مصمّمة واحدة يعرفها
-- العميل: الاستثناء 'account_not_activated' (يترجمها friendlyDbError إلى
-- «حسابك لسه مش مفعّل — في انتظار موافقة الإدارة»). من لحظة التفعيل تنفتح
-- الكتابة ضمن حدود الباقة القائمة (الاستحقاقات كما هي — لا تغيير هنا).
--
-- الآلية (سابقة 0081): تريجر BEFORE INSERT/UPDATE/DELETE على كل جدول بيانات
-- مدرّس له مسار كتابة من طرف المدرّس/المساعد. الحارس لا يعتمد على
-- current_user (داخل دوال security definer يكون postgres — درس 0081) بل
-- على auth.uid(): معرّف الفاعل الحقيقي من JWT الطلب، يعمل داخل الدوال
-- المعرّفة ومن مسارات REST المباشرة سواء بسواء — فتُغطّى الكتابات المباشرة
-- وكتابات RPC في ضربة واحدة، بلا تعديل متن الدوال القائمة.
--
-- قاعدة الفاعل: الكتابة تُرفض فقط حين يكون الفاعل هو مالك مساحة العمل
-- نفسها أو عضواً نشطاً فيها، ومساحة العمل غير مفعّلة. auth.uid() فارغ =
-- خارج البوابة دائماً (service role، فاعلو البوابات العامة بالتوكنات،
-- الكرون، واجهة الإدارة المباشرة) — فلا تنكسر البوابات ولا الحجوزات
-- العامة ولا مهام الخلفية. التفعيل الحاكم هو تفعيل مالك مساحة العمل
-- (صف teachers للصف المتأثر) — المساعد يعمل تحت تفعيل مالك سنتره المضيف
-- لا تحت حسابه هو.
--
-- تجاوز موقّع داخل المعاملة (app.activation_gate_bypass = 'on') لثلاث
-- دوال بعينها تُعاد كتابتها حرفياً أدناه + سطر واحد:
--   ١) create_teacher_profile_for_self (0057): إنشاء الحساب غير المفعّل
--      نفسه + صف إعداداته — يجب أن يعمل قبل التفعيل بطبيعته.
--   ٢) delete_my_teacher_account (0075): الخروج حق دائم — الحذف الناعم
--      وتعطيل حسابات البوابات يجب أن يعملا لأي مالك، مفعّلاً كان أو لا.
--   ٣) platform_set_account_activated (0061): مفتاح التفعيل نفسه بيد
--      الأدمن — قلب العلم على صف teachers لا يجوز أن تحبسه البوابة
--      (حالة الأدمن = المالك نفسه على حسابه).
-- claim_teacher_invites لا يحتاج تجاوزاً: وقت الادعاء المدعو ليس عضواً
-- نشطاً بعد، فقاعدة الفاعل تمرّره بطبيعتها.
--
-- خارج البوابة عمداً (لا مسار كتابة من طرف المدرّس أصلاً):
--   account_overrides + subscriptions + platform_audit_log (سطح أدمن
--   خالص بدوال platform_* المحروسة)، usage_counters (عدّادات نظام)،
--   whatsapp_message_log + push_delivery_log + push_digest_log (سجلّات
--   نظام تُكتب بمفتاح الخدمة)، error_reports (قياس أخطاء العميل الآلي —
--   حبسه يكسر تقارير الأعطال لجلسات غير مفعّلة)، push_subscriptions
--   (سباكة أجهزة تُكتب آلياً أثناء التصفّح نفسه).
-- التخزين (Storage) خارج النطاق: صفوفه في الجداول أعلاه محبوسة، فلا
-- مرفق بلا صف. إرسال واتساب من دالة حدّية بمفتاح الخدمة لحساب كان
-- مفعّلاً ثم عُطّل بعد ضبط التكامل: لا تمسّه هذه البوابة (مسار إرسال
-- لا كتابة بيانات) — متابعة موثّقة في تقرير المهمة.
--
-- ⚠️ غير مطبّقة على الديمو/الإنتاج في هذا الـPR — التطبيق يركب تسلسل
-- الدمج عند بوابة التجميد (قاعدة 2026-11-25). قسم التفويض الحي 0091
-- في scripts/authz_tests.py يتخطى نفسه بنعومة حتى التطبيق.
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) مساعدات (security definer — المساعد لا يقرأ صف مدرّسه المضيف بـRLS،
--    ففحص التفعيل/العضوية لا يمكن أن يكون invoker)
-- ---------------------------------------------------------------------------

-- تفعيل مساحة عمل بعينها. مساحة غير موجودة = مفعّلة (لا شيء يُحبس؛
-- قيود FK/RLS تتكفّل بالوجود).
create or replace function public.workspace_account_activated(p_teacher_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public, extensions
as $$
  select coalesce(
    (select t.account_activated
       from public.teachers t
      where t.id = p_teacher_id),
    true);
$$;

revoke execute on function public.workspace_account_activated(uuid) from public;
grant execute on function public.workspace_account_activated(uuid)
  to authenticated, service_role;

-- هل هذا الفاعل محبوس عن الكتابة في هذه المساحة؟ (انظر قاعدة الفاعل
-- في الترويسة). تُمنح للعموم لأن التريجر يعمل بسياق أي دور يكتب —
-- بما فيه anon في إدراج حجز عام — وقيمتها boolean على معرّف واحد
-- (حالة التفعيل ليست سراً: تظهر من سلوك التطبيق نفسه).
create or replace function public.activation_actor_blocked(p_teacher_id uuid)
returns boolean
language plpgsql
stable
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    return false;
  end if;
  if coalesce(current_setting('app.activation_gate_bypass', true), '') = 'on' then
    return false;
  end if;
  if public.workspace_account_activated(p_teacher_id) then
    return false;
  end if;
  return exists (
           select 1
             from public.teachers t
            where t.id = p_teacher_id
              and t.owner_user_id = v_uid
         )
      or exists (
           select 1
             from public.teacher_members m
            where m.teacher_id = p_teacher_id
              and m.user_id = v_uid
              and m.status = 'active'
         );
end $$;

grant execute on function public.activation_actor_blocked(uuid) to public;

-- RPC العميل: «هل مساحة عملي مفعّلة؟» — للمالك أو عضو نشط فقط (المساعد
-- لا يقرأ صف المضيف بـRLS، فهذه قناته الوحيدة لمعرفة تفعيل مضيفه).
create or replace function public.workspace_activated(p_teacher_id uuid)
returns boolean
language plpgsql
stable
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'not authorized';
  end if;
  if not (
    exists (
      select 1
        from public.teachers t
       where t.id = p_teacher_id
         and t.owner_user_id = v_uid
    )
    or exists (
      select 1
        from public.teacher_members m
       where m.teacher_id = p_teacher_id
         and m.user_id = v_uid
         and m.status = 'active'
    )
  ) then
    raise exception 'not authorized';
  end if;
  return public.workspace_account_activated(p_teacher_id);
end $$;

revoke execute on function public.workspace_activated(uuid) from public, anon;
grant execute on function public.workspace_activated(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- 2) دالة التريجر: حلّ مساحة العمل من الصف المتأثر ثم قاعدة الفاعل.
--    الوصول لـNEW/OLD بنمط 0081 نفسه (تفريع على TG_OP).
-- ---------------------------------------------------------------------------
create or replace function public.activation_gate_guard()
returns trigger
language plpgsql
set search_path = public, extensions
as $$
declare
  v_workspace uuid;
begin
  if TG_TABLE_NAME = 'teachers' then
    -- صف المدرّس نفسه هو مساحة العمل. عند INSERT لا يوجد صف بعد في
    -- الجدول، فيقرأ فحص التفعيل «مفعّل» افتراضياً ويمرّ الإنشاء —
    -- إنشاء الحساب لا تحبسه البوابة أبداً.
    v_workspace := case when TG_OP = 'DELETE' then OLD.id else NEW.id end;
  elsif TG_TABLE_NAME = 'support_ticket_messages' then
    -- الجدول الوحيد بلا teacher_id: الحلّ عبر تذكرته الأم.
    select t.teacher_id into v_workspace
      from public.support_tickets t
     where t.id = (case when TG_OP = 'DELETE' then OLD.ticket_id else NEW.ticket_id end);
  else
    v_workspace := case when TG_OP = 'DELETE' then OLD.teacher_id else NEW.teacher_id end;
  end if;

  if v_workspace is not null
     and public.activation_actor_blocked(v_workspace) then
    raise exception 'account_not_activated';
  end if;
  return coalesce(NEW, OLD);
end $$;

revoke all on function public.activation_gate_guard() from public;

-- ---------------------------------------------------------------------------
-- 3) التريجرات — كل جدول بيانات مدرّس له مسار كتابة من طرف المدرّس
--    (سياسة RLS للمالك/العضو أو RPC معرّفة يستدعيها JWT مدرّس).
-- ---------------------------------------------------------------------------
do $$
declare
  t text;
  gated_tables text[] := array[
    -- قلب التدريس
    'students', 'groups', 'enrollments', 'sessions', 'attendance',
    'assessments', 'assessment_questions', 'scores', 'holidays',
    'group_waitlist', 'enrolment_links',
    -- المال والدفتر
    'invoices', 'invoice_lines', 'payments', 'receipt_counters',
    'expenses', 'recurring_expenses', 'suppliers',
    'purchases', 'purchase_lines', 'purchase_payments',
    'sales', 'sale_lines', 'daily_closings', 'payment_proofs',
    -- البوابات والامتحانات أونلاين
    'guardians', 'guardian_students', 'guardian_access_tokens',
    'student_access_tokens', 'portal_accounts', 'portal_sessions',
    'online_exams', 'online_exam_tokens', 'exam_attempts',
    -- المتابعة والإشعارات والنشاط
    'at_risk_followups', 'student_notes', 'activity_log',
    'guardian_notifications', 'guardian_notification_deliveries',
    -- الهوية والملف والإعدادات والتكاملات
    'teachers', 'teacher_settings', 'teacher_members',
    'teacher_handle_history', 'teacher_profiles', 'teacher_profile_posts',
    'teacher_profile_content', 'teacher_profile_ratings',
    'teacher_ai_keys', 'teacher_whatsapp_config',
    'teacher_whatsapp_templates', 'teacher_feature_seen',
    -- المساعد والدعم
    'assistant_runs', 'support_tickets', 'support_ticket_messages',
    'teacher_feedback'
  ];
begin
  foreach t in array gated_tables loop
    execute format('drop trigger if exists activation_gate_trg on public.%I', t);
    execute format(
      'create trigger activation_gate_trg '
      'before insert or update or delete on public.%I '
      'for each row execute function public.activation_gate_guard()', t);
  end loop;
end $$;

-- ---------------------------------------------------------------------------
-- 4) إعادة كتابة حرفية + سطر تجاوز واحد (set_config محلي للمعاملة) لثلاث
--    دوال يجب أن تعمل عبر البوابة بطبيعتها — انظر الترويسة.
-- ---------------------------------------------------------------------------

-- 4.1) create_teacher_profile_for_self — نص 0057 حرفياً + سطر التجاوز:
--      إدراج صف الإعدادات الافتراضي يلي إنشاء صف مدرّس غير مفعّل،
--      فيحبسه التريجر لولا التجاوز.
create or replace function public.create_teacher_profile_for_self(
  p_display_name text,
  p_phone text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid   uuid := auth.uid();
  v_email text := lower(btrim(coalesce(auth.jwt() ->> 'email', '')));
  v_phone text := btrim(coalesce(
    p_phone,
    auth.jwt() -> 'user_metadata' ->> 'phone',
    ''
  ));
  v_row   public.teachers;
begin
  -- بوابة التفعيل (0091): إنشاء الحساب نفسه مستثنى — التجاوز محلي
  -- لهذه المعاملة فقط.
  perform set_config('app.activation_gate_bypass', 'on', true);

  -- الحارس يعمل أيضاً عند غياب الجلسة: auth.uid() null يرفع فوراً.
  if v_uid is null then
    raise exception 'not authenticated';
  end if;

  -- صف قائم: آمنة التكرار — يُرجع كما هو بلا بوابة (لا قفل بأثر رجعي).
  select * into v_row from public.teachers where id = v_uid;
  if found then
    return jsonb_build_object(
      'id', v_row.id,
      'owner_user_id', v_row.owner_user_id,
      'display_name', v_row.display_name,
      'avatar_url', v_row.avatar_url,
      'phone', v_row.phone,
      'account_activated', v_row.account_activated,
      'created_at', v_row.created_at,
      'updated_at', v_row.updated_at
    );
  end if;

  -- البوابة ببريد الجلسة نفسه (لا نثق بمعامل هوية خارجي) + الهاتف
  -- المكتوب وقت التسجيل (انظر حد (2) في الترويسة).
  if not public.can_self_register(v_email, v_phone) then
    raise exception 'registration closed';
  end if;

  -- ملف المدرس الجديد: غير مفعّل حتى يفعّله الأدمن (قرار البايلوت) —
  -- داخل الـ RPC فقط، افتراضي العمود يبقى true لمسارات الإنشاء الأخرى.
  insert into public.teachers
    (id, owner_user_id, display_name, phone, account_activated)
  values
    (v_uid, v_uid, btrim(coalesce(p_display_name, '')), nullif(v_phone, ''), false)
  returning * into v_row;

  -- صف الإعدادات الافتراضي: بقية الأعمدة defaults في المخطط (نفس
  -- عقد الـ onboarding في src/features/auth/api.ts حرفياً).
  insert into public.teacher_settings (teacher_id)
  values (v_uid)
  on conflict (teacher_id) do nothing;

  return jsonb_build_object(
    'id', v_row.id,
    'owner_user_id', v_row.owner_user_id,
    'display_name', v_row.display_name,
    'avatar_url', v_row.avatar_url,
    'phone', v_row.phone,
    'account_activated', v_row.account_activated,
    'created_at', v_row.created_at,
    'updated_at', v_row.updated_at
  );
end $$;

-- الإنشاء للمصادقين فقط — anon لا يملك جلسة أصلاً فيُرفض بحارسه.
revoke execute on function public.create_teacher_profile_for_self(text, text) from public, anon;
grant execute on function public.create_teacher_profile_for_self(text, text) to authenticated;

-- 4.2) delete_my_teacher_account — نص 0075 حرفياً + سطر التجاوز:
--      تعليم الحذف الناعم على صفوف teachers وتعطيل portal_accounts
--      يجب أن يعملا لمالك غير مفعّل أيضاً (الخروج حق دائم).
create or replace function public.delete_my_teacher_account(p_confirmation text)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid := auth.uid();
  v_email text;
  v_primary_id uuid;
  v_now timestamptz := now();
  v_centres int := 0;
begin
  -- بوابة التفعيل (0091): حذف الحساب مستثنى — التجاوز محلي لهذه
  -- المعاملة فقط.
  perform set_config('app.activation_gate_bypass', 'on', true);

  if v_uid is null then
    raise exception 'not authenticated';
  end if;

  -- السنتر الأساسي: الصف التاريخي id = uid إن وُجد، وإلا أقدم سنتر
  -- مملوك (نفس قاعدة حلّ الهوية في العميل). غيابه = ليس مالكاً.
  select id into v_primary_id
  from public.teachers
  where owner_user_id = v_uid
  order by (id = v_uid) desc, created_at asc
  limit 1;
  if v_primary_id is null then
    raise exception 'no teacher profile';
  end if;

  select email into v_email from auth.users where id = v_uid;
  if v_email = 'demo@teacher-app.com' then
    raise exception 'demo account cannot be deleted';
  end if;

  -- حذف ناعم قائم أصلاً؟ رفض صريح بدل نجاح وهمي.
  if exists (
    select 1 from public.teachers
    where owner_user_id = v_uid and deleted_at is not null
  ) then
    raise exception 'account already deleted';
  end if;

  -- حجة التأكيد: بريد الحساب نفسه كما يكتبه المالك في الواجهة.
  -- إصلاح QA على PR #71 (تعليق 7231230488): حساب هاتف فقط (بريد
  -- NULL) كان يتخطى التأكيد بحجة فارغة '' عبر coalesce(v_email, '') —
  -- البريد NULL أو الحجة الفارغة (بعد التقليم) يُرفضان صراحة قبل أي مسار حذف.
  if v_email is null
     or p_confirmation is null
     or btrim(p_confirmation) = ''
     or lower(btrim(p_confirmation)) <> lower(v_email) then
    raise exception 'confirmation mismatch';
  end if;

  -- الحذف الناعم: كل سناتر المالك تُعلَّم، والبيانات كلها تبقى.
  update public.teachers
  set deleted_at = v_now
  where owner_user_id = v_uid and deleted_at is null;
  get diagnostics v_centres = row_count;

  -- حسابات البوابات التابعة للسناتر المحذوفة تُعطَّل فوراً.
  update public.portal_accounts pa
  set is_active = false
  from public.teachers t
  where pa.teacher_id = t.id
    and t.owner_user_id = v_uid;

  -- قطع الجلسات على كل الأجهزة + حظر الدخول حتى نهاية النافذة
  -- (الرفع يدوي عند الاستعادة الموثقة — انظر الترويسة).
  delete from auth.sessions where user_id = v_uid;
  update auth.users
  set banned_until = v_now + interval '100 years'
  where id = v_uid;

  return jsonb_build_object(
    'teacher_id', v_primary_id,
    'soft_deleted', true,
    'deleted_at', v_now,
    'purge_after', v_now + interval '30 days',
    'centres_marked', v_centres
  );
end $$;

revoke execute on function public.delete_my_teacher_account(text) from public;
revoke execute on function public.delete_my_teacher_account(text) from anon;
grant execute on function public.delete_my_teacher_account(text) to authenticated;

-- 4.3) platform_set_account_activated — نص 0061 حرفياً + سطر التجاوز:
--      قلب علم التفعيل نفسه تحديث على teachers؛ حين يكون الأدمن هو
--      مالك السنتر نفسه تحبس البوابة القلبَ لولا التجاوز.
create or replace function public.platform_set_account_activated(
  p_teacher_id uuid,
  p_activated boolean,
  p_reason text default null
)
returns uuid
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_previous boolean;
begin
  if not public.is_platform_admin() then
    raise exception 'not authorized';
  end if;

  -- بوابة التفعيل (0091): مفتاح التفعيل نفسه مستثنى — التجاوز محلي
  -- لهذه المعاملة فقط.
  perform set_config('app.activation_gate_bypass', 'on', true);

  select account_activated into v_previous
    from public.teachers
   where id = p_teacher_id;

  if not found then
    raise exception 'teacher not found';
  end if;

  -- قلب العلم فقط — لا مساس بأي بيانات تشغيلية للحساب إطلاقاً.
  update public.teachers
     set account_activated = p_activated
   where id = p_teacher_id;

  -- الأثر في سجل تدقيق المنصة — في نفس المعاملة.
  insert into public.platform_audit_log
    (admin_user_id, action, target_teacher_id, details)
  values (auth.uid(),
          case when p_activated
               then 'account_activated'
               else 'account_deactivated' end,
          p_teacher_id,
          jsonb_build_object('activated', p_activated,
                             'previous', v_previous,
                             'reason', p_reason));

  return p_teacher_id;
end $$;

revoke execute on function public.platform_set_account_activated(uuid, boolean, text) from public, anon;
grant execute on function public.platform_set_account_activated(uuid, boolean, text) to authenticated;

commit;

-- ============================================================================
-- نهاية 0091 — جداول جديدة: لا شيء | دوال جديدة: workspace_account_activated
-- / activation_actor_blocked / workspace_activated / activation_gate_guard
-- + 55 تريجر activation_gate_trg | دوال مُعاد كتابتها حرفياً + سطر تجاوز:
-- create_teacher_profile_for_self (0057) / delete_my_teacher_account (0075)
-- / platform_set_account_activated (0061). ترتيب التطبيق بعد 0090.
-- ⚠️ غير مطبّقة على الديمو/الإنتاج — التطبيق عند بوابة تجميد فيز 2 + QA.
-- ============================================================================
