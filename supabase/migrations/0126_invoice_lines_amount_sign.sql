-- ===========================================================================
-- 0126 — إشارة مبلغ سطر الفاتورة بحسب نوعه (جولة بوس الداخلية
-- 2026-12-04 — BR2-D03). جدول invoice_lines كان بلا أي قيد مبلغ
-- (بينما payments/expenses/groups مقيدة كلها). التحقق الحي قبل
-- كتابة القيد: كل السطور السالبة القائمة من نوع discount حصرًا،
-- وكل سطور base غير سالبة — فالقيد يمر على البيانات القائمة كما هي:
--   discount   → amount <= 0 (سطر خصم)
--   base       → amount >= 0
--   adjustment → بلا قيد إشارة (تصحيح يدوي قد يكون بالاتجاهين)
-- ===========================================================================

alter table public.invoice_lines
  add constraint invoice_lines_amount_sign_by_type
  check (
    (line_type = 'discount' and amount <= 0)
    or (line_type = 'base' and amount >= 0)
    or (line_type = 'adjustment')
  );

comment on constraint invoice_lines_amount_sign_by_type on public.invoice_lines is
  'BR2-D03 (0126): إشارة مبلغ السطر مقيدة بنوعه — الخصم سالب/صفر، والأساسي موجب/صفر، والتعديل حر الاتجاه.';
