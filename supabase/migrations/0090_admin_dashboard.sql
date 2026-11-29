-- ============================================================================
-- 0090 — لوحة قيادة أدمن المنصة + تمديد التجربة (3A-949 — الدفعة 1 من
-- توسيع صلاحيات الأدمن، أمر مالك 2026-11-29: «الادمن محتاج صلاحياته
-- توسع وداشبورد اقوي»)
-- ----------------------------------------------------------------------------
-- الأساس القائم لا يُعاد بناؤه: سجل التدقيق ومسار كتابته القانوني من
-- 0055/0066، وأفعال التفعيل/الباقة من 0061 تكتب سطرها في نفس المعاملة
-- أصلاً. هذه المهاجرة تضيف ما ينقص الدفعة 1 فقط:
--
-- • `platform_dashboard()`: تجميعات لوحة القيادة بحارس أدمن — إجماليات
--   (مدرسون/طلاب/اشتراكات نشطة) بنفس دلالة platform_overview (عدّ
--   مباشر بلا مرشّحات)، و«جديد هذا الشهر/الشهر الماضي» لكل عدّاد
--   (حدود الشهر بتوقيت Africa/Cairo — توقيت عمل المنصة الوحيد)،
--   وسلسلة نمو: تسجيلات المدرسين يوماً بيوم لآخر 30 يوماً قاهرياً مع
--   تراكمي يبدأ من رصيد ما قبل النافذة.
-- • «الإيراد الشهري» null دائماً هنا: لا عمود سعر في plans بعقد 0058
--   (الأسعار قرار مالك لم يُحسم نهائياً بعد) ولا دفتر مدفوعات اشتراكات
--   في القاعدة — فلا رقم يُخترع؛ الواجهة تعرض حالة «—» المصممة كما في
--   مؤشرات 0061 تماماً، والعميل يفرض null مهما رجع من الخادم.
-- • `platform_extend_trial(p_teacher_id, p_days, p_reason)`: تمديد
--   فترة التجربة فعل أدمن موثّق — النهاية الجديدة = الأبعد من
--   (الآن، النهاية الحالية) + الأيام، والاشتراك الملغي يُرفض (تمديد
--   تجربة ملغاة بلا معنى)، وسطر `trial_extended` يُكتب في سجل تدقيق
--   المنصة عبر log_platform_audit في نفس المعاملة — فلا تمديد بلا أثر.
-- • نموذج التفعيل الجديد (3A-956 — قرار مالك 2026-11-29): التفعيل =
--   اعتماد + تعيين باقة في فعل واحد `platform_activate_teacher(
--   p_teacher_id, p_plan_slug, p_trial_ends_at, p_reason)`: يقلب
--   account_activated ويُنشئ/يحدّث الاشتراك بالباقة المختارة (الحالة
--   trial عند وجود نهاية تجربة، وإلا active) ويكتب سطر تدقيق واحد
--   account_activated تفاصيله تحمل الباقة ونهاية التجربة — فمن فعّل
--   وبأي باقة في سطر واحد. خيارات الواجهة: Free / Pro / Center /
--   تجربة برو 30 يوماً (pro بنهاية +30 يوماً). باقتا free/center غير
--   موجودتين في بذرة 0058 فتُزرعان هنا زرعاً آمن التكرار: حدود free
--   تطابق حدود trial (سقف 50 طالباً من هيكل الأسعار المعتمد)، وحدود
--   center تطابق حدود pro (الأعلى حالياً) — الحدود قيم في جدول
--   plans تُضبط بقرار الأسعار النهائي دون لمس كود.
--
-- ⛔ قاعدة تجميد الفيز (أمر مالك 2026-11-25): مهاجرة كود فقط — لا
-- تُطبَّق على قاعدة الإنتاج إلا عند تجميد فيز 2 + بوابة QA. العميل
-- يتحمّل غياب دوالها (لوحة القيادة تعرض «قريباً»، وزر التمديد يفشل
-- بخطأ مصمم) حتى البوابة. قسم authz الحي الخاص بها في
-- scripts/authz_tests.py يتخطى نفسه بتوثيق صريح ما دامت دوالها غائبة.
-- ترتيب التطبيق بعد 0086 (تعتمد is_platform_admin() من 0055 و
-- log_platform_audit() من 0066 وجدول subscriptions من 0058).
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) تجميعات لوحة القيادة — قراءة أدمن فقط، بلا أي صف تشغيلي
-- ---------------------------------------------------------------------------
create or replace function public.platform_dashboard()
returns jsonb
language plpgsql
stable
security definer
set search_path = public, extensions
as $$
declare
  v_today date := (now() at time zone 'Africa/Cairo')::date;
  v_month_start timestamptz :=
    (date_trunc('month', now() at time zone 'Africa/Cairo')
       at time zone 'Africa/Cairo');
  v_last_month_start timestamptz :=
    ((date_trunc('month', now() at time zone 'Africa/Cairo')
        - interval '1 month') at time zone 'Africa/Cairo');
  v_growth jsonb;
begin
  if not public.is_platform_admin() then
    raise exception 'not authorized';
  end if;

  -- سلسلة النمو: أيام النافذة القاهرية (آخر 30 يوماً شاملة اليوم)،
  -- جديد كل يوم، وتراكمي يبدأ من رصيد المدرسين قبل النافذة.
  select coalesce(jsonb_agg(row order by row.day), '[]'::jsonb)
    into v_growth
    from (
      select d.day,
             coalesce(p.c, 0) as new_count,
             (select count(*) from public.teachers t0
               where (t0.created_at at time zone 'Africa/Cairo')::date
                     < v_today - 29)
             + sum(coalesce(p.c, 0)) over (order by d.day) as cumulative
        from (
          select generate_series(v_today - 29, v_today,
                                 interval '1 day')::date as day
        ) d
        left join (
          select (t.created_at at time zone 'Africa/Cairo')::date as day,
                 count(*) as c
            from public.teachers t
           where (t.created_at at time zone 'Africa/Cairo')::date
                 >= v_today - 29
           group by 1
        ) p on p.day = d.day
    ) row;

  return jsonb_build_object(
    'teachers_total',
      (select count(*) from public.teachers),
    'teachers_new_this_month',
      (select count(*) from public.teachers
        where created_at >= v_month_start),
    'teachers_new_last_month',
      (select count(*) from public.teachers
        where created_at >= v_last_month_start
          and created_at < v_month_start),
    'students_total',
      (select count(*) from public.students),
    'students_new_this_month',
      (select count(*) from public.students
        where created_at >= v_month_start),
    'students_new_last_month',
      (select count(*) from public.students
        where created_at >= v_last_month_start
          and created_at < v_month_start),
    'subscriptions_active',
      (select count(*) from public.subscriptions
        where status in ('active', 'trial')),
    'subscriptions_new_this_month',
      (select count(*) from public.subscriptions
        where started_at >= v_month_start),
    'subscriptions_new_last_month',
      (select count(*) from public.subscriptions
        where started_at >= v_last_month_start
          and started_at < v_month_start),
    -- لا أسعار معتمدة ولا دفتر مدفوعات اشتراكات: null بعقد 0058.
    'monthly_revenue', null,
    'growth', v_growth
  );
end $$;

revoke execute on function public.platform_dashboard() from public, anon;
grant execute on function public.platform_dashboard() to authenticated;

-- ---------------------------------------------------------------------------
-- 2) زرع باقتي free / center (3A-956) — آمن التكرار، والحدود مرآة
--    trial/pro حتى قرار الأسعار النهائي (قيم بيانات لا كود)
-- ---------------------------------------------------------------------------
insert into public.plans (slug, name, limits, is_pilot, sort_order) values
  ('free', 'مجاني',
    '{"max_students": 50, "max_messages_month": 500, "max_storage_mb": 500, "max_team_members": 1, "max_ai_messages_month": 100}'::jsonb,
    false, 0),
  ('center', 'سنتر',
    '{"max_students": 1000, "max_messages_month": 10000, "max_storage_mb": 10240, "max_team_members": 10, "max_ai_messages_month": 5000}'::jsonb,
    false, 5)
on conflict (slug) do nothing;

-- ---------------------------------------------------------------------------
-- 3) التفعيل = اعتماد + تعيين باقة (3A-956) — فعل واحد موثّق
-- ---------------------------------------------------------------------------
create or replace function public.platform_activate_teacher(
  p_teacher_id uuid,
  p_plan_slug text,
  p_trial_ends_at timestamptz default null,
  p_reason text default null
)
returns uuid
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if not public.is_platform_admin() then
    raise exception 'not authorized';
  end if;

  if not exists (select 1 from public.teachers where id = p_teacher_id) then
    raise exception 'teacher not found';
  end if;

  if not exists (select 1 from public.plans where slug = p_plan_slug) then
    raise exception 'plan not found';
  end if;

  update public.teachers
     set account_activated = true
   where id = p_teacher_id;

  insert into public.subscriptions
    (teacher_id, plan_slug, status, trial_ends_at)
  values
    (p_teacher_id, p_plan_slug,
     case when p_trial_ends_at is not null then 'trial' else 'active' end,
     p_trial_ends_at)
  on conflict (teacher_id) do update
    set plan_slug = excluded.plan_slug,
        status = excluded.status,
        trial_ends_at = excluded.trial_ends_at,
        updated_at = now();

  -- سطر تدقيق واحد: من فعّل (الفاعل في السطر نفسه) وبأي باقة.
  perform public.log_platform_audit(
    'account_activated', p_teacher_id,
    jsonb_build_object('plan_slug', p_plan_slug,
                       'trial_ends_at', p_trial_ends_at,
                       'reason', p_reason,
                       'activation_flow', 'approve_with_plan'));

  return p_teacher_id;
end $$;

revoke execute on function public.platform_activate_teacher(uuid, text, timestamptz, text) from public, anon;
grant execute on function public.platform_activate_teacher(uuid, text, timestamptz, text) to authenticated;

-- ---------------------------------------------------------------------------
-- 4) تمديد فترة التجربة — فعل أدمن موثّق في نفس المعاملة
-- ---------------------------------------------------------------------------
create or replace function public.platform_extend_trial(
  p_teacher_id uuid,
  p_days int,
  p_reason text default null
)
returns timestamptz
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_status text;
  v_previous_end timestamptz;
  v_new_end timestamptz;
begin
  if not public.is_platform_admin() then
    raise exception 'not authorized';
  end if;

  if p_days is null or p_days < 1 or p_days > 365 then
    raise exception 'invalid trial extension days';
  end if;

  if not exists (select 1 from public.teachers where id = p_teacher_id) then
    raise exception 'teacher not found';
  end if;

  select status, trial_ends_at
    into v_status, v_previous_end
    from public.subscriptions
   where teacher_id = p_teacher_id;

  if not found then
    raise exception 'subscription not found';
  end if;

  if v_status = 'cancelled' then
    raise exception 'subscription cancelled';
  end if;

  -- التمديد من الأبعد: نهاية قائمة مستقبلية تُمدَّد من نهايتها،
  -- ونهاية منقضية/غائبة تُمدَّد من الآن — لا تمديد يبدأ في الماضي.
  v_new_end := greatest(coalesce(v_previous_end, now()), now())
               + make_interval(days => p_days);

  update public.subscriptions
     set trial_ends_at = v_new_end,
         updated_at = now()
   where teacher_id = p_teacher_id;

  -- الأثر في سجل تدقيق المنصة — في نفس المعاملة، عبر المسار القانوني.
  perform public.log_platform_audit(
    'trial_extended', p_teacher_id,
    jsonb_build_object('days', p_days,
                       'previous_trial_ends_at', v_previous_end,
                       'new_trial_ends_at', v_new_end,
                       'reason', p_reason));

  return v_new_end;
end $$;

revoke execute on function public.platform_extend_trial(uuid, int, text) from public, anon;
grant execute on function public.platform_extend_trial(uuid, int, text) to authenticated;

commit;

-- ============================================================================
-- نهاية 0090 — بلا جداول جديدة | دوال: platform_dashboard /
-- platform_activate_teacher / platform_extend_trial + زرع باقتي
-- free/center. ترتيب التطبيق بعد 0086.
-- ⚠️ غير مطبّقة على الإنتاج — التطبيق عند تجميد فيز 2 + بوابة QA فقط.
-- ⚠️ الإيراد الشهري null بعقد الأسعار (0058) حتى تُحسم الأسعار وتوجد
--    مدفوعات اشتراكات مسجلة — لا رقم مخترع في اللوحة أبداً.
-- ============================================================================
