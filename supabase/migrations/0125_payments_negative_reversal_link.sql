-- ===========================================================================
-- 0125 — الدفعة السالبة تستلزم رابط إلغاء (جولة بوس الداخلية 2026-12-04
-- — BR2-D01). مهاجرة 0089 فرضت القاعدة على مستوى المنطق، لكن قيد
-- القاعدة الفعلي على payments ظل (amount <> 0) فقط، فبقي مسار تسرب:
-- صف سالب بلا reverses_payment_id (موثّق حيًا في الديمو: صف واحد).
--
-- القيد الجديد: amount > 0 OR reverses_payment_id IS NOT NULL.
-- يُضاف NOT VALID عمدًا: يُفرض فورًا على أي إدراج/تحديث جديد، ولا
-- يفحص الصفوف القائمة — الصف السالب اليتيم القائم يُنقّى بقرار
-- بيانات منفصل (ربطه بإلغائه الصحيح أو تصحيحه) ثم يُشغَّل
-- VALIDATE CONSTRAINT في خطوة لاحقة موثقة.
-- ===========================================================================

alter table public.payments
  add constraint payments_negative_requires_reversal
  check (amount > 0 or reverses_payment_id is not null) not valid;

comment on constraint payments_negative_requires_reversal on public.payments is
  'BR2-D01 (0125): أي دفعة سالبة لازم تكون إلغاءً مربوطًا بدفعته الأصلية — NOT VALID حتى تنقية الصف اليتيم القائم ثم التحقق.';
