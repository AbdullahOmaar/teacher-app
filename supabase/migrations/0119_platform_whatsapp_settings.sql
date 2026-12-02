-- ============================================================================
-- 0119 — قسم واتساب المنصة في لوحة الأدمن: طبقة الإدارة (مهمة 17 —
-- فجوة الجرد ❌ #4، 2026-12-02؛ التصميم من خطة أدمن المنصة
-- 2026-11-26 §قسم إعدادات واتساب: التسجيل الأول لأي رقم عند Meta،
-- وكل الإدارة اليومية من لوحتنا).
--
-- الأساس القائم لا يُعاد بناؤه (تدقيق قبل البناء):
-- • ‏0026: ‏teacher_whatsapp_config — أصول Meta الخاصة بكل مدرّس
--   (رقمه هو) ومفتاح تفعيله الذاتي، يديرها المدرّس نفسه بسياسة مالك.
--   ليست حوكمة منصة: لا يصح أن تحمل أعمدة أدمن (المالك كان سيعدّل
--   سقفه بنفسه) — لذلك إعدادات المنصة هنا في جدولين مستقلين.
-- • ‏0073: ‏auto_send_enabled/auto_send_daily_quota لكل سنتر (opt-in
--   المدرّس وحصته اليومية الذاتية) + مفتاح قتل المنصة
--   platform_settings.whatsapp_auto_send_enabled = false.
-- • ‏0062/0094: عدّاد الاستهلاك المرجعي usage_counters بالمفتاح
--   messages_month (+ رجوع حي لسجل whatsapp_message_log) — قراءة
--   الاستهلاك هنا منه حصراً؛ لا نظام عدّ ثانٍ.
-- • ‏0059: ‏effective_entitlements — حد الرسائل الشهري للباقة
--   (max_messages_month) الذي يقف السقف الإداري فوقه.
--
-- ما تبنيه هذه المهاجرة:
-- ١) ‏platform_whatsapp_settings: صف وحيد (id = 1) لرقم المنصة
--    النشط: رقم العرض + معرّف رقم الهاتف عند Meta + معرّف WABA +
--    علم تفعيل قناة المنصة. **مراجع عرض فقط — لا سرّ إطلاقاً**:
--    لا توكن هنا أبداً (التوكنات تعيش في Vault عند أصحابها، 0026).
--    الصف يُزرع فارغاً: لا رقم مخترع — «مسجّل» تعني phone_number_id
--    غير خالٍ، ويسجّله الأدمن بعد إتمام تسجيل Meta.
-- ٢) ‏platform_whatsapp_centre_settings: حوكمة المنصة لكل سنتر —
--    مفتاح قناة (افتراضي مفعّل: غياب الصف = الإعداد الافتراضي) +
--    سقف شهري إداري (عدد رسائل، null = بلا سقف إداري فوق الباقة).
-- ٣) ثلاث دوال أدمن (حارس is_platform_admin صريح يعمل أيضاً عند
--    غياب الجلسة): overview للقراءة المجمعة (الإعدادات + كل سنتر
--    باستهلاكه وحدوده)، وset_number وset_centre للكتابة الموثّقة —
--    كل كتابة تكتب سطرها في platform_audit_log عبر log_platform_audit
--    (0066) في نفس المعاملة، فلا فعل بلا أثر.
--
-- ⛔ بوابة ق4 تبقى مغلقة: لا إرسال حي يُبنى أو يُفعَّل هنا — علم
-- التفعيل ومفتاح القتل القائم (0073) يبقيان كما هما، والدوال هنا
-- إدارة وتجهيز وعدّ فقط. قلب أي مفتاح إرسال قرار تشغيل لاحق.
--
-- ⛔ قاعدة تجميد الفيز (أمر مالك 2026-11-25): مهاجرة كود فقط — لا
-- تُطبَّق على قاعدة الإنتاج إلا عند تجميد فيز 2 + بوابة QA. العميل
-- يتحمّل غياب دوالها (القسم يعرض «قريباً» مصممة) حتى البوابة؛ قسم
-- authz الحي الخاص بها في scripts/authz_tests.py يتخطى نفسه
-- بتوثيق صريح ما دامت غائبة.
-- ترتيب التطبيق: بعد 0055 (is_platform_admin) و0059
-- (effective_entitlements) و0066 (log_platform_audit) و0073
-- (مفتاح القتل) و0094 (العدّادات المخزّنة).
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) إعدادات واتساب المنصة — صف وحيد، مراجع عرض فقط (لا أسرار)
-- ---------------------------------------------------------------------------
create table public.platform_whatsapp_settings (
  id              integer primary key default 1 check (id = 1),
  display_number  text,
  phone_number_id text,
  waba_id         text,
  channel_enabled boolean not null default false,
  updated_by      uuid references auth.users (id) on delete set null,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now()
);

-- الزرع الفارغ: لا رقم مسجّلاً حتى يسجّله الأدمن بعد تسجيل Meta.
insert into public.platform_whatsapp_settings (id) values (1)
on conflict (id) do nothing;

alter table public.platform_whatsapp_settings enable row level security;

-- القراءة لأدمن المنصة فقط — لا سياسات كتابة للعميل إطلاقاً:
-- الكتابة عبر دوال الأدمن الموثّقة أدناه حصراً.
create policy platform_whatsapp_settings_admin_select
  on public.platform_whatsapp_settings
  for select using (public.is_platform_admin());

revoke all on public.platform_whatsapp_settings from public, anon, authenticated;
grant select on public.platform_whatsapp_settings to authenticated;
grant all on public.platform_whatsapp_settings to service_role;

create trigger platform_whatsapp_settings_updated_trg
  before update on public.platform_whatsapp_settings
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- 2) حوكمة واتساب المنصة لكل سنتر — مفتاح قناة + سقف شهري إداري
--    (غياب الصف = الافتراضي: قناة مفعّلة وبلا سقف إداري)
-- ---------------------------------------------------------------------------
create table public.platform_whatsapp_centre_settings (
  teacher_id      uuid primary key references public.teachers (id) on delete cascade,
  channel_enabled boolean not null default true,
  monthly_cap     integer check (monthly_cap is null or monthly_cap > 0),
  updated_by      uuid references auth.users (id) on delete set null,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now()
);

alter table public.platform_whatsapp_centre_settings enable row level security;

create policy platform_whatsapp_centre_settings_admin_select
  on public.platform_whatsapp_centre_settings
  for select using (public.is_platform_admin());

revoke all on public.platform_whatsapp_centre_settings from public, anon, authenticated;
grant select on public.platform_whatsapp_centre_settings to authenticated;
grant all on public.platform_whatsapp_centre_settings to service_role;

create trigger platform_whatsapp_centre_settings_updated_trg
  before update on public.platform_whatsapp_centre_settings
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- 3) القراءة المجمعة للقسم: إعدادات المنصة + كل سنتر باستهلاكه
--    وحدوده — استدعاء واحد للوحة، بحارس أدمن صريح.
--    الاستهلاك من usage_counters (messages_month للشهر الحالي)
--    وبرجوع حي لسجل whatsapp_message_log عند غياب صف العدّاد —
--    نفس عقد 0094 حرفياً، فلا رقم صفري كاذب أبداً.
-- ---------------------------------------------------------------------------
create or replace function public.platform_whatsapp_overview()
returns jsonb
language plpgsql
stable
security definer
set search_path = public, extensions
as $$
declare
  v_settings public.platform_whatsapp_settings;
  v_period date := date_trunc('month', now())::date;
  v_centres jsonb;
begin
  if not public.is_platform_admin() then
    raise exception 'not authorized';
  end if;

  select * into v_settings
  from public.platform_whatsapp_settings where id = 1;

  select coalesce(jsonb_agg(row order by row.display_name), '[]'::jsonb)
    into v_centres
    from (
      select
        t.id as teacher_id,
        t.display_name,
        t.handle,
        coalesce(cs.channel_enabled, true) as channel_enabled,
        cs.monthly_cap,
        (public.effective_entitlements(t.id) -> 'limits'
           ->> 'max_messages_month')::integer as plan_messages_limit,
        coalesce(uc.value,
          (select count(*) from public.whatsapp_message_log l
            where l.teacher_id = t.id
              and l.created_at >= v_period)) as messages_used,
        (wc.phone_number_id is not null and wc.phone_number_id <> '')
          as own_number_configured,
        coalesce(wc.enabled, false) as own_channel_enabled
      from public.teachers t
      left join public.platform_whatsapp_centre_settings cs
        on cs.teacher_id = t.id
      left join public.usage_counters uc
        on uc.teacher_id = t.id
       and uc.period_month = v_period
       and uc.counter_key = 'messages_month'
      left join public.teacher_whatsapp_config wc
        on wc.teacher_id = t.id
    ) row;

  return jsonb_build_object(
    'settings', jsonb_build_object(
      'registered', v_settings.phone_number_id is not null,
      'display_number', v_settings.display_number,
      'phone_number_id', v_settings.phone_number_id,
      'waba_id', v_settings.waba_id,
      'channel_enabled', coalesce(v_settings.channel_enabled, false),
      -- مفتاح قتل الإرسال الآلي (0073) — قراءة سياق فقط: يبقى قرار
      -- تشغيل (ق4) ولا تقلبه هذه الطبقة أبداً.
      'auto_send_enabled',
        coalesce((select s.value from public.platform_settings s
                   where s.key = 'whatsapp_auto_send_enabled'),
                 'false'::jsonb) = 'true'::jsonb,
      'updated_at', v_settings.updated_at
    ),
    'centres', v_centres
  );
end $$;

revoke execute on function public.platform_whatsapp_overview() from public, anon;
grant execute on function public.platform_whatsapp_overview() to authenticated;

-- ---------------------------------------------------------------------------
-- 4) تسجيل/تبديل رقم المنصة — فعل أدمن موثّق في نفس المعاملة.
--    الزوج (رقم العرض + معرّف Meta) يأتي معاً أو يُمسح معاً؛ وقناة
--    مفعّلة بلا رقم مسجّل تُرفض. الإفراغ الكامل = مسح الرقم.
-- ---------------------------------------------------------------------------
create or replace function public.platform_whatsapp_set_number(
  p_display_number text,
  p_phone_number_id text,
  p_waba_id text,
  p_channel_enabled boolean
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_display text := nullif(btrim(coalesce(p_display_number, '')), '');
  v_phone_id text := nullif(btrim(coalesce(p_phone_number_id, '')), '');
  v_waba text := nullif(btrim(coalesce(p_waba_id, '')), '');
  v_enabled boolean := coalesce(p_channel_enabled, false);
  v_prev public.platform_whatsapp_settings;
  v_row public.platform_whatsapp_settings;
begin
  if not public.is_platform_admin() then
    raise exception 'not authorized';
  end if;

  if (v_display is null) <> (v_phone_id is null) then
    raise exception 'whatsapp number requires both display number and phone number id';
  end if;

  if v_enabled and v_phone_id is null then
    raise exception 'whatsapp channel requires a registered number';
  end if;

  select * into v_prev
  from public.platform_whatsapp_settings where id = 1;

  insert into public.platform_whatsapp_settings
    (id, display_number, phone_number_id, waba_id, channel_enabled, updated_by)
  values (1, v_display, v_phone_id, v_waba, v_enabled, auth.uid())
  on conflict (id) do update
    set display_number = excluded.display_number,
        phone_number_id = excluded.phone_number_id,
        waba_id = excluded.waba_id,
        channel_enabled = excluded.channel_enabled,
        updated_by = excluded.updated_by
  returning * into v_row;

  perform public.log_platform_audit(
    'whatsapp_number_changed', null,
    jsonb_build_object(
      'previous', jsonb_build_object(
        'display_number', v_prev.display_number,
        'phone_number_id', v_prev.phone_number_id,
        'waba_id', v_prev.waba_id,
        'channel_enabled', coalesce(v_prev.channel_enabled, false)),
      'new', jsonb_build_object(
        'display_number', v_row.display_number,
        'phone_number_id', v_row.phone_number_id,
        'waba_id', v_row.waba_id,
        'channel_enabled', v_row.channel_enabled)));

  return jsonb_build_object(
    'registered', v_row.phone_number_id is not null,
    'display_number', v_row.display_number,
    'phone_number_id', v_row.phone_number_id,
    'waba_id', v_row.waba_id,
    'channel_enabled', v_row.channel_enabled,
    'updated_at', v_row.updated_at
  );
end $$;

revoke execute on function public.platform_whatsapp_set_number(text, text, text, boolean) from public, anon;
grant execute on function public.platform_whatsapp_set_number(text, text, text, boolean) to authenticated;

-- ---------------------------------------------------------------------------
-- 5) ضبط قناة/سقف سنتر — فعل أدمن موثّق في نفس المعاملة.
--    السقف null = بلا سقف إداري (يبقى حد الباقة وحده)؛ والسقف
--    الموجب حدّه الأقصى العقلي مليون رسالة شهرياً.
-- ---------------------------------------------------------------------------
create or replace function public.platform_whatsapp_set_centre(
  p_teacher_id uuid,
  p_channel_enabled boolean,
  p_monthly_cap integer
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_prev public.platform_whatsapp_centre_settings;
  v_row public.platform_whatsapp_centre_settings;
begin
  if not public.is_platform_admin() then
    raise exception 'not authorized';
  end if;

  if p_teacher_id is null
     or not exists (select 1 from public.teachers where id = p_teacher_id) then
    raise exception 'teacher not found';
  end if;

  if p_monthly_cap is not null
     and (p_monthly_cap < 1 or p_monthly_cap > 1000000) then
    raise exception 'invalid monthly cap';
  end if;

  select * into v_prev
  from public.platform_whatsapp_centre_settings
  where teacher_id = p_teacher_id;

  insert into public.platform_whatsapp_centre_settings
    (teacher_id, channel_enabled, monthly_cap, updated_by)
  values (p_teacher_id, coalesce(p_channel_enabled, true),
          p_monthly_cap, auth.uid())
  on conflict (teacher_id) do update
    set channel_enabled = excluded.channel_enabled,
        monthly_cap = excluded.monthly_cap,
        updated_by = excluded.updated_by
  returning * into v_row;

  perform public.log_platform_audit(
    'whatsapp_centre_settings_changed', p_teacher_id,
    jsonb_build_object(
      'previous', jsonb_build_object(
        'channel_enabled', coalesce(v_prev.channel_enabled, true),
        'monthly_cap', v_prev.monthly_cap),
      'new', jsonb_build_object(
        'channel_enabled', v_row.channel_enabled,
        'monthly_cap', v_row.monthly_cap)));

  return jsonb_build_object(
    'teacher_id', v_row.teacher_id,
    'channel_enabled', v_row.channel_enabled,
    'monthly_cap', v_row.monthly_cap
  );
end $$;

revoke execute on function public.platform_whatsapp_set_centre(uuid, boolean, integer) from public, anon;
grant execute on function public.platform_whatsapp_set_centre(uuid, boolean, integer) to authenticated;

commit;

-- ============================================================================
-- نهاية 0119 — جدولان جديدان (إعدادات رقم المنصة الوحيدة + حوكمة
-- لكل سنتر) و3 دوال أدمن: platform_whatsapp_overview /
-- platform_whatsapp_set_number / platform_whatsapp_set_centre.
-- لا أسرار في أي جدول (مراجع Meta للعرض فقط)، لا مسار إرسال جديد،
-- ومفتاح قتل الإرسال الآلي (0073) وقرار ق4 كما هما بلا مساس.
-- ============================================================================
