-- ===========================================================================
-- 0107 — الصفحة الشخصية العامة: مفتاح الباقة في حمولة المدرّس
--
-- بند مالك 2026-12-01 (الأفاتار الافتراضي = دُفّي حسب الباقة + شارة
-- برو/جولد الدائرية): تجربة شارات دُفّي (lib/planTier — ‏PR #189)
-- غطّت ترويسة الملف داخل التطبيق وصف الأدمن، وبقي العرض العام
-- بلا مصدر باقة (ProfileHeader يمرَّر له planSlug = null قسراً)
-- فمن لا صورة له ظهر بأفاتار الأحرف وبلا شارة.
--
-- التغيير الوحيد: إعادة تعريف public_teacher_profile (من 0074)
-- بإضافة 'plan_slug' لكائن المدرّس — مفتاح باقة اشتراكه الحالي
-- (نفس قراءة my_subscription: صف الاشتراك للمدرّس، والأحدث عند
-- التعدد). لا حقول خاصة تُكشف (لا هاتف/بريد/معرّف — مفتاح الباقة
-- هو ما ستعرضه الشارة نفسها أصلاً)، والبوابات كما هي: نفس فحص
-- الظهور والاستحقاق، ونفس المنح (anon/authenticated)، والدوال
-- الأخرى بلا مساس. العميل متسامح: حمولة بلا المفتاح (قبل تطبيق
-- المهاجرة) تُقرأ null فيبقى سلوك اليوم.
-- ===========================================================================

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
        'external_url', c.external_url
      ) order by c.sort_order, c.created_at desc)
      from public.teacher_profile_content c
      where c.teacher_id = v_profile.teacher_id
        and c.kind = 'course' and c.is_published
    ), '[]'::jsonb),
    'playlists', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', c.id, 'title', c.title, 'description', c.description,
        'external_url', c.external_url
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
