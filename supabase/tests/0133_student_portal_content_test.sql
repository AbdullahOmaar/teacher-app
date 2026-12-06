-- ============================================================================
-- اختبار انحدار 0133 — قسم المحتوى في بوابة الطالب.
-- التشغيل: على قاعدة scratch بعد تطبيق السلسلة كاملة (0001→0133)
-- عبر بروفة المهاجرات (run_chain.sh) — لا يُشغَّل على الديمو أبداً.
-- كل فحص DO مستقل يرفع استثناءً عند الفشل؛ النجاح = 6/6 بلا رفع.
-- ============================================================================

\pset pager off
\set ON_ERROR_STOP on

-- ---------------------------------------------------------------------------
-- تجهيز: مدرّس + طالب + توكن بوابة صالح + محتوى منشور/غير منشور
-- ---------------------------------------------------------------------------
insert into auth.users (id, email) values
  ('11111111-1111-4111-8111-111111111111', 't133@example.com')
  on conflict (id) do nothing;

insert into public.teachers (id, display_name, owner_user_id) values
  ('11111111-1111-4111-8111-111111111111', 'مدرس الاختبار',
   '11111111-1111-4111-8111-111111111111')
  on conflict (id) do nothing;

insert into public.students (id, teacher_id, name, public_code) values
  ('22222222-2222-4222-8222-222222222222',
   '11111111-1111-4111-8111-111111111111', 'طالب الاختبار', 'T133')
  on conflict (id) do nothing;

insert into public.teacher_settings (teacher_id) values
  ('11111111-1111-4111-8111-111111111111')
  on conflict (teacher_id) do nothing;

insert into public.student_access_tokens
  (teacher_id, student_id, token_hash, expires_at) values
  ('11111111-1111-4111-8111-111111111111',
   '22222222-2222-4222-8222-222222222222',
   encode(digest('t133-token', 'sha256'), 'hex'),
   now() + interval '30 days')
  on conflict (token_hash) do nothing;

-- كورس منشور بدرسين منشورين + درس غير منشور (لا يظهر)
insert into public.teacher_profile_content
  (id, teacher_id, kind, title, description, external_url, is_published, sort_order)
values
  ('33333333-3333-4333-8333-333333333333',
   '11111111-1111-4111-8111-111111111111', 'course', 'كورس الجبر', 'وصف الكورس',
   'https://www.youtube.com/playlist?list=PLtest', true, 1),
  -- كورس غير منشور — لا يظهر إطلاقاً
  ('33333333-3333-4333-8333-333333333334',
   '11111111-1111-4111-8111-111111111111', 'course', 'كورس مخفي', null,
   'https://example.com/hidden', false, 2),
  -- قائمة منشورة بدرس فيديو واحد منشور
  ('33333333-3333-4333-8333-333333333335',
   '11111111-1111-4111-8111-111111111111', 'playlist', 'قائمة المراجعة', null,
   'https://www.youtube.com/playlist?list=PLreview', true, 2),
  -- كتاب منشور — نوع محتوى آخر، لا يدخل قسم المحتوى هنا
  ('33333333-3333-4333-8333-333333333336',
   '11111111-1111-4111-8111-111111111111', 'book', 'كتاب جانبي', 'وصف الكتاب',
   'https://example.com/book', true, 3)
  on conflict (id) do nothing;

insert into public.teacher_profile_lessons
  (id, teacher_id, course_id, title, lesson_kind, external_url, body,
   duration_label, is_published, sort_order)
values
  ('44444444-4444-4444-8444-444444444444',
   '11111111-1111-4111-8111-111111111111',
   '33333333-3333-4333-8333-333333333333', 'الدرس الأول', 'video',
   'https://www.youtube.com/watch?v=dQw4w9WgXcQ', null, '12:30', true, 1),
  ('44444444-4444-4444-8444-444444444445',
   '11111111-1111-4111-8111-111111111111',
   '33333333-3333-4333-8333-333333333333', 'ملخص مكتوب', 'article',
   null, 'نص الملخص.', null, true, 2),
  -- درس غير منشور — لا يظهر
  ('44444444-4444-4444-8444-444444444446',
   '11111111-1111-4111-8111-111111111111',
   '33333333-3333-4333-8333-333333333333', 'درس مسودة', 'video',
   'https://www.youtube.com/watch?v=xxxxxxxxxxx', null, null, false, 3),
  ('44444444-4444-4444-8444-444444444447',
   '11111111-1111-4111-8111-111111111111',
   '33333333-3333-4333-8333-333333333335', 'مراجعة سريعة', 'video',
   'https://www.youtube.com/watch?v=yyyyyyyyyyy', null, '05:00', true, 1)
  on conflict (id) do nothing;

-- 1) الكورس المنشور وحده يظهر، ودروسه المنشورة فقط (2) وبالترتيب
do $$
declare
  v jsonb := public.student_portal_overview_by_token('t133-token');
begin
  if jsonb_array_length(v->'content'->'courses') <> 1 then
    raise exception 'check 1: expected 1 course, got %',
      jsonb_array_length(v->'content'->'courses');
  end if;
  if (v->'content'->'courses'->0->>'title') <> 'كورس الجبر' then
    raise exception 'check 1: wrong course title';
  end if;
  if jsonb_array_length(v->'content'->'courses'->0->'lessons') <> 2 then
    raise exception 'check 1: expected 2 published lessons, got %',
      jsonb_array_length(v->'content'->'courses'->0->'lessons');
  end if;
  if (v->'content'->'courses'->0->'lessons'->0->>'title') <> 'الدرس الأول' then
    raise exception 'check 1: lessons out of order';
  end if;
  if (v->'content'->'courses'->0->'lessons'->1->>'lesson_kind') <> 'article' then
    raise exception 'check 1: second lesson should be the article';
  end if;
end $$;

-- 2) القائمة المنشورة وحدها تظهر، بدرسها المنشور الوحيد
do $$
declare
  v jsonb := public.student_portal_overview_by_token('t133-token');
begin
  if jsonb_array_length(v->'content'->'playlists') <> 1 then
    raise exception 'check 2: expected 1 playlist, got %',
      jsonb_array_length(v->'content'->'playlists');
  end if;
  if jsonb_array_length(v->'content'->'playlists'->0->'lessons') <> 1 then
    raise exception 'check 2: expected 1 lesson in playlist';
  end if;
  if (v->'content'->'playlists'->0->'lessons'->0->>'title') <> 'مراجعة سريعة' then
    raise exception 'check 2: wrong playlist lesson';
  end if;
end $$;

-- 3) قسم content ظاهر افتراضياً (settings بلا تخصيص)
do $$
declare
  v jsonb := public.student_portal_overview_by_token('t133-token');
begin
  if (v->'sections'->>'content')::boolean is not true then
    raise exception 'check 3: sections.content should default true';
  end if;
end $$;

-- 4) إخفاء القسم من الإعدادات = sections.content=false + محتوى فارغ
update public.teacher_settings
  set portal_student_show_content = false
  where teacher_id = '11111111-1111-4111-8111-111111111111';

do $$
declare
  v jsonb := public.student_portal_overview_by_token('t133-token');
begin
  if (v->'sections'->>'content')::boolean is not false then
    raise exception 'check 4: sections.content should be false when hidden';
  end if;
  if jsonb_array_length(v->'content'->'courses') <> 0
     or jsonb_array_length(v->'content'->'playlists') <> 0 then
    raise exception 'check 4: hidden section must return empty content';
  end if;
end $$;

-- إعادة الإظهار (إثبات العكسية) — وتأكيد رجوع المحتوى
update public.teacher_settings
  set portal_student_show_content = true
  where teacher_id = '11111111-1111-4111-8111-111111111111';

do $$
declare
  v jsonb := public.student_portal_overview_by_token('t133-token');
begin
  if jsonb_array_length(v->'content'->'courses') <> 1 then
    raise exception 'check 4b: content should return after re-enabling';
  end if;
end $$;

-- 5) توكن غير صالح يرفع نفس رسالة الخطأ الآمنة
do $$
declare
  v jsonb;
begin
  begin
    v := public.student_portal_overview_by_token('no-such-token');
    raise exception 'check 5: invalid token must raise';
  exception when others then
    if sqlerrm <> 'invalid or expired token' then
      raise exception 'check 5: wrong error message: %', sqlerrm;
    end if;
  end;
end $$;

-- 6) باقي العرض سليم مع المحتوى (الطالب والهوية والأقسام الأربعة)
do $$
declare
  v jsonb := public.student_portal_overview_by_token('t133-token');
begin
  if (v->'student'->>'name') <> 'طالب الاختبار' then
    raise exception 'check 6: student name broken by 0133';
  end if;
  if (v->'sections'->>'schedule')::boolean is not true then
    raise exception 'check 6: schedule section broken by 0133';
  end if;
end $$;

\echo '0133 student-portal content regression: 6/6 PASS'
