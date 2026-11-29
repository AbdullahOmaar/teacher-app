-- ============================================================================
-- 0093 — invoice_balances: تجميع المدرّس أولاً (P-03 — خطة الأداء PR-02):
-- المشكلة: الـview كان يجمّع invoice_lines وpayments كاملين (كل المدرسين)
-- في subquery بلا teacher_id قبل الـjoin — ففلتر teacher_id على الـview
-- ما كان يوصل للتجميع أبداً، وكل قراءة أرصدة كانت تعيد تجميع بيانات
-- المنصة كلها (التدقيق: P-03؛ نقاط القراءة الخمس كلها بتفلتر teacher_id).
--
-- الحل: تجميع LATERAL لكل فاتورة — الـplanner يفلتر invoices بالمدرس
-- أولاً، وبعدها lookup واحد على الفهرس لكل فاتورة:
--   invoice_lines_invoice_idx (invoice_id) + payments_invoice_idx (invoice_id)
-- فالشغل بقى متناسباً مع فواتير المدرس مش مع بيانات المنصة.
--
-- الدليل (characterization قبل التغيير — work/pr02_characterization.json):
-- • قبل: HashAggregate على Seq Scan كامل لـinvoice_lines (146 صفاً) +
--   Seq Scan كامل لـpayments (85 صفاً) لكل قراءة — Execution ~371ms.
-- • مرشح LATERAL (تجربة EXPLAIN قبل كتابة المهاجرة): Index Scan على
--   الفهرسين (loops=134 — بعدد فواتير المدرس بس) — Execution 1.375ms.
-- • تجربة بديلة مرفوضة: subquery بـjoin على invoices + group by
--   (invoice_id, teacher_id) — الـplanner ما دفعش الفلتر جواها
--   (Seq Scan على 146 سطراً لسه) — فاترفضت بالأرقام.
--
-- بلا تغيير واجهة: نفس اسم الـview + نفس الأعمدة الاثني عشر بنفس
-- الترتيب + نفس دلالات الملغاة (تصفّر) + security_invoker — فكل نقاط
-- القراءة الخمس (هوم/تنبيهات/معرّضون/فواتير/تحليلات) والدوال اللي
-- بتقرأ الـview من داخل قاعدة البيانات تشتغل بلا أي تغيير كود.
-- ‏student_balances (view فوق invoice_balances) بيستفيد تلقائياً.
-- ‏student_attendance_stats مش محتاجة تغيير: teacher_id في الـGROUP BY
-- أصلاً والفلتر بيوصل للمسح، وفهرس attendance_teacher_idx موجود
-- (الـplanner بيختار Seq Scan على 550 صفاً — وهيستخدم الفهرس عند الكبر).
--
-- ‏Rollback: إعادة تعريف الـview بالتعريف القديم (0086) — محفوظ كاملاً
-- في تعليق آخر الملف + في نص الـPR.
-- ============================================================================

create or replace view public.invoice_balances with (security_invoker = true) as
select
  i.id as invoice_id,
  i.teacher_id,
  i.student_id,
  i.group_id,
  i.period_month,
  case when i.status = 'voided' then 0 else coalesce(l.total, 0) end as total,
  case when i.status = 'voided' then 0 else coalesce(p.paid, 0) end as paid,
  case when i.status = 'voided' then 0
    else coalesce(l.total, 0) - coalesce(p.paid, 0) end as balance,
  (case when i.status = 'voided' then 0
    else coalesce(l.total, 0) - coalesce(p.paid, 0) end) <= 0 as is_paid,
  i.status,
  i.voided_at,
  i.void_reason
from public.invoices i
left join lateral (
  select sum(amount) as total
  from public.invoice_lines
  where invoice_id = i.id
) l on true
left join lateral (
  select sum(amount) as paid
  from public.payments
  where invoice_id = i.id
) p on true;

-- ── Rollback (تعريف 0086 — للرجوع فقط) ────────────────────────────────────
-- create or replace view public.invoice_balances with (security_invoker = true) as
-- select
--   i.id as invoice_id,
--   i.teacher_id,
--   i.student_id,
--   i.group_id,
--   i.period_month,
--   case when i.status = 'voided' then 0 else coalesce(l.total, 0) end as total,
--   case when i.status = 'voided' then 0 else coalesce(p.paid, 0) end as paid,
--   case when i.status = 'voided' then 0
--     else coalesce(l.total, 0) - coalesce(p.paid, 0) end as balance,
--   (case when i.status = 'voided' then 0
--     else coalesce(l.total, 0) - coalesce(p.paid, 0) end) <= 0 as is_paid,
--   i.status,
--   i.voided_at,
--   i.void_reason
-- from public.invoices i
-- left join (select invoice_id, sum(amount) as total from public.invoice_lines group by invoice_id) l on l.invoice_id = i.id
-- left join (select invoice_id, sum(amount) as paid from public.payments group by invoice_id) p on p.invoice_id = i.id;
