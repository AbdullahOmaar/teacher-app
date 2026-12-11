-- ============================================================================
-- 0142 — OS-18: إدارة الطلاب والتسجيلات للمالك وحده (قرار المالك 2026-12-11)
-- ----------------------------------------------------------------------------
--   البند: «أمان الوصول: RLS + روابط أولياء» — الخطر المفتوح كان أن المساعد
--   يملك can_manage_students فيقدر يضيف/يعدّل/يحذف الطلاب والتسجيلات.
--   القرار: المساعد لا يأخذها إطلاقاً؛ المالك وحده.
--
--   طبقتان:
--     ١) فرض في member_has_permission: أي طلب لهذه الصلاحية من صف عضوية
--        دوره assistant يُرجع false مهما كان محتوى permissions. كل سياسات
--        RLS وكل دوال create_student/import_students تمر من هنا، فالفرض
--        يشمل القراءة والكتابة والدوال معاً.
--     ٢) تنظيف البيانات القائمة: حذف المفتاح من صفوف المساعدين حتى لا يبقى
--        في الصف ما يخالف القرار (وتختفي آثاره من أي كود يقرأ الصف مباشرة).
--
--   سلوك المالك بلا تغيير حرفياً: شرط الدور يمرّ له، ويبقى فحص permissions
--   كما هو (لا توسيع ولا تقليص).
-- ============================================================================

create or replace function public.member_has_permission(p_teacher_id uuid, p_perm text)
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from public.teacher_members m
    join public.teachers t on t.id = m.teacher_id
    where m.teacher_id = p_teacher_id
      and m.user_id = auth.uid()
      and m.status = 'active'
      and (m.role = 'owner' or p_perm <> 'can_manage_students')
      and coalesce(m.permissions ->> p_perm, 'false') = 'true'
      and t.deleted_at is null
  ) $$;

-- تنظيف: لا مفتاح can_manage_students في صف مساعد
update public.teacher_members
   set permissions = permissions - 'can_manage_students'
 where role = 'assistant'
   and permissions ? 'can_manage_students';
