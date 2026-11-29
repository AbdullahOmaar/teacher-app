-- ============================================================================
-- 0097 — مؤشرات المنصة: حساب بمسح واحد + كاش خادمي 5 دقائق (P-12 من خطة
-- الأداء):
-- ‏platform_indicators ‏(0061) كانت تحسب 9 عدّات بـ9 مسحات منفصلة في كل
-- نداء، وplatform_overview ‏(0055) تعيد 3 منها بمسحاتها الخاصة — ولوحة
-- الأدمن تستدعي الاثنين معاً في كل فتح (فتحة /admin الباردة قاسها المالك
-- ≈27ث هيكل/32ث كاملة على مسار الشبكة البطيء، وكل مسح زائد يضاعفها).
--
-- ما يتغير:
-- • ‏platform_indicators_compute() ‏(خاصة — تنفيذها ملغي عن كل الأدوار):
--   نفس الحمولة حرفياً بثلاثة مسحات فقط: المدرسون بمسح واحد مع ‏FILTER
--   (إجمالي/مفعّل/7 أيام/30 يوماً)، والاشتراكات بمسح واحد مع ‏FILTER
--   للباقات الأربع، والطلاب بعدّ واحد.
-- • جدول كاش ‏platform_indicators_cache (صف واحد): ‏RLS مفعّل بلا أي
--   سياسة — تجميع منصة عام لا بيانات مدرّس، ولا يُقرأ إلا عبر الدوال
--   الحارسة أدناه.
-- • ‏platform_indicators(): الحارس كما هو أولاً ('not authorized')، ثم
--   كاش أعذب من 10 دقائق يُرجَع كما هو + مفتاح ‏computed_at (العميل
--   يتجاهل المفاتيح الزائدة — ‏parsePlatformIndicators يقرأ مفاتيحه
--   المسماة فقط)؛ وإلا حساب حي + تحديث الكاش في نفس النداء (شفاء ذاتي
--   حتى لو غابت الجدولة).
-- • ‏refresh_platform_indicators() ‏(خاصة): إعادة حساب + ‏upsert —
--   تُجدول ‏pg_cron كل 5 دقائق فتبقى الفتحات كلها قراءات كاش.
-- • ‏platform_overview(): نفس حارسها ورسالتها ('platform admin only')
--   ونفس مخرجاتها الثلاثية — لكنها تُسقَط الآن من حمولة المؤشرات
--   المخزّنة بدل 3 مسحات خاصة، فلا يتباعد الرقمان أبداً.
--
-- ملحوظة صدق نطاق: الحجم الحالي صغير (قياس الديمو: النداء الحي القديم
-- ‏0.51ms) — قيمة هذا الـPR بنيوية: الحساب الغالي يحدث مرة كل 5 دقائق
-- على مستوى المنصة كلها مهما كبرت الجداول، وفتحة الأدمن تقرأ كاشاً.
--
-- Rollback: إعادة تطبيق تعريفي 0061 ‏(platform_indicators) و0055
-- ‏(platform_overview) كما هما + إلغاء الجدولة + drop للجدول والدالتين
-- المساعدتين.
-- ============================================================================

create table public.platform_indicators_cache (
  id boolean primary key default true check (id),
  payload jsonb not null,
  computed_at timestamptz not null
);

alter table public.platform_indicators_cache enable row level security;
-- بلا سياسات عمداً: لا وصول عميل مباشر إطلاقاً — القراءة عبر
-- platform_indicators/platform_overview الحارستين فقط.

create or replace function public.platform_indicators_compute()
returns jsonb
language sql
stable
security definer
set search_path = public, extensions
as $$
  select jsonb_build_object(
    'teachers_total', t.total,
    'teachers_activated', t.activated,
    'teachers_new_7d', t.new_7d,
    'teachers_new_30d', t.new_30d,
    'students_total', s.total,
    'subscriptions_by_plan', jsonb_build_object(
      'trial', sub.trial,
      'basic', sub.basic,
      'pro', sub.pro,
      'pilot', sub.pilot
    ),
    -- ⛔ null عمداً كما في 0061: لا أسعار معتمدة (قرار مالك م1).
    'expected_revenue', 'null'::jsonb
  )
  from (
    select count(*)::int as total,
           count(*) filter (where account_activated)::int as activated,
           count(*) filter (where created_at >= now() - interval '7 days')::int as new_7d,
           count(*) filter (where created_at >= now() - interval '30 days')::int as new_30d
      from public.teachers
  ) t,
  (
    select count(*)::int as total from public.students
  ) s,
  (
    select count(*) filter (where plan_slug = 'trial')::int as trial,
           count(*) filter (where plan_slug = 'basic')::int as basic,
           count(*) filter (where plan_slug = 'pro')::int as pro,
           count(*) filter (where plan_slug = 'pilot')::int as pilot
      from public.subscriptions
  ) sub;
$$;

revoke execute on function public.platform_indicators_compute()
  from public, anon, authenticated;

create or replace function public.refresh_platform_indicators()
returns void
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  insert into public.platform_indicators_cache (id, payload, computed_at)
  values (true, public.platform_indicators_compute(), now())
  on conflict (id) do update
    set payload = excluded.payload,
        computed_at = excluded.computed_at;
end $$;

revoke execute on function public.refresh_platform_indicators()
  from public, anon, authenticated;

create or replace function public.platform_indicators()
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_payload jsonb;
  v_computed_at timestamptz;
begin
  if not public.is_platform_admin() then
    raise exception 'not authorized';
  end if;

  select c.payload, c.computed_at
    into v_payload, v_computed_at
    from public.platform_indicators_cache c
   where c.id = true;

  if v_payload is null or v_computed_at < now() - interval '10 minutes' then
    perform public.refresh_platform_indicators();
    select c.payload, c.computed_at
      into v_payload, v_computed_at
      from public.platform_indicators_cache c
     where c.id = true;
  end if;

  return v_payload || jsonb_build_object('computed_at', v_computed_at);
end $$;

revoke execute on function public.platform_indicators() from public, anon;
grant execute on function public.platform_indicators() to authenticated;

create or replace function public.platform_overview()
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_ind jsonb;
begin
  -- الحارس يعمل أيضاً عند غياب الجلسة: is_platform_admin() ترجع false
  -- بلا auth.uid() فيُرفض الزائر والمدرس على السواء.
  if not public.is_platform_admin() then
    raise exception 'platform admin only';
  end if;

  v_ind := public.platform_indicators();

  return jsonb_build_object(
    'teachers_total', v_ind -> 'teachers_total',
    'teachers_activated', v_ind -> 'teachers_activated',
    'students_total', v_ind -> 'students_total'
  );
end $$;

revoke execute on function public.platform_overview() from public, anon;
grant execute on function public.platform_overview() to authenticated;

select cron.schedule(
  'platform-indicators-refresh',
  '*/5 * * * *',
  $$select public.refresh_platform_indicators()$$
);
