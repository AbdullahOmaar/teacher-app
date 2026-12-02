-- ============================================================================
-- 0113 — دروس الكورسات وقوائم التشغيل (بند المالك 13ب — قرار مدير #295)
-- ----------------------------------------------------------------------------
-- الخطة الحاكمة: COURSES-LESSONS-EXECUTION-PLAN-2026-12-01.md (ك1):
-- جدول teacher_profile_lessons تحت عنصر محتوى kind='course' أو
-- kind='playlist' (عمود أب موحّد — القائمة دروسها كلها فيديوهات يوتيوب)،
-- وصفحة كورس بالمشغّل وقائمة الدروس (العميل — PR لاحق في نفس المسار)،
-- وإدارة الدروس من شاشة إدارة المحتوى. الاستضافة YouTube Unlisted
-- مضمّن (رابط خارجي) أو PDF (رابط/ملف بنمط 0105) أو مقال نصي داخلي —
-- لا استضافة فيديو عندنا إطلاقاً، ولا تتبّع تقدّم ولا بيع (خارج النطاق
-- بقرار #295).
--
-- انحرافات موثّقة عن نص الخطة (بأسبابها):
-- • الرقم: الخطة قالت 0110 «التالي الحر بعد 0109» مع مراجعة الرقم
--   وقت التنفيذ — وقت التنفيذ صار أعلى رقم على main هو 0111 و0112
--   محجوزة لمهاجرة بوابات الخطط (PR #233)، فالرقم الحر التالي 0113.
-- • عمود teacher_id على جدول الدروس (مش في قائمة أعمدة الخطة): قاعدة
--   البيت — كل جدول جديد بسياسات is_teacher_owner / member_has_permission
--   على teacher_id مباشرة (نفس جداول 0074 الأربعة كلها)، واتساق
--   المدرّس مع الأب مفروض بمفتاح مركّب (course_id, teacher_id) ⇒
--   (id, teacher_id) في جدول المحتوى، فلا درس يعبر مدرّساً غير مدرّس
--   كورسه أبداً.
-- • سياسة الكتابة: الخطة قالت «المالك/عضو بإذن إدارة المحتوى» — لكن
--   كتالوج أذونات الأعضاء القائم فيه can_manage_groups/students/grades
--   فقط (لا إذن محتوى)، وجداول الصفحة الأربعة كلها مالك-فقط أصلاً؛
--   فالدروس على سياسة الأب نفسها (مالك فقط) — إضافة إذن محتوى جديد
--   تغيير إدارة فريق مستقل لا يُخترع هنا.
--
-- ما تبنيه هذه المهاجرة:
-- • الجدول + قيود الشكل (المقال نصّه موجود، والفيديو/PDF رابطه
--   موجود — مرآة قيد 0074 على المحتوى) + حارس نوع الأب (trigger):
--   الأب كورس/قائمة فقط، ودروس القائمة فيديوهات فقط — وبالاتجاه
--   العكسي: عنصر له دروس لا يتحول لنوع غير كورس/قائمة، ولا يصير
--   قائمة ودروسه فيها غير فيديوهات.
-- • ‏RLS مالك-فقط عبر is_teacher_owner — لا سياسة anon إطلاقاً؛
--   القراءة العامة عبر public_teacher_profile فقط (المنشور بس).
-- • ‏public_teacher_profile: إعادة تعريف نسخة 0107 كما هي + توسيع
--   كائني الكورس والقائمة بمصفوفة 'lessons' (الدروس المنشورة فقط،
--   مرتبة بـ sort_order ثم الإنشاء). كورس بلا دروس ⇒ مصفوفة فارغة
--   فيبقى عند العميل بطاقة رابط كما هو اليوم (توافق خلفي — قرار
--   #295 البند ج).
-- • حذف الحساب: منذ 0075 الحذف ناعم والدالة لا تعدّ الجداول (سابقة
--   0098) فلا إعادة كتابة لها — والجدول مربوط بـ on delete cascade
--   من المدرّس والأب معاً لأي حذف صلب مستقبلي.
--
-- ⛔ قاعدة تجميد الفيز (أمر مالك 2026-11-25): مهاجرة كود فقط — لا
-- تُطبَّق على أي قاعدة إلا عند البوابة. العميل يتحمّل غيابها (أسطح
-- الدروس تعرض حالة مهذبة/تُخفى حتى التطبيق)، وقسم authz الحي الخاص
-- بها في scripts/authz_tests.py يتخطى نفسه بتوثيق صريح ما دام
-- الجدول غائباً (نمط 0106/0074).
-- ترتيب التطبيق: بعد 0107 (تعتمد teacher_profile_content بشكل 0074
-- وpublic_teacher_profile بشكل 0107 وis_teacher_owner).
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) فهرس فريد (id, teacher_id) على جدول المحتوى — هدف المفتاح المركّب
-- ---------------------------------------------------------------------------
create unique index teacher_profile_content_id_teacher_uq
  on public.teacher_profile_content (id, teacher_id);

-- ---------------------------------------------------------------------------
-- 2) جدول الدروس
-- ---------------------------------------------------------------------------
create table public.teacher_profile_lessons (
  id             uuid primary key default gen_random_uuid(),
  teacher_id     uuid not null references public.teachers (id) on delete cascade,
  course_id      uuid not null,
  title          text not null check (char_length(btrim(title)) > 0
                  and char_length(title) <= 160),
  lesson_kind    text not null check (lesson_kind in ('video', 'pdf', 'article')),
  -- رابط خارجي (يوتيوب للفيديو / رابط أو ملف مرفوع للـ PDF بنمط 0105)
  external_url   text check (external_url is null
                  or (external_url ~ '^https?://'
                      and char_length(external_url) <= 1000)),
  -- نص درس المقال وحده داخل التطبيق
  body           text check (body is null or char_length(body) <= 40000),
  -- مدة عرض حرة اختيارية (مثل «12:30» أو «١٥ دقيقة») — للعرض فقط
  duration_label text check (duration_label is null
                  or char_length(btrim(duration_label)) between 1 and 40),
  is_published   boolean not null default false,
  sort_order     int not null default 0,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  -- الأب عنصر محتوى لنفس المدرّس حتماً (مفتاح مركّب) — حذف الأب
  -- يحذف دروسه، وحذف المدرّس يحذف الكل.
  constraint teacher_profile_lessons_course_fk
    foreign key (course_id, teacher_id)
    references public.teacher_profile_content (id, teacher_id)
    on delete cascade,
  -- شكل كل نوع مفروض في المخطط: المقال يحتاج نصاً، وغيره يحتاج رابطاً
  check ((lesson_kind = 'article' and body is not null
          and char_length(btrim(body)) > 0)
      or (lesson_kind in ('video', 'pdf') and external_url is not null))
);
create index teacher_profile_lessons_course_idx
  on public.teacher_profile_lessons (course_id, is_published, sort_order, created_at);
create index teacher_profile_lessons_teacher_idx
  on public.teacher_profile_lessons (teacher_id);

create trigger teacher_profile_lessons_updated_trg
  before update on public.teacher_profile_lessons
  for each row execute function public.set_updated_at();

alter table public.teacher_profile_lessons enable row level security;

-- الإدارة للمالك وحده (مرآة جدول الأب)؛ لا سياسة anon إطلاقاً
create policy teacher_profile_lessons_owner_all on public.teacher_profile_lessons
  for all using (public.is_teacher_owner(teacher_id))
  with check (public.is_teacher_owner(teacher_id));

revoke all on public.teacher_profile_lessons from public, anon, authenticated;
grant select, insert, update, delete on public.teacher_profile_lessons to authenticated;
grant all on public.teacher_profile_lessons to service_role;

-- ---------------------------------------------------------------------------
-- 3) حارس نوع الأب: الدروس تحت كورس/قائمة فقط، ودروس القائمة فيديو فقط
--    (قيد لا يعبَّر عنه بمفتاح خارجي — trigger خفيف على الكتابة)
-- ---------------------------------------------------------------------------
create or replace function public.teacher_profile_lesson_parent_guard()
returns trigger
language plpgsql
set search_path = public, extensions
as $$
declare
  v_parent_kind text;
begin
  select kind into v_parent_kind
    from public.teacher_profile_content
   where id = new.course_id;

  if v_parent_kind is null then
    raise exception 'lesson parent not found';
  end if;
  if v_parent_kind not in ('course', 'playlist') then
    raise exception 'lesson parent must be a course or playlist';
  end if;
  if v_parent_kind = 'playlist' and new.lesson_kind <> 'video' then
    raise exception 'playlist lessons are videos only';
  end if;
  return new;
end $$;

revoke execute on function public.teacher_profile_lesson_parent_guard()
  from public, anon, authenticated;

create trigger teacher_profile_lessons_parent_guard_trg
  before insert or update of course_id, lesson_kind
  on public.teacher_profile_lessons
  for each row execute function public.teacher_profile_lesson_parent_guard();

-- الاتجاه العكسي: عنصر له دروس لا يخرج عن كورس/قائمة، ولا يصير
-- قائمة وبين دروسه غير فيديوهات.
create or replace function public.teacher_profile_content_kind_guard()
returns trigger
language plpgsql
set search_path = public, extensions
as $$
begin
  if new.kind = old.kind then
    return new;
  end if;
  if exists (select 1 from public.teacher_profile_lessons l
              where l.course_id = new.id) then
    if new.kind not in ('course', 'playlist') then
      raise exception 'content with lessons must stay a course or playlist';
    end if;
    if new.kind = 'playlist' and exists (
      select 1 from public.teacher_profile_lessons l
       where l.course_id = new.id and l.lesson_kind <> 'video'
    ) then
      raise exception 'a playlist cannot hold non-video lessons';
    end if;
  end if;
  return new;
end $$;

revoke execute on function public.teacher_profile_content_kind_guard()
  from public, anon, authenticated;

create trigger teacher_profile_content_kind_guard_trg
  before update of kind on public.teacher_profile_content
  for each row execute function public.teacher_profile_content_kind_guard();

-- ---------------------------------------------------------------------------
-- 4) الحمولة العامة: public_teacher_profile بنسخة 0107 + دروس
--    الكورسات والقوائم (المنشورة فقط — نفس قاعدة بقية الحمولة)
-- ---------------------------------------------------------------------------
create or replace function public.public_teacher_profile(p_slug text)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, extensions
as $$
declare
  v_profile public.teacher_profiles;
  v_teacher public.teachers;
begin
  select * into v_profile
    from public.teacher_profiles
   where slug = p_slug;

  if not found or not v_profile.is_public
     or not public.teacher_has_personal_page(v_profile.teacher_id) then
    return jsonb_build_object('found', false);
  end if;

  select * into v_teacher from public.teachers where id = v_profile.teacher_id;

  return jsonb_build_object(
    'found', true,
    'teacher', jsonb_build_object(
      'display_name', v_teacher.display_name,
      'avatar_url', v_teacher.avatar_url,
      'headline', v_profile.headline,
      'bio', v_profile.bio,
      'cover_image_url', v_profile.cover_image_url,
      'slug', v_profile.slug,
      'plan_slug', (
        select s.plan_slug
          from public.subscriptions s
         where s.teacher_id = v_profile.teacher_id
         order by s.started_at desc
         limit 1
      )
    ),
    'brand', (
      select jsonb_build_object(
        'name', ts.brand_name,
        'logo_path', ts.brand_logo_path,
        'accent', ts.brand_accent
      )
      from public.teacher_settings ts
      where ts.teacher_id = v_profile.teacher_id
    ),
    'posts', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', p.id, 'title', p.title, 'body', p.body,
        'created_at', p.created_at
      ) order by p.created_at desc)
      from public.teacher_profile_posts p
      where p.teacher_id = v_profile.teacher_id and p.is_published
    ), '[]'::jsonb),
    'articles', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', c.id, 'title', c.title, 'description', c.description,
        'body', c.body, 'created_at', c.created_at
      ) order by c.sort_order, c.created_at desc)
      from public.teacher_profile_content c
      where c.teacher_id = v_profile.teacher_id
        and c.kind = 'article' and c.is_published
    ), '[]'::jsonb),
    'books', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', c.id, 'title', c.title, 'description', c.description,
        'external_url', c.external_url
      ) order by c.sort_order, c.created_at desc)
      from public.teacher_profile_content c
      where c.teacher_id = v_profile.teacher_id
        and c.kind = 'book' and c.is_published
    ), '[]'::jsonb),
    'courses', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', c.id, 'title', c.title, 'description', c.description,
        'external_url', c.external_url,
        'lessons', coalesce((
          select jsonb_agg(jsonb_build_object(
            'id', l.id, 'title', l.title,
            'lesson_kind', l.lesson_kind,
            'external_url', l.external_url,
            'body', l.body,
            'duration_label', l.duration_label
          ) order by l.sort_order, l.created_at)
          from public.teacher_profile_lessons l
          where l.course_id = c.id and l.is_published
        ), '[]'::jsonb)
      ) order by c.sort_order, c.created_at desc)
      from public.teacher_profile_content c
      where c.teacher_id = v_profile.teacher_id
        and c.kind = 'course' and c.is_published
    ), '[]'::jsonb),
    'playlists', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', c.id, 'title', c.title, 'description', c.description,
        'external_url', c.external_url,
        'lessons', coalesce((
          select jsonb_agg(jsonb_build_object(
            'id', l.id, 'title', l.title,
            'lesson_kind', l.lesson_kind,
            'external_url', l.external_url,
            'body', l.body,
            'duration_label', l.duration_label
          ) order by l.sort_order, l.created_at)
          from public.teacher_profile_lessons l
          where l.course_id = c.id and l.is_published
        ), '[]'::jsonb)
      ) order by c.sort_order, c.created_at desc)
      from public.teacher_profile_content c
      where c.teacher_id = v_profile.teacher_id
        and c.kind = 'playlist' and c.is_published
    ), '[]'::jsonb),
    'ratings', jsonb_build_object(
      'count', (select count(*) from public.teacher_profile_ratings r
                where r.teacher_id = v_profile.teacher_id and not r.is_hidden),
      'average', (select round(avg(r.stars)::numeric, 1)
                  from public.teacher_profile_ratings r
                  where r.teacher_id = v_profile.teacher_id and not r.is_hidden),
      'items', coalesce((
        select jsonb_agg(jsonb_build_object(
          'id', r.id, 'stars', r.stars, 'comment', r.comment,
          'reviewer_kind', r.reviewer_kind,
          'student_name', s.name,
          'created_at', r.created_at
        ) order by r.created_at desc)
        from (
          select * from public.teacher_profile_ratings
          where teacher_id = v_profile.teacher_id and not is_hidden
          order by created_at desc limit 50
        ) r
        join public.students s on s.id = r.student_id
      ), '[]'::jsonb)
    ),
    'booking', jsonb_build_object(
      'available', exists (
        select 1 from public.enrolment_links l
        where l.teacher_id = v_profile.teacher_id and l.enabled
      )
    )
  );
end $$;

revoke execute on function public.public_teacher_profile(text) from public;
grant execute on function public.public_teacher_profile(text)
  to anon, authenticated;

commit;

-- ============================================================================
-- نهاية 0113 — جدول جديد: teacher_profile_lessons | دوال جديدة:
-- teacher_profile_lesson_parent_guard + teacher_profile_content_kind_guard
-- (حارسا trigger داخليان) | معاد تعريفها: public_teacher_profile
-- (نسخة 0107 + مصفوفة lessons المنشورة داخل الكورسات والقوائم) |
-- فهرس فريد (id, teacher_id) على teacher_profile_content لهدف
-- المفتاح المركّب.
-- ⚠️ غير مطبّقة على أي قاعدة — التطبيق عند البوابة فقط.
-- ============================================================================
