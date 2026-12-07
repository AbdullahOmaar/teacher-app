-- ============================================================================
-- 0115 — الاسم المختار وقت التسجيل يُحفظ جوه create_teacher_profile_for_self
-- ============================================================================
-- العيب (D121): المدرس بيختار اسم مستخدم في شاشة الإعداد، الواجهة بتقول
-- «الاسم متاح»، وبعد الإنشاء teachers.handle بيفضل null — لأن بوابة
-- التفعيل (0091) بترفض set_teacher_handle بـ account_not_activated لأي
-- حساب لسه مااتفعّلش، والحساب الجديد بطبيعته غير مفعّل.
--
-- القرار (إداري — سند، 2026-12-07، وقت سكوت بوس): مفيش استثناء جديد في
-- البوابة. الاسم يتمرّر جوه create_teacher_profile_for_self نفسها — وهي
-- مستثناة أصلاً من البوابة (سطر app.activation_gate_bypass = 'on' في 0091)،
-- فبنستخدم الاستثناء القائم بدل ما نفتح ثقب دائم في 0091 هيتنسى بعدين.
--
-- التنفيذ: معامل ثالث اختياري p_handle. بعد إدراج الصف (أو لو الصف قائم
-- بالفعل) بنستدعي set_teacher_handle العادية جوه المعاملة — التجاوز
-- الموقّع فعّال لها — فكل قواعد 0085 (الصيغة، المحجوزات، الشاهد الدائم،
-- التفرد) تُطبَّق زي ما هي، بلا نسخة تانية من الفاليديشن.
--
-- فشل الاسم لا يكسر التسجيل أبداً: الاستثناء يُلتقط ويُرجع في
-- handle_error، والصف بيفضل موجوداً (نفس عقد claimHandleBestEffort في
-- العميل)، والعميل بيعرض السبب.
--
-- التوقيع القديم (text, text) بيتشال لأن معامل افتراضي + توقيع قديم
-- بيعملوا التباس في الاستدعاء؛ الاستدعاء بالمعاملين لسه شغال عبر الافتراضي.
-- ============================================================================

begin;

drop function if exists public.create_teacher_profile_for_self(text, text);

create or replace function public.create_teacher_profile_for_self(
  p_display_name text,
  p_phone text,
  p_handle text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid    uuid := auth.uid();
  v_email  text := lower(btrim(coalesce(auth.jwt() ->> 'email', '')));
  v_phone  text := btrim(coalesce(
    p_phone,
    auth.jwt() -> 'user_metadata' ->> 'phone',
    ''
  ));
  v_handle text := nullif(lower(btrim(coalesce(p_handle, ''))), '');
  v_handle_error text;
  v_row    public.teachers;
begin
  -- بوابة التفعيل (0091): إنشاء الحساب نفسه مستثنى — التجاوز محلي
  -- لهذه المعاملة فقط، وهو ما يجعل set_teacher_handle أدناه تعمل.
  perform set_config('app.activation_gate_bypass', 'on', true);

  if v_uid is null then
    raise exception 'not authenticated';
  end if;

  select * into v_row from public.teachers where id = v_uid;

  if not found then
    -- البوابة ببريد الجلسة نفسه + الهاتف المكتوب وقت التسجيل.
    if not public.can_self_register(v_email, v_phone) then
      raise exception 'registration closed';
    end if;

    -- ملف المدرس الجديد: غير مفعّل حتى يفعّله الأدمن.
    insert into public.teachers
      (id, owner_user_id, display_name, phone, account_activated)
    values
      (v_uid, v_uid, btrim(coalesce(p_display_name, '')), nullif(v_phone, ''), false)
    returning * into v_row;

    -- صف الإعدادات الافتراضي.
    insert into public.teacher_settings (teacher_id)
    values (v_uid)
    on conflict (teacher_id) do nothing;
  end if;

  -- الاسم المختار: نفس دالة 0085 بالحرف — التجاوز أعلاه هو ما يسمح بها
  -- قبل التفعيل. أي رفض (صيغة/محجوز/مستخدم) بيتسجل في handle_error
  -- والتسجيل بيكمّل.
  if v_handle is not null and v_row.handle is distinct from v_handle then
    begin
      perform public.set_teacher_handle(v_uid, v_handle);
      select * into v_row from public.teachers where id = v_uid;
    exception
      when others then
        v_handle_error := sqlerrm;
    end;
  end if;

  return jsonb_build_object(
    'id', v_row.id,
    'owner_user_id', v_row.owner_user_id,
    'display_name', v_row.display_name,
    'avatar_url', v_row.avatar_url,
    'phone', v_row.phone,
    'account_activated', v_row.account_activated,
    'created_at', v_row.created_at,
    'updated_at', v_row.updated_at,
    'handle', v_row.handle,
    'handle_error', v_handle_error
  );
end $$;

revoke execute on function public.create_teacher_profile_for_self(text, text, text)
  from public, anon;
grant execute on function public.create_teacher_profile_for_self(text, text, text)
  to authenticated;

commit;
