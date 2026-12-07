-- ============================================================================
-- 0137 — الصفحة الشخصية العامة: مفتوحة لأي مدرس مفعّل + اسم المقيّم
--        الأول بس (قرار المالك 2026-12-07 — بيحل محل قرار #311)
-- ----------------------------------------------------------------------------
-- القرار (نُقل للمالك عبر المساعد الرئيسي، 2026-12-07):
--   (١) الصفحة العامة هي حلقة النمو — حبسها على باقة «احترافي» بيمنع
--       مدرسين من إنهم يجيبوا طلبة. فبقت متاحة لأي مدرس مفعّل
--       (teachers.account_activated = true) بدل pro/pilot/center.
--       تجاوزات الأدمن (account_overrides — personal_page) لسه بتغلب،
--       فيقدر الأدمن يقفل صفحة مدرّس بعينه لو احتاج (سلامة إشراف).
--   (٢) تبويب المراجعات كان بيعرض اسم الطالب كامل لزائر مجهول. بقى
--       الاسم الأول بس — والحمولة نفسها مابتطلعش الاسم الكامل أصلاً
--       (الخادم بيقصّه قبل ما يطلع)، والواجهة عندها نفس القص دفاع ثاني
--       وبتعرض «طالب»/«ولي أمر» بلا اسم لو الاسم مش متاح.
--
-- ما تبنيه هذه المهاجرة:
--   • (١) teacher_has_personal_page: الاستحقاق = account_activated
--     (بدل اشتراك pro/pilot/center). نفس ترتيب حسم التجاوزات (الأحدث
--     يفوز) — فلا تتغيّر دلالة التجاوزات القائمة.
--   • (٢) plans.features: personal_page = 'working' لباقتي free وtrial
--     (كانت 'plan_locked' من 0112) — عشان مصفوفة الباقات وصفحة
--     الترقية وحالات الفيتشر في العميل تبقى متسقة مع (١) بدل ما
--     تعرض قفل باقة على ميزة بقت مفتوحة.
--   • (٣) public_teacher_profile: نفس نسخة 0113 حرفياً + student_name
--     بيطلع الاسم الأول بس (split_part على أول مسافة).
--
-- إعادة التشغيل آمنة (create or replace + update مقيّد بالباقتين).
-- ترتيب التطبيق: بعد 0112 و0113 (وبعد 0091 لوجود account_activated).
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) استحقاق الصفحة الشخصية: أي مدرس مفعّل (والتجاوز يفوز كما هو)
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
  -- الأساس الجديد (2026-12-07): التفعيل وحده يكفي — لا باقة.
  select coalesce(t.account_activated, false)
    into v_entitled
    from public.teachers t
   where t.id = p_teacher_id;

  v_entitled := coalesce(v_entitled, false);

  -- التجاوزات النشطة بترتيب الإنشاء: الأحدث يفوز (نفس منطق 0074)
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
-- 2) مصفوفة الباقات: personal_page مفتوحة في المجاني والتجربة
--    (0112 زرعت plan_locked — القرار اتغيّر)
-- ---------------------------------------------------------------------------
update public.plans
   set features = coalesce(features, '{}'::jsonb) ||
     '{"personal_page": "working"}'::jsonb
 where slug in ('free', 'trial');

-- ---------------------------------------------------------------------------
-- 3) الحمولة العامة: نفس نسخة 0113 + الاسم الأول للمقيّم فقط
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
          'student_name', split_part(btrim(s.name), ' ', 1),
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
