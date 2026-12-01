-- ===========================================================================
-- 0105 — رفع ملفات PDF للكتب على الصفحة الشخصية (بند مالك 2026-12-01)
--
-- محتوى الصفحة الشخصية (0074) كان روابط خارجية بس — المالك عايز رفع
-- ملفات فعلي، على الأقل PDF للكتب. البند ده بيضيف bucket تخزين عام
-- «teacher-content» مخصص لملفات المحتوى، بسياسات مرآة brand-logos
-- (0008) حرفياً: قراءة عامة (الزائر بيفتح الكتاب من الصفحة العامة)،
-- وكتابة/حذف للمالك بس داخل بادئة معرّفه (owns_storage_prefix —
-- المسار «<teacher_id>/books/<file>.pdf»).
--
-- حدّ الملف 20MB ونوع PDF بس — مفروضين خادمياً هنا (bucket) ومدققين
-- في العميل كمان. الرابط العام الناتج بيتحفظ في external_url القائم
-- لعنصر الكتاب (قيد الرابط https يعدّيه كما هو) — فلا تغيير في جدول
-- المحتوى ولا في RPC الصفحة العامة ولا في العرض.
--
-- تكلفة: bucket على نفس مشروع Supabase الحالي — بلا خدمة جديدة
-- وبلا التزام مدفوع (حدود الخطة الحالية كما هي).
-- ===========================================================================

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'teacher-content',
  'teacher-content',
  true,
  20971520,
  array['application/pdf']
)
on conflict (id) do nothing;

create policy "teacher_content_public_select"
  on storage.objects for select
  using (bucket_id = 'teacher-content');

create policy "teacher_content_owner_insert"
  on storage.objects for insert
  with check (bucket_id = 'teacher-content' and owns_storage_prefix(name));

create policy "teacher_content_owner_update"
  on storage.objects for update
  using (bucket_id = 'teacher-content' and owns_storage_prefix(name))
  with check (bucket_id = 'teacher-content' and owns_storage_prefix(name));

create policy "teacher_content_owner_delete"
  on storage.objects for delete
  using (bucket_id = 'teacher-content' and owns_storage_prefix(name));
