// ===========================================================================
// الفواتير — مشترك داخلي بين وحدات api*: أعمدة جدول الدفعات كما في المخطط
// حرفياً، تستعملها القراءات (apiQueries) وكتابات الدفعات (apiPayments).
// (فُصل من api.ts — برنامج الكود النظيف 2026-11-27، نمط COD-2)
// ===========================================================================

export const PAY_COLS =
  'id, teacher_id, invoice_id, amount, method, paid_on, receipt_no, reverses_payment_id, voided, created_at, idempotency_key'
