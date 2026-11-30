begin;

-- ============================================================================
-- 0101 — إزالة المفتاحين القصيرين 'assistant' / 'team' من قوائم مفاتيح
-- الفيتشرز (قرار مدير #186 — محاذاة مع العميل فقط، صفر تغيير سلوك).
--
-- المشكلة: 0100 كرّر المفتاحين القصيرين جنب الطويلين 'ai_assistant' /
-- 'team_accounts' في 7 أماكن، بينما العميل (PAGE_FEATURE_KEYS في
-- src/features/platform-admin/plans.ts — و src/lib/features/registry.ts)
-- يعرف الـ25 مفتاحاً الطويلة فقط (مفاتيح الصفحات؛ والقوائم تحمل معها
-- 7 مفاتيح نظام — فالحالات بعد الإصلاح 32 مفتاحاً). النتيجة: حالات
-- منبعثة بمفاتيح ميتة لا يقرأها أحد.
--
-- الإصلاح (بلا تعديل 0100): حذف المفتاحين من القوائم السبعة —
-- (1) قيد feature_states، (2–3) قيدا account_overrides v5 ← v6،
-- (4–7) دوال set_plan_features / set_feature_state /
-- validate_role_template_entitlements / effective_entitlements
-- (أجسام الدوال منقولة حرفياً من 0100 عدا المفتاحين).
--
-- البيانات: صفوف feature_states / account_overrides بالمفاتيح القصيرة
-- غير مقروءة أصلاً (العميل لا يكتبها أبداً — الديمو: صفر صف) فتُحذف
-- قبل القيود الجديدة حتى لا يكسر القيد على أي قاعدة طبّقت 0100.
-- plans.features (jsonb بلا قيد) تُترك كما هي — المفاتيح الميتة فيها
-- بلا أثر.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1) حذف صفوف المفاتيح القصيرة من feature_states (قبل القيد الجديد)
-- ---------------------------------------------------------------------------
delete from public.feature_states where feature_key in ('assistant', 'team');

-- ---------------------------------------------------------------------------
-- 2) قيد مفاتيح feature_states — إسقاط بالتعريف (نمط 0100 §3 حرفياً:
--    'assistant' بلفظها المستقل لا تطابق 'ai_assistant' — فاصلة الاقتباس
--    قبلها تميّزها) ثم إعادة بالقائمة المصححة (32 مفتاحاً)
-- ---------------------------------------------------------------------------
do $$
declare
  r record;
begin
  for r in
    select conname
      from pg_constraint
     where conrelid = 'public.feature_states'::regclass
       and contype = 'c'
       and pg_get_constraintdef(oid) like '%''assistant''::text%'
  loop
    execute format('alter table public.feature_states drop constraint %I', r.conname);
  end loop;
end $$;

alter table public.feature_states
  add constraint feature_states_feature_key_check
  check (feature_key in (
                  'whatsapp_auto', 'ai_assistant', 'team_accounts',
                  'online_payments', 'personal_page',
                  'verification_required',
                  'verification_channel_email', 'verification_channel_whatsapp',
                  'verification_channel_sms',
                  'confirmation_required',
                  'home', 'attendance', 'students', 'groups', 'schedule',
                  'homework', 'grades', 'invoices', 'money', 'analytics',
                  'at_risk', 'activity_log', 'portal_links',
                  'notifications', 'announcements', 'booking_page', 'export',
                  'backup', 'feedback', 'support', 'multi_centre',
                  'whatsapp_settings'));

-- ---------------------------------------------------------------------------
-- 3) حذف صفوف التجاوزات بالمفاتيح القصيرة من account_overrides (قبل v6)
-- ---------------------------------------------------------------------------
delete from public.account_overrides where key in ('assistant', 'team');

-- ---------------------------------------------------------------------------
-- 4) قيود مفاتيح account_overrides v5 ← v6 (نفس نص v5 حرفياً عدا
--    المفتاحين؛ قيد القيمة v5 لا يُمس — لا يحوي مفاتيح فيتشرز)
-- ---------------------------------------------------------------------------
alter table public.account_overrides
  drop constraint if exists account_overrides_key_check_v5;

alter table public.account_overrides
  add constraint account_overrides_key_check_v6
  check (key in (
    'whatsapp_auto', 'ai_assistant', 'team_accounts',
    'online_payments', 'personal_page',
    'verification_required',
    'verification_channel_email', 'verification_channel_whatsapp',
    'verification_channel_sms',
    'confirmation_required',
    'home', 'attendance', 'students', 'groups', 'schedule',
    'homework', 'grades', 'invoices', 'money', 'analytics',
    'at_risk', 'activity_log', 'portal_links',
    'notifications', 'announcements', 'booking_page', 'export',
    'backup', 'feedback', 'support', 'multi_centre',
    'whatsapp_settings',
    'max_students', 'max_messages_month', 'max_storage_mb',
    'max_team_members', 'max_ai_messages_month',
    'confirmation_channel'));  -- مفتاح فرع الإعدادات (kind='setting') — باقٍ من v5: القائمة 38 = 40 − القصيرين

alter table public.account_overrides
  drop constraint if exists account_overrides_kind_key_check_v5;

alter table public.account_overrides
  add constraint account_overrides_kind_key_check_v6
  check ((kind = 'feature' and key in (
            'whatsapp_auto', 'ai_assistant', 'team_accounts',
            'online_payments', 'personal_page',
            'verification_required',
            'verification_channel_email', 'verification_channel_whatsapp',
            'verification_channel_sms',
            'confirmation_required',
            'home', 'attendance', 'students', 'groups', 'schedule',
            'homework', 'grades', 'invoices', 'money', 'analytics',
            'at_risk', 'activity_log', 'portal_links',
            'notifications', 'announcements', 'booking_page', 'export',
            'backup', 'feedback', 'support', 'multi_centre',
            'whatsapp_settings'))
      or (kind = 'limit' and key in (
            'max_students', 'max_messages_month', 'max_storage_mb',
            'max_team_members', 'max_ai_messages_month'))
      or (kind = 'setting' and key in ('confirmation_channel')));

-- ---------------------------------------------------------------------------
-- 5) الدوال الأربع بالقوائم المصححة (أجسام 0100 حرفياً عدا المفتاحين)
-- ---------------------------------------------------------------------------
create or replace function public.set_plan_features(
  p_plan_slug text,
  p_features jsonb,
  p_reason text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_old jsonb;
  v_key text;
  v_val jsonb;
begin
  if not public.is_platform_admin() then
    raise exception 'not authorized';
  end if;

  if p_reason is null or char_length(btrim(p_reason)) = 0 then
    raise exception 'plan features reason is required';
  end if;

  -- التحقق من الشكل خادمياً: كائن، مفاتيح معروفة فقط، وقيم حالات
  -- ثلاثية نصية فقط — لا خريطة مشوّهة تصل للجدول أبداً.
  if p_features is null or jsonb_typeof(p_features) <> 'object' then
    raise exception 'invalid plan features: object expected';
  end if;
  for v_key, v_val in select key, value from jsonb_each(p_features) loop
    if v_key not in (
      'whatsapp_auto', 'ai_assistant', 'team_accounts',
      'online_payments', 'personal_page',
      'verification_required',
      'verification_channel_email', 'verification_channel_whatsapp',
      'verification_channel_sms',
      'confirmation_required',
      'home', 'attendance', 'students', 'groups', 'schedule',
      'homework', 'grades', 'invoices', 'money', 'analytics',
      'at_risk', 'activity_log', 'portal_links',
      'notifications', 'announcements', 'booking_page', 'export',
      'backup', 'feedback', 'support', 'multi_centre',
      'whatsapp_settings') then
      raise exception 'invalid plan features: unknown feature %', v_key;
    end if;
    if jsonb_typeof(v_val) <> 'string'
       or (v_val #>> '{}') not in ('working', 'plan_locked', 'hidden') then
      raise exception 'invalid plan features: feature % needs a state (working|plan_locked|hidden)', v_key;
    end if;
  end loop;

  select features into v_old from public.plans where slug = p_plan_slug;
  if not found then
    raise exception 'plan not found';
  end if;

  update public.plans set features = p_features where slug = p_plan_slug;

  insert into public.platform_audit_log
    (admin_user_id, action, target_teacher_id, details)
  values (auth.uid(), 'plan_features_set', null,
          jsonb_build_object('plan_slug', p_plan_slug,
                             'features', p_features,
                             'previous', v_old,
                             'reason', p_reason));

  return p_features;
end $$;

revoke execute on function public.set_plan_features(text, jsonb, text) from public, anon;
grant execute on function public.set_plan_features(text, jsonb, text) to authenticated;

create or replace function public.set_feature_state(
  p_feature_key text,
  p_state text,
  p_reason text
)
returns text
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if not public.is_platform_admin() then
    raise exception 'not authorized';
  end if;

  if p_reason is null or char_length(btrim(p_reason)) = 0 then
    raise exception 'feature state reason is required';
  end if;

  if p_feature_key not in (
    'whatsapp_auto', 'ai_assistant', 'team_accounts',
    'online_payments', 'personal_page',
    'verification_required',
    'verification_channel_email', 'verification_channel_whatsapp',
    'verification_channel_sms',
    'confirmation_required',
    'home', 'attendance', 'students', 'groups', 'schedule',
    'homework', 'grades', 'invoices', 'money', 'analytics',
    'at_risk', 'activity_log', 'portal_links',
    'notifications', 'announcements', 'booking_page', 'export',
    'backup', 'feedback', 'support', 'multi_centre',
    'whatsapp_settings') then
    raise exception 'invalid feature state: unknown feature %', p_feature_key;
  end if;

  if p_state not in ('working', 'plan_locked', 'hidden') then
    raise exception 'invalid feature state: state needs working|plan_locked|hidden';
  end if;

  if p_state = 'working' then
    -- الرجوع للافتراضي = حذف الصف؛ غياب الصف هو تمثيل working الوحيد.
    delete from public.feature_states where feature_key = p_feature_key;
  else
    insert into public.feature_states
      (feature_key, state, reason, updated_by, updated_at)
    values (p_feature_key, p_state, p_reason, auth.uid(), now())
    on conflict (feature_key) do update
      set state = excluded.state,
          reason = excluded.reason,
          updated_by = excluded.updated_by,
          updated_at = excluded.updated_at;
  end if;

  insert into public.platform_audit_log
    (admin_user_id, action, target_teacher_id, details)
  values (auth.uid(), 'feature_state_set', null,
          jsonb_build_object('feature_key', p_feature_key,
                             'state', p_state,
                             'reason', p_reason));

  return p_state;
end $$;

revoke execute on function public.set_feature_state(text, text, text) from public, anon;
grant execute on function public.set_feature_state(text, text, text) to authenticated;

create or replace function public.validate_role_template_entitlements(
  p_entitlements jsonb
)
returns void
language plpgsql
stable
set search_path = public, extensions
as $$
declare
  v_top text;
  v_key text;
  v_val jsonb;
  v_count int := 0;
begin
  if p_entitlements is null or jsonb_typeof(p_entitlements) <> 'object' then
    raise exception 'invalid template entitlements: object expected';
  end if;

  -- المستوى الأعلى: features/limits/settings فقط.
  for v_top in select jsonb_object_keys(p_entitlements) loop
    if v_top not in ('features', 'limits', 'settings') then
      raise exception 'invalid template entitlements: unknown section %', v_top;
    end if;
  end loop;

  -- الخصائص: مفاتيح معروفة (قائمة 0100 الكاملة) وقيم بوليان.
  if p_entitlements ? 'features' then
    if jsonb_typeof(p_entitlements -> 'features') <> 'object' then
      raise exception 'invalid template entitlements: features must be an object';
    end if;
    for v_key, v_val in
      select key, value from jsonb_each(p_entitlements -> 'features')
    loop
      if v_key not in (
        'whatsapp_auto', 'ai_assistant', 'team_accounts',
        'online_payments', 'personal_page',
        'verification_required',
        'verification_channel_email', 'verification_channel_whatsapp',
        'verification_channel_sms',
        'confirmation_required',
        'home', 'attendance', 'students', 'groups', 'schedule',
        'homework', 'grades', 'invoices', 'money', 'analytics',
        'at_risk', 'activity_log', 'portal_links',
        'notifications', 'announcements', 'booking_page', 'export',
        'backup', 'feedback', 'support', 'multi_centre',
        'whatsapp_settings') then
        raise exception 'invalid template entitlements: unknown feature %', v_key;
      end if;
      if jsonb_typeof(v_val) <> 'boolean' then
        raise exception 'invalid template entitlements: feature % needs a boolean', v_key;
      end if;
      v_count := v_count + 1;
    end loop;
  end if;

  -- الحدود: مفاتيح معروفة وقيم صحيحة ≥ 0 أو null.
  if p_entitlements ? 'limits' then
    if jsonb_typeof(p_entitlements -> 'limits') <> 'object' then
      raise exception 'invalid template entitlements: limits must be an object';
    end if;
    for v_key, v_val in
      select key, value from jsonb_each(p_entitlements -> 'limits')
    loop
      if v_key not in (
        'max_students', 'max_messages_month', 'max_storage_mb',
        'max_team_members', 'max_ai_messages_month') then
        raise exception 'invalid template entitlements: unknown limit %', v_key;
      end if;
      if jsonb_typeof(v_val) <> 'null'
         and not (jsonb_typeof(v_val) = 'number'
                  and (v_val::text)::numeric >= 0
                  and (v_val::text)::numeric
                      = floor((v_val::text)::numeric)) then
        raise exception 'invalid template entitlements: limit % needs an integer >= 0 or null', v_key;
      end if;
      v_count := v_count + 1;
    end loop;
  end if;

  -- الإعدادات: confirmation_channel وحده، بقيمة من ثلاث.
  if p_entitlements ? 'settings' then
    if jsonb_typeof(p_entitlements -> 'settings') <> 'object' then
      raise exception 'invalid template entitlements: settings must be an object';
    end if;
    for v_key, v_val in
      select key, value from jsonb_each(p_entitlements -> 'settings')
    loop
      if v_key <> 'confirmation_channel' then
        raise exception 'invalid template entitlements: unknown setting %', v_key;
      end if;
      if jsonb_typeof(v_val) <> 'string'
         or (v_val #>> '{}') not in ('mobile', 'whatsapp', 'email') then
        raise exception 'invalid template entitlements: setting confirmation_channel needs mobile, whatsapp or email';
      end if;
      v_count := v_count + 1;
    end loop;
  end if;

  -- قالب بلا أي إدخال بلا معنى — يُرفض صراحة بدل قالب فارغ صامت.
  if v_count = 0 then
    raise exception 'invalid template entitlements: at least one entry is required';
  end if;
end $$;

revoke execute on function public.validate_role_template_entitlements(jsonb) from public, anon, authenticated;

create or replace function public.effective_entitlements(p_teacher_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, extensions
as $$
declare
  v_plan_slug text;
  v_status text;
  v_trial_ends timestamptz;
  v_limits jsonb;
  v_plan_features jsonb := '{}'::jsonb;
  v_features jsonb := '{}'::jsonb;
  v_settings jsonb := '{}'::jsonb;
  v_applied jsonb := '[]'::jsonb;
  v_feature_overrides jsonb := '{}'::jsonb;
  v_states jsonb := '{}'::jsonb;
  v_unlock jsonb := '{}'::jsonb;
  v_row record;
  v_key text;
  v_global text;
  v_state text;
  v_unlock_slug text;
begin
  -- الحارس يعمل أيضاً عند غياب الجلسة: بلا auth.uid() يرفض الكل.
  if not (public.is_teacher_owner(p_teacher_id)
          or public.is_platform_admin()) then
    raise exception 'not authorized';
  end if;

  -- نقطة البداية: اشتراك الحساب وباقة حدوده وافتراضيات فيتشرزها.
  select s.plan_slug, s.status, s.trial_ends_at, p.limits, p.features
    into v_plan_slug, v_status, v_trial_ends, v_limits, v_plan_features
    from public.subscriptions s
    join public.plans p on p.slug = s.plan_slug
   where s.teacher_id = p_teacher_id;

  if not found then
    return null;
  end if;

  v_plan_features := coalesce(v_plan_features, '{}'::jsonb);

  -- بذرة خريطة features البوليانية من افتراضيات الخطة: working ← true
  -- و plan_locked/hidden ← false؛ المفتاح الغائب من الخطة يبقى غائباً
  -- من الخريطة كما كان قبل 0100 (مستهلكو البوليان لا يتغير سلوكهم).
  -- القيم المشوّهة (غير نصية/خارج الثلاث) تُتجاهل بلا كسر.
  for v_row in select key, value from jsonb_each(v_plan_features) loop
    if jsonb_typeof(v_row.value) = 'string' then
      if (v_row.value #>> '{}') = 'working' then
        v_features := jsonb_set(v_features, array[v_row.key], 'true'::jsonb);
      elsif (v_row.value #>> '{}') in ('plan_locked', 'hidden') then
        v_features := jsonb_set(v_features, array[v_row.key], 'false'::jsonb);
      end if;
    end if;
  end loop;

  -- التجاوزات النشطة فقط: بلا انتهاء، أو انتهاؤها في المستقبل.
  -- المنتهية تاريخ صامت: لا أثر لها هنا إطلاقاً.
  for v_row in
    select kind, key, value
      from public.account_overrides
     where teacher_id = p_teacher_id
       and (expires_at is null or expires_at > now())
     order by created_at asc
  loop
    if v_row.kind = 'limit' then
      -- ملاحظة: jsonb_set بقيمة SQL NULL تحذف المفتاح بدل تعيينه —
      -- فالحد «بلا حد» يُكتب JSON null صريحاً ('null'::jsonb).
      v_limits := jsonb_set(v_limits, array[v_row.key],
                            coalesce(v_row.value, 'null'::jsonb));
    elsif v_row.kind = 'setting' then
      v_settings := jsonb_set(v_settings, array[v_row.key], v_row.value);
    else
      v_features := jsonb_set(v_features, array[v_row.key], v_row.value);
      -- نسخة التجاوزات وحدها لطبقة الاستثناء في حسم الحالات أدناه.
      v_feature_overrides := jsonb_set(v_feature_overrides,
                                       array[v_row.key], v_row.value);
    end if;
    v_applied := v_applied || jsonb_build_array(v_row.kind || ':' || v_row.key);
  end loop;

  -- حسم الحالات لكل مفتاح معروف — الترتيب: عالمي ← استثناء ← خطة ←
  -- افتراضي السجل (working). الإخفاء عرض فقط: لا أثر له هنا على أي
  -- حقل آخر في الحمولة (الحدود والخصائص تُحسب كما هي دائماً).
  for v_key in
    select unnest(array[
      'whatsapp_auto', 'ai_assistant', 'team_accounts',
      'online_payments', 'personal_page',
      'verification_required',
      'verification_channel_email', 'verification_channel_whatsapp',
      'verification_channel_sms',
      'confirmation_required',
      'home', 'attendance', 'students', 'groups', 'schedule',
      'homework', 'grades', 'invoices', 'money', 'analytics',
      'at_risk', 'activity_log', 'portal_links',
      'notifications', 'announcements', 'booking_page', 'export',
      'backup', 'feedback', 'support', 'multi_centre',
      'whatsapp_settings'])
  loop
    v_state := null;
    v_global := null;

    -- (1) الطبقة العالمية: أي حالة مخزّنة غير working تحسم للكل.
    select state into v_global
      from public.feature_states
     where feature_key = v_key;
    if found and v_global in ('plan_locked', 'hidden') then
      v_state := v_global;
    end if;

    -- (2) الاستثناء الفردي النشط: true ← working؛ false ← plan_locked.
    if v_state is null and (v_feature_overrides ? v_key) then
      v_state := case when v_feature_overrides -> v_key = 'true'::jsonb
                      then 'working' else 'plan_locked' end;
    end if;

    -- (3) حالة الخطة كما هي مخزّنة (قيمة مشوّهة تُتجاهل).
    if v_state is null
       and (v_plan_features ? v_key)
       and jsonb_typeof(v_plan_features -> v_key) = 'string'
       and (v_plan_features ->> v_key) in ('working', 'plan_locked', 'hidden') then
      v_state := v_plan_features ->> v_key;
    end if;

    -- (4) افتراضي السجل.
    if v_state is null then
      v_state := 'working';
    end if;

    v_states := jsonb_set(v_states, array[v_key], to_jsonb(v_state));

    -- للمقفولة بخطة: أرخص خطة نشطة (بترتيب العرض) تفتحها working —
    -- لتسمية باقة الترقية في صفحة القفل بلا RPC إضافي.
    if v_state = 'plan_locked' then
      v_unlock_slug := null;
      select slug into v_unlock_slug
        from public.plans
       where is_active
         and (features ->> v_key) = 'working'
       order by sort_order asc
       limit 1;
      if found and v_unlock_slug is not null then
        v_unlock := jsonb_set(v_unlock, array[v_key], to_jsonb(v_unlock_slug));
      end if;
    end if;
  end loop;

  return jsonb_build_object(
    'teacher_id', p_teacher_id,
    'plan_slug', v_plan_slug,
    'status', v_status,
    'trial_ends_at', v_trial_ends,
    'limits', v_limits,
    'features', v_features,
    'settings', v_settings,
    'overrides_applied', v_applied,
    'states', v_states,
    'unlock_plans', v_unlock
  );
end $$;

revoke execute on function public.effective_entitlements(uuid) from public, anon;
grant execute on function public.effective_entitlements(uuid) to authenticated;

commit;

-- ============================================================================
-- نهاية 0101 — محاذاة مفاتيح الفيتشرز مع العميل (32 مفتاحاً) |
-- قيود: feature_states + account_overrides v6 | دوال: set_plan_features /
-- set_feature_state / validate_role_template_entitlements /
-- effective_entitlements (بلا تغيير سلوك — الحالات المنبعثة هي
-- الـ32 مفتاحاً بالظبط).
-- ترتيب التطبيق بعد 0100.
-- ============================================================================
