-- ============================================================================
-- 0118 — إقرار قراءة إعلانات المنصة + عدّادات القراءة في اللوحة
--        (Phase 2 — T17 الباقي + T23، متابعة الخطوة 8 / 0065)
-- ----------------------------------------------------------------------------
-- • الخطوة 8 نصّت على إقرار قراءة: المدرس يفتح صفحة الإعلانات فيُسجَّل
--   أنه قرأ ما عُرض عليه، والأدمن يرى في اللوحة «قُرئت من X من Y
--   حساب». 0065 بنت النشر والقراءة بلا أي أثر قراءة — هذه المهاجرة
--   تضيف طبقة الإقرار وحدها:
--     1) جدول platform_announcement_reads: صف لكل (إعلان × حساب مدرس)
--        — الإقرار على مستوى الحساب لا المستخدم، فقراءة المالك أو أي
--        عضو نشط تُحسب للحساب مرة واحدة (unique).
--     2) mark_announcement_read(): مسار الكتابة الوحيد للمدرس —
--        security definer يحلّ حسابات المتصل (مالك أو عضو نشط، بلا
--        حسابات محذوفة ناعماً) ويُدخل إقراراً لكل منها بلا تكرار.
--        لا معامل حساب في التوقيع أصلاً: لا أحد يُقرّ نيابةً عن حساب
--        آخر ولو أراد.
--     3) platform_announcement_stats(): قراءة الأدمن — عدّ قراءات لكل
--        إعلان + إجمالي الحسابات غير المحذوفة (المقام Y في اللوحة).
-- • RLS على الجدول دفاع ثانٍ بنفس روح 0065: المدرس يرى/يُدخل صفوف
--   حساباته هو فقط (is_teacher_owner / is_teacher_member)، والأدمن
--   يرى الكل قراءةً فقط. لا UPDATE/DELETE من أي جلسة عميل — الإقرار
--   يُكتب مرة ولا يُعدَّل، والحذف cascade من الإعلان/الحساب فقط.
-- • الحذف الناعم (0075): الحساب المحذوف يُستبعد من حلّ mark ومن مقام
--   stats معاً (deleted_at is null في الموضعين) — نفس دلالة
--   is_teacher_owner/is_teacher_member بعد 0075.
--
-- ⛔ قاعدة تجميد الفيز (أمر مالك 2026-11-25): مهاجرة كود فقط — لا
-- تُطبَّق على قاعدة الإنتاج إلا عند تجميد فيز 2 + بوابة QA. العميل
-- يتحمّل غيابها: طرف المدرس يُقرّ best-effort ويتجاهل الغياب بصمت
-- موثّق (يُعاد الطلب في كل فتح للصفحة)، وقسم الإعلانات في اللوحة
-- يعرض العدّادات فقط عندما ترجع الدالة بيانات — لا خطأ خام أبداً.
-- قسم authz الحي الخاص بها في scripts/authz_tests.py يتخطى نفسه
-- بتوثيق صريح ما دامت غائبة.
-- ترتيب التطبيق بعد 0065 (تعتمد platform_announcements منها +
-- is_platform_admin من 0055 وis_teacher_owner/is_teacher_member
-- بدلالة 0075).
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) جدول إقرارات القراءة
--    • unique (announcement_id, teacher_id): إقرار واحد لكل حساب مهما
--      تعدّد قرّاؤه (مالك + أعضاء) ومهما تكرر الفتح.
--    • user_id: من قرأ فعلياً أول مرة (تدقيق خفيف) — set null عند حذف
--      المستخدم حتى لا يمنع حذف مستخدمٍ حذفَ الإقرار مع حسابه.
-- ---------------------------------------------------------------------------
create table public.platform_announcement_reads (
  id              uuid primary key default gen_random_uuid(),
  announcement_id uuid not null
                  references public.platform_announcements (id) on delete cascade,
  teacher_id      uuid not null
                  references public.teachers (id) on delete cascade,
  user_id         uuid references auth.users (id) on delete set null,
  read_at         timestamptz not null default now(),
  unique (announcement_id, teacher_id)
);

create index platform_announcement_reads_announcement_idx
  on public.platform_announcement_reads (announcement_id);

alter table public.platform_announcement_reads enable row level security;

revoke all on public.platform_announcement_reads from public, anon, authenticated;
grant select, insert on public.platform_announcement_reads to authenticated;

create policy platform_announcement_reads_member_select
  on public.platform_announcement_reads
  for select
  using (
    public.is_teacher_owner(teacher_id)
    or public.is_teacher_member(teacher_id)
  );

create policy platform_announcement_reads_member_insert
  on public.platform_announcement_reads
  for insert
  with check (
    user_id = auth.uid()
    and (
      public.is_teacher_owner(teacher_id)
      or public.is_teacher_member(teacher_id)
    )
  );

create policy platform_announcement_reads_admin_select
  on public.platform_announcement_reads
  for select
  using (public.is_platform_admin());

-- ---------------------------------------------------------------------------
-- 2) إقرار القراءة — مسار كتابة المدرس الوحيد
--    • يحلّ كل حسابات المتصل (يملكها أو عضو نشط فيها، غير المحذوفة
--      ناعماً) ويُقرّ لها جميعاً: صفحة الإعلانات بلا مبدّل حسابات في
--      هذا المسار (platform_announcements_for_me نفسها منصة-عامة)،
--      فالإعلان المعروض قُرئ باسم كل حسابات القارئ.
--    • إعلان غير منشور بعد (published_at مستقبلي) أو غير موجود:
--      'announcement not found' — لا إقرار على ما لم يُعرض أصلاً.
--    • idempotent: on conflict do nothing — إعادة الفتح لا تغيّر
--      read_at الأول ولا تضيف صفوفاً.
-- ---------------------------------------------------------------------------
create or replace function public.mark_announcement_read(
  p_announcement_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid := auth.uid();
  v_workspaces uuid[];
begin
  if v_uid is null then
    raise exception 'not authenticated';
  end if;

  select coalesce(array_agg(x.teacher_id), '{}'::uuid[])
    into v_workspaces
  from (
    select t.id as teacher_id
    from public.teachers t
    where t.owner_user_id = v_uid
      and t.deleted_at is null
    union
    select m.teacher_id
    from public.teacher_members m
    join public.teachers t on t.id = m.teacher_id
    where m.user_id = v_uid
      and m.status = 'active'
      and t.deleted_at is null
  ) x;

  if coalesce(array_length(v_workspaces, 1), 0) = 0 then
    raise exception 'not authorized';
  end if;

  if p_announcement_id is null
     or not exists (
       select 1 from public.platform_announcements a
       where a.id = p_announcement_id
         and a.published_at <= now()
     ) then
    raise exception 'announcement not found';
  end if;

  insert into public.platform_announcement_reads
    (announcement_id, teacher_id, user_id)
  select p_announcement_id, unnest(v_workspaces), v_uid
  on conflict (announcement_id, teacher_id) do nothing;

  return true;
end $$;

revoke execute on function public.mark_announcement_read(uuid) from public, anon;
grant execute on function public.mark_announcement_read(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- 3) عدّادات القراءة للأدمن — لكل إعلان: كم حساباً قرأه، ومن أصل كم
--    حساباً قائماً (غير محذوف ناعماً). سقف 100 إعلان أحدث أولاً —
--    نفس سقف platform_announcements_list حتى تتطابق القائمتان.
-- ---------------------------------------------------------------------------
create or replace function public.platform_announcement_stats()
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if not public.is_platform_admin() then
    raise exception 'not authorized';
  end if;

  return jsonb_build_object(
    'total_teachers',
      (select count(*) from public.teachers t where t.deleted_at is null),
    'announcements', coalesce((
      select jsonb_agg(row_to_json(s) order by s.published_at desc, s.created_at desc)
      from (
        select
          a.id as announcement_id,
          (select count(*) from public.platform_announcement_reads r
           where r.announcement_id = a.id) as reads_count,
          a.published_at,
          a.created_at
        from public.platform_announcements a
        order by a.published_at desc, a.created_at desc
        limit 100
      ) s
    ), '[]'::jsonb)
  );
end $$;

revoke execute on function public.platform_announcement_stats() from public, anon;
grant execute on function public.platform_announcement_stats() to authenticated;

commit;

-- ============================================================================
-- نهاية 0118 — جدول جديد: platform_announcement_reads | دوال:
-- mark_announcement_read / platform_announcement_stats.
-- ⚠️ غير مطبّقة على الإنتاج — التطبيق عند تجميد فيز 2 + بوابة QA فقط.
-- ============================================================================
