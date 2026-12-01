-- ============================================================================
-- 0112 — محتوى بوابات الباقات (بند المالك 35 — قرار مدير #311)
-- ----------------------------------------------------------------------------
-- المصفوفة المعتمدة للمجاني (قرار #311 — تحل محل مصفوفة المقترح
-- 8 مفاتيح في تقرير التدقيق): plan_locked لستة مفاتيح فقط:
--   personal_page · booking_page · analytics · at_risk · export ·
--   multi_centre
-- المفاتيح الحدّية بقيت مفتوحة بقرار صريح: ai_assistant يبقى شغالاً
-- للمجاني وحدّ 100 رسالة/شهر هو البوابة (بلا قفل صفحة)؛ team_accounts
-- يبقى بحدّه العددي 1 والصفحة ظاهرة بمسار ترقية (بلا قفل كامل)؛
-- announcements تبقى مفتوحة للمجاني.
-- بذرة free وtrial القديمة مرآة لبعضهما (تقرير التدقيق §٥) — نفس
-- الستة في الاثنتين. «تجربة 30 يوم برو» ليست باقة: اشتراك pro بحالة
-- trial — لا تمسّه البذرة هنا.
-- والمكمل الصريح: الباقات الأعلى تُزرع 'working' للمفاتيح التي
-- تفتحها (pro/pilot للخمسة البرو، وcenter للستة) — بلا هذا لا
-- يستطيع unlock_plans في effective_entitlements تسمية باقة الترقية
-- في صفحة القفل إطلاقاً (لا خطة تحمل 'working' صريحاً). multi_centre
-- للسنتر وحده عمداً — فلا تُزرع working لها في pro/pilot.
--
-- ما تبنيه المهاجرة:
-- • (١) بذرة plans.features للباقتين (دمج لا استبدال — أي قيمة
--   مضبوطة من الأدمن مسبقاً تبقى؛ إعادة التشغيل آمنة) + سطرا تدقيق.
-- • (٢) teacher_has_personal_page: إضافة 'center' لقائمة الاستحقاق
--   (خلل عكسي من التدقيق: السنتر الأعلى كان مقفولاً عن صفحته) +
--   محاسبة trial_ends_at (فجوة الانتهاء من التدقيق): اشتراك trial
--   منتهي التاريخ يفقد الاستحقاق حتى يتحرك الأدمن. enrolment_
--   resolve_profile يستدعيها فيرث الإصلاحين تلقائياً.
-- • (٣) بوابة إنشاء روابط الحجز خادمياً (قرار #311: الإنشاء +
--   الروابط الجديدة فقط): تريجر BEFORE INSERT على enrolment_links
--   يرفض إنشاء رابط جديد لمدرّس محسوم booking_page عنده
--   plan_locked — بنفس ترتيب حسم 0100 (عالمي > استثناء > خطة >
--   افتراضي working) عبر دالة داخلية. الروابط المنشورة أصلاً لا
--   تُمس: التريجر INSERT فقط — فتحديثات UPDATE (تفعيل/تعطيل،
--   last_used_at من الحلّ العام) تمر كما هي، ومسارات الخدمة العامة
--   (/book و/centre وby_profile) بلا أي قفل عند الفتح.
--   والتريجر يتخطى كتابات بلا جلسة (auth.uid() غائب — قناة
--   الإدارة/المهاجرات/التجهيزات) فلا يكسر استعادة أو تجهيزات.
-- ترتيب التطبيق بعد 0100 و0106 و0107 و0111.
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) بذرة المصفوفة المعتمدة للمجاني (+trial المرآة) — دمج آمن
-- ---------------------------------------------------------------------------
update public.plans
   set features = coalesce(features, '{}'::jsonb) ||
     '{"personal_page": "plan_locked", "booking_page": "plan_locked",
       "analytics": "plan_locked", "at_risk": "plan_locked",
       "export": "plan_locked", "multi_centre": "plan_locked"}'::jsonb
 where slug in ('free', 'trial');

update public.plans
   set features = coalesce(features, '{}'::jsonb) ||
     '{"personal_page": "working", "booking_page": "working",
       "analytics": "working", "at_risk": "working",
       "export": "working"}'::jsonb
 where slug in ('pro', 'pilot');

update public.plans
   set features = coalesce(features, '{}'::jsonb) ||
     '{"personal_page": "working", "booking_page": "working",
       "analytics": "working", "at_risk": "working",
       "export": "working", "multi_centre": "working"}'::jsonb
 where slug = 'center';

insert into public.platform_audit_log
  (admin_user_id, action, target_teacher_id, details)
values
  (null, 'plan_features_seeded', null,
   jsonb_build_object('migration', '0112',
                      'plan_slug', 'free',
                      'features', jsonb_build_object(
                        'personal_page', 'plan_locked',
                        'booking_page', 'plan_locked',
                        'analytics', 'plan_locked',
                        'at_risk', 'plan_locked',
                        'export', 'plan_locked',
                        'multi_centre', 'plan_locked'),
                      'reason', 'owner item 35 — manager decision #311')),
  (null, 'plan_features_seeded', null,
   jsonb_build_object('migration', '0112',
                      'plan_slug', 'trial',
                      'features', jsonb_build_object(
                        'personal_page', 'plan_locked',
                        'booking_page', 'plan_locked',
                        'analytics', 'plan_locked',
                        'at_risk', 'plan_locked',
                        'export', 'plan_locked',
                        'multi_centre', 'plan_locked'),
                      'reason', 'owner item 35 — manager decision #311')),
  (null, 'plan_features_seeded', null,
   jsonb_build_object('migration', '0112',
                      'plan_slug', 'pro/pilot/center',
                      'features', jsonb_build_object(
                        'personal_page', 'working',
                        'booking_page', 'working',
                        'analytics', 'working',
                        'at_risk', 'working',
                        'export', 'working',
                        'multi_centre', 'working (center only)'),
                      'reason', 'owner item 35 — unlock plans for the lock page (0100 unlock_plans)'));

-- ---------------------------------------------------------------------------
-- 2) teacher_has_personal_page: السنتر مستحق + انتهاء التجربة يُحسَب
--    (نفس جسم 0074 حرفياً عدا سطري القائمة والانتهاء)
-- ---------------------------------------------------------------------------
create or replace function public.teacher_has_personal_page(p_teacher_id uuid)
returns boolean
language plpgsql
stable
security definer
set search_path = public, extensions
as $$
declare
  v_entitled boolean := false;
  v_row record;
begin
  -- 0112: 'center' انضمت لقائمة الاستحقاق (كانت غائبة فالسنتر
  -- الأعلى كان مقفولاً عن صفحته) + اشتراك trial منتهي التاريخ
  -- (trial_ends_at في الماضي) يفقد الاستحقاق.
  select (s.plan_slug in ('pro', 'pilot', 'center')
          and s.status in ('active', 'trial')
          and (s.status <> 'trial'
               or s.trial_ends_at is null
               or s.trial_ends_at > now()))
    into v_entitled
    from public.subscriptions s
   where s.teacher_id = p_teacher_id;

  v_entitled := coalesce(v_entitled, false);

  -- التجاوزات النشطة بترتيب الإنشاء: الأحدث يفوز (مرآة حلّ 0059/0063)
  for v_row in
    select value
      from public.account_overrides
     where teacher_id = p_teacher_id
       and kind = 'feature'
       and key = 'personal_page'
       and (expires_at is null or expires_at > now())
     order by created_at asc
  loop
    v_entitled := (v_row.value = 'true'::jsonb);
  end loop;

  return v_entitled;
end $$;

revoke execute on function public.teacher_has_personal_page(uuid)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 3) بوابة إنشاء روابط الحجز — دالة داخلية + تريجر INSERT فقط
-- ---------------------------------------------------------------------------
-- حسم booking_page لمدرّس بعينه بترتيب 0100 حرفياً (عالمي >
-- استثناء حساب > خطة > افتراضي working) — داخلية فقط: لا تنفيذ
-- لأي دور عميل (تستدعيها دالة التريجر) فالعميل لا يقرأ منها شيئاً.
create or replace function public.teacher_booking_page_locked(p_teacher_id uuid)
returns boolean
language plpgsql
stable
security definer
set search_path = public, extensions
as $$
declare
  v_plan_slug text;
  v_plan_features jsonb := '{}'::jsonb;
  v_global text;
  v_override jsonb;
begin
  select s.plan_slug, p.features
    into v_plan_slug, v_plan_features
    from public.subscriptions s
    join public.plans p on p.slug = s.plan_slug
   where s.teacher_id = p_teacher_id;

  -- بلا اشتراك: افتح كما اليوم (لا قفل بلا خطة).
  if not found then
    return false;
  end if;

  v_plan_features := coalesce(v_plan_features, '{}'::jsonb);

  -- (1) الطبقة العالمية: أي حالة مخزّنة غير working تحسم للكل.
  select state into v_global
    from public.feature_states
   where feature_key = 'booking_page';
  if found and v_global in ('plan_locked', 'hidden') then
    return true;
  end if;

  -- (2) الاستثناء الفردي النشط: true ← مفتوح؛ false ← مقفول.
  -- الأحدث يفوز (نفس ترتيب حلّ 0059/0063).
  select value into v_override
    from public.account_overrides
   where teacher_id = p_teacher_id
     and kind = 'feature'
     and key = 'booking_page'
     and (expires_at is null or expires_at > now())
   order by created_at desc
   limit 1;
  if found then
    return not (v_override = 'true'::jsonb);
  end if;

  -- (3) حالة الخطة كما هي مخزّنة (قيمة مشوّهة تُتجاهل).
  if (v_plan_features ? 'booking_page')
     and jsonb_typeof(v_plan_features -> 'booking_page') = 'string'
     and (v_plan_features ->> 'booking_page') in ('plan_locked', 'hidden') then
    return true;
  end if;

  -- (4) افتراضي السجل: working.
  return false;
end $$;

revoke execute on function public.teacher_booking_page_locked(uuid)
  from public, anon, authenticated;

-- التريجر: إنشاء رابط جديد فقط (INSERT). UPDATE لا يُمس — فالروابط
-- المنشورة (تفعيل/تعطيل، last_used_at من الحلّ العام) تستمر كما هي.
-- وكتابات بلا جلسة (قناة الإدارة) تتخطى البوابة: الحارس للعميل
-- المالك وحده (auth.uid() هو المالك عبر RLS أصلاً).
create or replace function public.enrolment_link_booking_gate()
returns trigger
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if auth.uid() is null then
    return NEW;
  end if;

  if public.teacher_booking_page_locked(NEW.teacher_id) then
    raise exception 'booking page is not available on your plan';
  end if;

  return NEW;
end $$;

revoke execute on function public.enrolment_link_booking_gate()
  from public, anon, authenticated;

drop trigger if exists enrolment_links_booking_plan_gate
  on public.enrolment_links;

create trigger enrolment_links_booking_plan_gate
  before insert on public.enrolment_links
  for each row execute function public.enrolment_link_booking_gate();

commit;

-- ============================================================================
-- نهاية 0112 — بذرة 6 مفاتيح plan_locked للمجاني (+trial) | استحقاق
-- الصفحة الشخصية: center + انتهاء trial | بوابة إنشاء روابط الحجز
-- (تريجر INSERT فقط — الروابط المنشورة تعمل كما هي).
-- ترتيب التطبيق بعد 0100 و0106 و0107 و0111.
-- ⚠️ غير مطبّقة على الإنتاج — التطبيق عند تجميد فيز 2 + بوابة QA فقط.
-- ⚠️ المدرّس الديمو (باقة trial) لن يستطيع تجديد رابط حجزه بعد
--    التطبيق حتى يمنحه الأدمن تجاوز booking_page — رابطه الحالي يعمل.
-- ============================================================================
