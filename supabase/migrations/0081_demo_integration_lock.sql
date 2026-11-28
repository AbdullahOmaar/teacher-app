-- ============================================================================
-- 0081 — قفل التكاملات على حساب الديمو المشترك (MR-D11 — دفعات تست زين،
-- الدور الخامس 2026-11-28)
-- ----------------------------------------------------------------------------
-- العيب: الدخول بحساب الديمو (demo@teacher-app.com — باسورد عامة مشتركة
-- عمداً) يصل لإعدادات التكاملات، وحقول توكن واتساب وphone IDs ومفاتيح
-- AI قابلة للكتابة والتغيير — أي أحد بالباسورد العامة يقدر يزرع توكنه
-- هو مكان توكن مدرس الديمو.
--
-- القفل خادمياً على أسطح الكتابة السرية فقط:
-- • teacher_whatsapp_config (phone_number_id / waba_id / التفعيل) —
--   مشغّل BEFORE INSERT/UPDATE/DELETE.
-- • set_teacher_whatsapp_token (كتابة التوكن إلى Vault) — حارس صريح.
-- • teacher_ai_keys + assistant_save/delete_provider_key — مشغّل + حارس.
-- القراءة لا تُمس إطلاقاً (بطاقتا الإعدادات تعرضان الحالة كما هي).
--
-- حدود موثقة:
-- • teacher_whatsapp_templates (قوالب رسائل غير سرية) خارج القفل
--   الخادمي — محتوى لا سرّ فيه، وحساب الديمو يعدّل محتوى كثيراً أصلاً؛
--   الواجهة تعطّل البطاقة كلها على الديمو، لكن الخادم لا يحجب القوالب.
-- • الإرسال (كود تجريبي/رسالة اختبار) استخدام لا كتابة — خارج النطاق.
-- • رقم الملف الشخصي (teachers.phone) خارج النطاق — الواجهة تعطّله
--   ضمن البطاقة، والخادم يسمح به كأي تعديل ملف عادي.
--
-- آلية التمييز: public.is_demo_teacher — مالك السنتر بريده
-- demo@teacher-app.com (نفس الثابت DEMO_EMAIL في العميل، ونفس نمط
-- فحص البريد في delete_my_teacher_account ‏0049). كتابات الخادم
-- نفسه (دوال Edge بالـ service role + عمليات الإدارة عبر Management
-- API) مستثناة من المشغّل: الخطر حساب الديمو عبر العميل لا الخادم،
-- وبدون الاستثناء تنكسر كتابة last_test_at من send-whatsapp-test
-- وتنظيف البذرة pilot_seed. كتابات الـ RPC نفسها يحرسها الحارس
-- الصريح داخل كل دالة (المشغّل وحده لا يكفي هناك لأن الدالة
-- security definer فتنفذ بسياق postgres).
--
-- التطبيق: تُطبَّق على قاعدة الديمو فوراً (العيب حي على الديمو)،
-- وتركب على البرودكشن بالترتيب عند بوابة التجميد كباقي المهاجرات.
-- التراجع: drop trigger ...؛ drop function ... (أنظر نهاية الملف).
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) هل هذا المدرّس هو حساب الديمو المشترك؟ (مالك السنتر بريده العام)
--    security definer لأنها تقرأ auth.users؛ لا تستخدم auth.uid() أصلاً
--    (المعرّف وسيط) فتعمل أيضاً عندما يكون auth.uid() غائباً.
-- ---------------------------------------------------------------------------
create or replace function public.is_demo_teacher(p_teacher_id uuid)
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from public.teachers t
    join auth.users u on u.id = t.owner_user_id
    where t.id = p_teacher_id
      and u.email = 'demo@teacher-app.com'
  ) $$;

revoke all on function public.is_demo_teacher(uuid) from public;
grant execute on function public.is_demo_teacher(uuid) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 2) مشغّل الرفض — SECURITY INVOKER عمداً (الافتراضي): current_user
--    هنا هو صاحب النداء الحقيقي (authenticated من REST)، فيميّز كتابات
--    العميل عن كتابات الخادم. لو كانت security definer لكان current_user
--    هو postgres دائماً ولما اشتغل التمييز إطلاقاً.
-- ---------------------------------------------------------------------------
create or replace function public.reject_demo_integration_write()
returns trigger
language plpgsql set search_path = public
as $$
declare
  v_teacher_id uuid;
begin
  if current_user in ('service_role', 'postgres') then
    return coalesce(NEW, OLD);
  end if;
  v_teacher_id := case when TG_OP = 'DELETE' then OLD.teacher_id else NEW.teacher_id end;
  if v_teacher_id is not null and public.is_demo_teacher(v_teacher_id) then
    raise exception 'demo_integration_locked: integration settings are locked on the shared demo account';
  end if;
  return coalesce(NEW, OLD);
end $$;

revoke all on function public.reject_demo_integration_write() from public;

drop trigger if exists teacher_whatsapp_config_demo_lock_trg
  on public.teacher_whatsapp_config;
create trigger teacher_whatsapp_config_demo_lock_trg
  before insert or update or delete on public.teacher_whatsapp_config
  for each row execute function public.reject_demo_integration_write();

drop trigger if exists teacher_ai_keys_demo_lock_trg
  on public.teacher_ai_keys;
create trigger teacher_ai_keys_demo_lock_trg
  before insert or update or delete on public.teacher_ai_keys
  for each row execute function public.reject_demo_integration_write();

-- ---------------------------------------------------------------------------
-- 3) حارس صريح في set_teacher_whatsapp_token (0026 + الحارس) — يفشل
--    قبل أي لمسة Vault؛ المشغّل وحده لا يكفي لأن الدالة security definer
--    فتحديثها لصف الإعدادات يمر بسياق postgres المستثنى.
-- ---------------------------------------------------------------------------
create or replace function public.set_teacher_whatsapp_token(p_teacher_id uuid, p_token text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_secret_id uuid;
  v_name text := 'wa_token_' || p_teacher_id::text;
  v_token text := btrim(coalesce(p_token, ''));
begin
  if auth.uid() is null or not public.is_teacher_owner(p_teacher_id) then
    raise exception 'not authorized';
  end if;
  if public.is_demo_teacher(p_teacher_id) then
    raise exception 'demo_integration_locked: integration settings are locked on the shared demo account';
  end if;

  select token_vault_secret_id into v_secret_id
  from public.teacher_whatsapp_config
  where teacher_id = p_teacher_id;

  if v_token = '' then
    if v_secret_id is not null then
      delete from vault.secrets where id = v_secret_id;
    end if;
    update public.teacher_whatsapp_config
    set token_vault_secret_id = null, token_updated_at = null
    where teacher_id = p_teacher_id;
    return;
  end if;

  if v_secret_id is null then
    -- حالة حدّية: سرّ بنفس الاسم بلا مؤشر (محاولة سابقة متقطعة)
    select id into v_secret_id from vault.secrets where name = v_name;
  end if;

  if v_secret_id is not null then
    perform vault.update_secret(v_secret_id, v_token);
  else
    v_secret_id := vault.create_secret(
      v_token, v_name, 'WhatsApp access token (per-teacher, 0026)');
  end if;

  insert into public.teacher_whatsapp_config
    (teacher_id, token_vault_secret_id, token_updated_at)
  values (p_teacher_id, v_secret_id, now())
  on conflict (teacher_id) do update
    set token_vault_secret_id = excluded.token_vault_secret_id,
        token_updated_at = excluded.token_updated_at;
end $$;

revoke all on function public.set_teacher_whatsapp_token(uuid, text) from public;
grant execute on function public.set_teacher_whatsapp_token(uuid, text) to authenticated;

-- ---------------------------------------------------------------------------
-- 4) حارس صريح في assistant_save_provider_key (0049 + الحارس)
-- ---------------------------------------------------------------------------
create or replace function public.assistant_save_provider_key(
  p_teacher_id uuid,
  p_provider text,
  p_model text,
  p_base_url text,
  p_ciphertext text,
  p_iv text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_row public.teacher_ai_keys;
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  if not public.is_teacher_owner(p_teacher_id) then
    raise exception 'only the centre owner can manage the provider key';
  end if;
  if public.is_demo_teacher(p_teacher_id) then
    raise exception 'demo_integration_locked: integration settings are locked on the shared demo account';
  end if;
  if p_provider not in ('openai', 'anthropic', 'gemini', 'openai_compatible') then
    raise exception 'unsupported provider';
  end if;
  if p_ciphertext is null or length(p_ciphertext) < 16 or length(p_ciphertext) > 8192
     or p_iv is null or length(p_iv) < 8 or length(p_iv) > 128 then
    raise exception 'ciphertext and iv are required';
  end if;
  if p_provider = 'openai_compatible'
     and (p_base_url is null or p_base_url !~ '^https://') then
    raise exception 'openai_compatible needs an https base_url';
  end if;
  insert into public.teacher_ai_keys
    (teacher_id, provider, model, base_url, key_ciphertext, key_iv)
  values
    (p_teacher_id, p_provider, nullif(trim(coalesce(p_model, '')), ''),
     nullif(trim(coalesce(p_base_url, '')), ''), p_ciphertext, p_iv)
  on conflict (teacher_id) do update set
    provider = excluded.provider,
    model = excluded.model,
    base_url = excluded.base_url,
    key_ciphertext = excluded.key_ciphertext,
    key_iv = excluded.key_iv
  returning * into v_row;
  return jsonb_build_object(
    'provider', v_row.provider, 'model', v_row.model,
    'is_set', true, 'updated_at', v_row.updated_at);
end $$;

revoke execute on function public.assistant_save_provider_key(uuid, text, text, text, text, text) from public, anon;
grant execute on function public.assistant_save_provider_key(uuid, text, text, text, text, text) to authenticated;

-- ---------------------------------------------------------------------------
-- 5) حارس صريح في assistant_delete_provider_key (0049 + الحارس)
-- ---------------------------------------------------------------------------
create or replace function public.assistant_delete_provider_key(p_teacher_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  if not public.is_teacher_owner(p_teacher_id) then
    raise exception 'only the centre owner can delete the provider key';
  end if;
  if public.is_demo_teacher(p_teacher_id) then
    raise exception 'demo_integration_locked: integration settings are locked on the shared demo account';
  end if;
  delete from public.teacher_ai_keys where teacher_id = p_teacher_id;
  return jsonb_build_object('is_set', false);
end $$;

revoke execute on function public.assistant_delete_provider_key(uuid) from public, anon;
grant execute on function public.assistant_delete_provider_key(uuid) to authenticated;

commit;

-- ============================================================================
-- نهاية 0081 — دالة مساعدة واحدة (is_demo_teacher) + مشغّل رفض واحد على
-- جدولين + حارس صريح في 3 دوال RPC. لا تغيير في أي سياسة RLS ولا في
-- مسارات القراءة. التراجع (عند الحاجة): 
--   drop trigger if exists teacher_whatsapp_config_demo_lock_trg on public.teacher_whatsapp_config;
--   drop trigger if exists teacher_ai_keys_demo_lock_trg on public.teacher_ai_keys;
--   drop function if exists public.reject_demo_integration_write();
--   drop function if exists public.is_demo_teacher(uuid);
--   (ثم إعادة تعريف الدوال الثلاث من مهاجراتها الأصلية 0026/0049.)
-- ============================================================================
