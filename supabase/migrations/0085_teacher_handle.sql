-- ============================================================================
-- 0085 — اسم المستخدم العام للمدرّس (Handle) — قرار مالك 2026-11-28
-- ----------------------------------------------------------------------------
-- المالك: «عايز الـ id يبقى يوزر زي إنستجرام كدا مش أرقام عشوائية
-- ومتتكررش» — تطوير لملاحظة صيغة رقم الحساب (3A-945 / الكود القصير
-- XXXX-XXXX-XXXX في lib/shortCode).
--
-- ما تبنيه هذه المهاجرة:
-- • ‏teachers.handle: اسم مستخدم عام لكل حساب مدرّس — حروف لاتينية
--   صغيرة وأرقام وشرطة سفلية ونقطة، 3–30 حرفاً، يبدأ وينتهي بحرف أو
--   رقم، بلا نقطتين متتاليتين. فريد على المنصة كلها بلا حساسية لحالة
--   الأحرف (يُخزَّن مطبّعاً صغيراً دائماً + فهرس فريد على lower()).
-- • ‏teacher_handle_history: سجلّ/شاهد قبر (tombstone) دائم — كل اسم
--   اتّخد مرة يُسجَّل هنا بصاحبه؛ الاسم المُحرَّر (released_at) لا
--   يذهب لحساب آخر أبداً، حتى لو اتقفل الحساب الأصلي أو اتحذف —
--   صاحبه الأصلي وحده (أي سنتر لنفس المالك) يقدر يرجع له. العمود
--   teacher_id بلا مفتاح أجنبي **عمداً**: الشاهد لازم يعيش بعد حذف
--   صف المدرّس نفسه (delete_my_teacher_account لا يمسّ هذا الجدول
--   إطلاقاً — ده جوهر قاعدة عدم التكرار).
-- • ‏reserved_handles: كلمات محجوزة ممنوعة (admin/mister/support…)
--   تُفرض خادمياً في دالة الادعاء + تُبذر هنا؛ العميل يحمل مرآة لها.
-- • الدالتان: ‏handle_availability (فحص إتاحة بلا تسريب أي معرّف —
--   يرجع الحالة والسبب فقط) وset_teacher_handle (ادعاء/تغيير/استرجاع
--   بحارس is_teacher_owner — المدرّس يدير اسم سنتره وحده).
-- • توحيد الهوية العامة: اسم المستخدم هو نفسه سلاج الصفحة الشخصية
--   (0074) — قيد صيغة teacher_profiles.slug يُستبدل بصيغة الـ handle،
--   والسلاج القائمة تُزامَن للـ handle، ودالة الادعاء تُبقيهما
--   متطابقين عند كل تغيير: معرّف عام واحد لا اثنان، وروابط
--   ‎/t/<handle>‎ والحجز بالسلاج تعمل كما هي.
-- • ‏platform_workspaces (0061) تُعاد كتابتها بنفس جسمها + حقل
--   handle — صفوف الأدمن تعرض @handle بدل الرقم العشوائي.
-- • تعبئة خلفية (backfill) حتمية لكل الحسابات القائمة: أولوية
--   (١) سلاج الصفحة القائم (شرطاته → شرطات سفلية)، (٢) الجزء المحلي
--   من البريد، (٣) الاسم المعروض مُزلَّقاً، (٤) 'teacher' — والتصادم
--   أو الحجز يُحَلّ بلاحقة رقمية (2، 3، …) بترتيب الإنشاء الأقدم
--   أولاً؛ كل اسم مُعبَّأ يُسجَّل في سجلّ الشواهد فوراً.
--
-- ⛔ قاعدة تجميد الفيز (أمر مالك 2026-11-25): مهاجرة كود فقط — لا
-- تُطبَّق على قاعدة الإنتاج إلا عند تجميد فيز 2 + بوابة QA، ولا
-- تُطبَّق على الديمو. العميل يتحمّل غيابها: أعمدة القراءة تسقط
-- لقائمة الأعمدة القديمة (نمط account_activated)، ومنتقي الاسم
-- يختفي، والعرض يرجع للكود القصير — حتى البوابة. قسم authz الحي
-- الخاص بها في scripts/authz_tests.py يتخطى نفسه بتوثيق صريح ما
-- دامت دوالها غائبة.
-- ترتيب التطبيق: بعد 0074 (teacher_profiles) و0061
-- (platform_workspaces) — تعتمد is_teacher_owner وis_platform_admin.
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) عمود الاسم على teachers + قيد الصيغة + فهرس التفرد
-- ---------------------------------------------------------------------------
alter table public.teachers
  add column handle text;

alter table public.teachers
  add constraint teachers_handle_format
  check (handle is null or (
    char_length(handle) between 3 and 30
    and handle ~ '^[a-z0-9][a-z0-9._]*[a-z0-9]$'
    and handle not like '%..%'
  ));

create unique index teachers_handle_uq
  on public.teachers (lower(handle))
  where handle is not null;

-- ---------------------------------------------------------------------------
-- 2) الكلمات المحجوزة — تُفرض خادمياً، والعميل يحمل مرآتها
-- ---------------------------------------------------------------------------
create table public.reserved_handles (
  handle     text primary key,
  created_at timestamptz not null default now()
);

insert into public.reserved_handles (handle) values
  ('admin'), ('administrator'), ('superadmin'), ('sysadmin'),
  ('mister'), ('mr'), ('misterapp'), ('misteracademy'),
  ('support'), ('help'), ('helpdesk'), ('customerservice'),
  ('root'), ('system'), ('official'), ('team'), ('staff'),
  ('moderator'), ('mod'), ('manager'), ('owner'),
  ('3a'), ('3aautomation'), ('automation'), ('platform'), ('company'),
  ('teacher'), ('teachers'), ('student'), ('students'),
  ('school'), ('center'), ('centre'), ('academy'),
  ('login'), ('signup'), ('register'), ('account'), ('settings'),
  ('profile'), ('home'), ('dashboard'), ('api'), ('app'), ('web'),
  ('mail'), ('email'), ('contact'), ('about'), ('terms'), ('privacy'),
  ('security'), ('billing'), ('payment'), ('payments'), ('pricing'),
  ('blog'), ('news'), ('store'), ('shop'), ('booking'), ('book'),
  ('portal'), ('guardian'), ('parent'), ('demo'), ('test'), ('testing'),
  ('null'), ('undefined'), ('anonymous'), ('info'), ('sales'),
  ('marketing'), ('jobs'), ('careers'), ('press'), ('legal'), ('abuse'),
  ('postmaster'), ('webmaster'), ('noreply'), ('no-reply'),
  ('notifications'), ('alerts'), ('updates'), ('service'), ('services')
on conflict do nothing;

alter table public.reserved_handles enable row level security;

-- لا وصول لأي دور عميل: الفحص يتم داخل دوال definer فقط
revoke all on public.reserved_handles from public, anon, authenticated;
grant all on public.reserved_handles to service_role;

-- ---------------------------------------------------------------------------
-- 3) سجلّ الشواهد — كل اسم اتّخد مرة، بصاحبه، وحالة تحريره
--    teacher_id بلا FK عمداً: الشاهد يعيش بعد حذف الحساب نفسه.
-- ---------------------------------------------------------------------------
create table public.teacher_handle_history (
  handle      text primary key,
  teacher_id  uuid not null,
  claimed_at  timestamptz not null default now(),
  released_at timestamptz
);
create index teacher_handle_history_teacher_idx
  on public.teacher_handle_history (teacher_id);

alter table public.teacher_handle_history enable row level security;

-- القراءة لإدارة المنصة فقط (تدقيق الهوية العامة) — الكتابة عبر RPC فقط
create policy teacher_handle_history_admin_read
  on public.teacher_handle_history
  for select using (public.is_platform_admin());

revoke all on public.teacher_handle_history from public, anon, authenticated;
grant select on public.teacher_handle_history to authenticated;
grant all on public.teacher_handle_history to service_role;

-- ---------------------------------------------------------------------------
-- 4) التزليق الحتمي — مرآة lib/handle.ts (slugifyHandleBase):
--    صغير → كل تتابع غير [a-z0-9._] يصير شرطة سفلية → ضغط التكرارات
--    → قصّ الأطراف → سقف 30 حرفاً مع قصّ طرفي نظيف.
-- ---------------------------------------------------------------------------
create or replace function public.handle_slugify(p_text text)
returns text
language plpgsql
immutable
set search_path = public, extensions
as $$
declare
  v text;
begin
  v := lower(coalesce(p_text, ''));
  v := regexp_replace(v, '[^a-z0-9._]+', '_', 'g');
  v := regexp_replace(v, '\.{2,}', '.', 'g');
  v := regexp_replace(v, '_{2,}', '_', 'g');
  v := regexp_replace(v, '^[._]+', '');
  v := regexp_replace(v, '[._]+$', '');
  if char_length(v) > 30 then
    v := regexp_replace(left(v, 30), '[._]+$', '');
  end if;
  return v;
end $$;

revoke execute on function public.handle_slugify(text)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 5) التعبئة الخلفية الحتمية + مزامنة سلاج الصفحات القائمة
-- ---------------------------------------------------------------------------
do $$
declare
  r record;
  v_base text;
  v_candidate text;
  v_n int;
begin
  for r in
    select t.id, t.display_name,
           u.email,
           p.slug as profile_slug
      from public.teachers t
      join auth.users u on u.id = t.owner_user_id
      left join public.teacher_profiles p on p.teacher_id = t.id
     where t.handle is null
     order by t.created_at asc, t.id asc
  loop
    -- الأولوية: سلاج الصفحة القائم (شرطاته تصير شرطات سفلية)
    v_base := null;
    if r.profile_slug is not null then
      v_base := public.handle_slugify(replace(r.profile_slug, '-', '_'));
    end if;
    -- ثم الجزء المحلي من البريد
    if v_base is null or char_length(v_base) < 3 then
      v_base := public.handle_slugify(split_part(coalesce(r.email, ''), '@', 1));
    end if;
    -- ثم الاسم المعروض
    if char_length(v_base) < 3 then
      v_base := public.handle_slugify(r.display_name);
    end if;
    -- ثم الافتراضي
    if char_length(v_base) < 3 then
      v_base := 'teacher';
    end if;

    -- التصادم/الحجز: لاحقة رقمية متزايدة حتى اسم حرّ غير محجوز
    v_candidate := v_base;
    v_n := 1;
    while exists (select 1 from public.teacher_handle_history h
                   where h.handle = v_candidate)
       or exists (select 1 from public.reserved_handles rh
                   where rh.handle = v_candidate) loop
      v_n := v_n + 1;
      v_candidate := left(v_base, 30 - char_length(v_n::text)) || v_n::text;
    end loop;

    insert into public.teacher_handle_history (handle, teacher_id)
    values (v_candidate, r.id);
    update public.teachers set handle = v_candidate where id = r.id;
  end loop;
end $$;

-- السلاج القائمة تصير هي الاسم نفسه — معرّف عام واحد
update public.teacher_profiles p
   set slug = t.handle
  from public.teachers t
 where p.teacher_id = t.id
   and t.handle is not null;

-- ---------------------------------------------------------------------------
-- 6) قيد صيغة السلاج يصير صيغة الـ handle (نقاط وشرطات سفلية مسموحة)
--    — يُسقَط بالبحث عن التعريف (نمط 0074) ثم يُعاد بالصيغة الجديدة
-- ---------------------------------------------------------------------------
do $$
declare
  r record;
begin
  for r in
    select conname
      from pg_constraint
     where conrelid = 'public.teacher_profiles'::regclass
       and contype = 'c'
       and pg_get_constraintdef(oid) like '%slug%'
  loop
    execute format('alter table public.teacher_profiles drop constraint %I', r.conname);
  end loop;
end $$;

alter table public.teacher_profiles
  add constraint teacher_profiles_slug_handle_format
  check (char_length(slug) between 3 and 30
     and slug ~ '^[a-z0-9][a-z0-9._]*[a-z0-9]$'
     and slug not like '%..%');

-- ---------------------------------------------------------------------------
-- 7) فحص الإتاحة — حالة وسبب فقط، بلا أي معرّف أو بيانات صاحب
--    السبب: invalid / reserved / taken / own_current / own_released / ok
-- ---------------------------------------------------------------------------
create or replace function public.handle_availability(p_handle text)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, extensions
as $$
declare
  v_handle text := lower(btrim(coalesce(p_handle, '')));
  v_hist public.teacher_handle_history;
  v_uid uuid := auth.uid();
begin
  if char_length(v_handle) < 3 or char_length(v_handle) > 30
     or v_handle !~ '^[a-z0-9][a-z0-9._]*[a-z0-9]$'
     or v_handle like '%..%' then
    return jsonb_build_object(
      'available', false, 'reason', 'invalid', 'handle', v_handle);
  end if;

  if exists (select 1 from public.reserved_handles rh
              where rh.handle = v_handle) then
    return jsonb_build_object(
      'available', false, 'reason', 'reserved', 'handle', v_handle);
  end if;

  select * into v_hist
    from public.teacher_handle_history
   where handle = v_handle;

  if found then
    -- اسم لسنتر يملكه المتصل نفسه: متاح له وحده (حالي أو شاهد قديم)
    if v_uid is not null and exists (
      select 1 from public.teachers t
       where t.id = v_hist.teacher_id
         and t.owner_user_id = v_uid
    ) then
      return jsonb_build_object(
        'available', true,
        'reason', case when v_hist.released_at is null
                       then 'own_current' else 'own_released' end,
        'handle', v_handle);
    end if;
    -- محجوز حالياً أو شاهد لغيره: لا يذهب لغير صاحبه أبداً
    return jsonb_build_object(
      'available', false, 'reason', 'taken', 'handle', v_handle);
  end if;

  return jsonb_build_object(
    'available', true, 'reason', 'ok', 'handle', v_handle);
end $$;

revoke execute on function public.handle_availability(text) from public;
grant execute on function public.handle_availability(text)
  to anon, authenticated;

-- ---------------------------------------------------------------------------
-- 8) الادعاء/التغيير/الاسترجاع — للمالك وحده، وبنفس أسباب الرفض
--    تغيير الاسم يحرّر القديم شاهداً لصاحبه، ويُزامن سلاج الصفحة.
-- ---------------------------------------------------------------------------
create or replace function public.set_teacher_handle(
  p_teacher_id uuid,
  p_handle text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_handle text := lower(btrim(coalesce(p_handle, '')));
  v_teacher public.teachers;
  v_hist public.teacher_handle_history;
begin
  -- الحارس يعمل أيضاً عند غياب الجلسة (is_teacher_owner false بلا uid)
  if not public.is_teacher_owner(p_teacher_id) then
    raise exception 'not authorized';
  end if;

  select * into v_teacher from public.teachers where id = p_teacher_id;
  if not found then
    raise exception 'teacher not found';
  end if;

  if char_length(v_handle) < 3 or char_length(v_handle) > 30
     or v_handle !~ '^[a-z0-9][a-z0-9._]*[a-z0-9]$'
     or v_handle like '%..%' then
    raise exception 'handle_invalid';
  end if;

  if exists (select 1 from public.reserved_handles rh
              where rh.handle = v_handle) then
    raise exception 'handle_reserved';
  end if;

  -- نفس الاسم الحالي: نجاح بلا أي كتابة (آمن التكرار)
  if v_teacher.handle = v_handle then
    return jsonb_build_object('handle', v_handle);
  end if;

  select * into v_hist
    from public.teacher_handle_history
   where handle = v_handle;

  if found and v_hist.teacher_id <> p_teacher_id then
    -- شاهد/اسم لسنتر آخر لنفس المالك: ينتقل للسنتر المُدّعي (نفس
    -- الحساب البشري)؛ لغيره: مرفوض نهائياً — لا إعادة استخدام أبداً.
    if not exists (
      select 1 from public.teachers t
       where t.id = v_hist.teacher_id
         and t.owner_user_id = v_teacher.owner_user_id
    ) then
      raise exception 'handle_taken';
    end if;
  end if;

  -- تحرير الاسم الحالي: يصير شاهداً لصاحبه لا اسماً حراً
  if v_teacher.handle is not null then
    update public.teacher_handle_history
       set released_at = now()
     where handle = v_teacher.handle
       and released_at is null;
  end if;

  -- الادعاء: إدراج جديد، أو استرجاع شاهد/نقل ملكية سجلّه لنفس المالك
  insert into public.teacher_handle_history (handle, teacher_id)
  values (v_handle, p_teacher_id)
  on conflict (handle) do update
    set teacher_id = excluded.teacher_id,
        released_at = null,
        claimed_at = now();

  update public.teachers
     set handle = v_handle
   where id = p_teacher_id;

  -- مزامنة سلاج الصفحة الشخصية: معرّف عام واحد دائماً
  update public.teacher_profiles
     set slug = v_handle
   where teacher_id = p_teacher_id;

  return jsonb_build_object('handle', v_handle);
end $$;

revoke execute on function public.set_teacher_handle(uuid, text)
  from public, anon;
grant execute on function public.set_teacher_handle(uuid, text)
  to authenticated;

-- ---------------------------------------------------------------------------
-- 9) platform_workspaces: إعادة كتابة جسم 0061 حرفياً + حقل handle
--    (صفوف إدارة المنصة تعرض @handle بدل الرقم العشوائي)
-- ---------------------------------------------------------------------------
create or replace function public.platform_workspaces()
returns jsonb
language plpgsql
stable
security definer
set search_path = public, extensions
as $$
begin
  -- الحارس يعمل أيضاً عند غياب الجلسة: is_platform_admin() ترجع
  -- false بلا auth.uid() فيُرفض الزائر والمدرس على السواء.
  if not public.is_platform_admin() then
    raise exception 'not authorized';
  end if;

  return coalesce((
    select jsonb_agg(row order by row.created_at desc)
      from (
        select
          t.id as teacher_id,
          t.display_name,
          t.handle,
          u.email as owner_email,
          t.created_at,
          t.account_activated,
          s.plan_slug,
          s.status as subscription_status,
          s.trial_ends_at,
          (select count(*) from public.students st
            where st.teacher_id = t.id) as students_count,
          (select max(al.created_at) from public.activity_log al
            where al.teacher_id = t.id) as last_activity_at
        from public.teachers t
        join auth.users u on u.id = t.owner_user_id
        left join public.subscriptions s on s.teacher_id = t.id
      ) row
  ), '[]'::jsonb);
end $$;

revoke execute on function public.platform_workspaces() from public, anon;
grant execute on function public.platform_workspaces() to authenticated;

commit;

-- ============================================================================
-- نهاية 0085 — عمود جديد: teachers.handle | جداول جديدة:
-- reserved_handles, teacher_handle_history | دوال جديدة:
-- handle_slugify (داخلية), handle_availability, set_teacher_handle |
-- معاد كتابتها: platform_workspaces (جسم 0061 + handle) | قيد
-- teacher_profiles.slug بصيغة الـ handle + مزامنة السلاج للاسم |
-- تعبئة خلفية حتمية لكل الحسابات + تسجيلها في سجلّ الشواهد.
-- ⚠️ delete_my_teacher_account لا يمسّ teacher_handle_history
-- عمداً — الشاهد الدائم هو ضمان «الاسم لا يتكرر أبداً».
-- ⚠️ غير مطبّقة على الإنتاج ولا الديمو — التطبيق عند تجميد فيز 2
-- + بوابة QA فقط.
-- ============================================================================
