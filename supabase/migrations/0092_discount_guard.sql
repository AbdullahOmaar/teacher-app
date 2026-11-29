-- ============================================================================
-- 0092 — حارس الخصم خادمياً (MR-D43 — جولة رفعت 2، وأعيد تأكيده حياً من
-- ذراع المراجعة المستقلة وجولة رفعت 3 على بناء 853a0ea7): خصم 400ج على
-- فاتورة 300ج اتقبل — من الواجهة قُصّ بصمت عند قيمة البند الأساسي
-- (clampedDiscount) فصارت الفاتورة صفراً و«مسددة» بلا أي دفعة، ومن
-- الـAPI الخام (إدراج بند خصم −400 مباشرة في invoice_lines) صار
-- الإجمالي −100 و is_paid = true، لأن view ‏invoice_balances يحسب
-- «مسددة» عند الرصيد ≤ 0 ولا يوجد أي حارس على مجموع بنود الفاتورة.
-- حارس العميل وحده لا يكفي (نفس درس 0078 في الدفعات): أي إدراج
-- مباشر يتجاوزه.
--
-- أين يعيش الخصم في المخطط: بند في invoice_lines بـ
-- line_type = 'discount' ومبلغ سالب (0001: «قد يكون سالباً (خصم /
-- تسوية)»). إجمالي الفاتورة = مجموع بنودها حصراً — فحارس على مجموع
-- البنود عند كل كتابة يحكم كل مسارات الكتابة بلا استثناء: إصدار
-- الفواتير (إدراج جماعي أو فردي)، تسوية الحضور (بنود adjustment)،
-- استعادة النسخ الاحتياطي (إدراج جماعي لكل جدول)، وأي إدراج/تعديل/
-- حذف مباشر عبر الـAPI.
--
-- آليتان:
-- ١) تريجر BEFORE INSERT/UPDATE/DELETE على invoice_lines:
--    (أ) يرفض بند خصم بمبلغ موجب برسالة عربية صريحة — بند discount
--        موجب هو «خصم سالب القيمة» بلغة الواجهة (خصم −50)، وكان
--        يُبتلع بصمت من العميل (Math.max في الشيت — Zain P6-2)؛
--    (ب) يقفل صف الفاتورة الأم (SELECT … FOR UPDATE) فيُسرّع كتابات
--        البنود المتزامنة على نفس الفاتورة: بلا القفل تستطيع معاملتان
--        متزامنتان اجتياز فحص المجموع المؤجل كلٌّ على حدة (نفس
--        السباق الذي أغلقه 0078 في الدفعات).
-- ٢) تريجر قيد مؤجل (CONSTRAINT TRIGGER … DEFERRABLE INITIALLY
--    DEFERRED) AFTER INSERT/UPDATE/DELETE على invoice_lines: عند
--    نهاية المعاملة يعيد حساب مجموع بنود كل فاتورة متأثرة، وأي
--    إجمالي سالب يُرفض برسالة «الخصم أكبر من إجمالي الفاتورة».
--    التأجيل مقصود: الإدراج الجماعي لبنود فاتورة واحدة (أساس + خصم
--    في طلب واحد، أو استعادة نسخة احتياطية بترتيب صفوف اعتباطي)
--    يُقيَّم بحالته النهائية لا بترتيب الصفوف داخل المعاملة.
--
-- حدود موثقة (لا تغيير سلوك خارجها):
-- • إجمالي صفر مسموح: خصم مساوٍ لقيمة الفاتورة تماماً إعفاء كامل
--   مشروع — الرفض للإجمالي السالب فقط.
-- • لا أثر رجعي: فواتير قائمة بإجمالي سالب (حالات اختبار على الديمو)
--   تبقى كما هي — التريجران يحكمان الكتابات الجديدة فقط، وتطبيق
--   المهاجرة لا يفحص الصفوف القائمة.
-- • إلغاء الفاتورة (0086) لا يمسّ البنود أصلاً فلا يتأثر، وحارس
--   الدفع الزائد (0078) لا يُمسّ — هذا الحارس لمسار الخصم فقط.
-- • حذف كل بنود فاتورة دفعة واحدة (مسح/استعادة/حذف حساب متسلسل)
--   مجموعها صفر بعد الحذف فيمر؛ أما حذف بند أساسي وحده تاركاً خصماً
--   أكبر من الباقي فيُرفض — هو نفس الانتهاك.
-- • الدالتان ليستا security definer (نمط 0078): لا تُستدعيان إلا عبر
--   التريجر عند كتابة مقيّدة أصلاً بسياسات RLS (المالية للمالك فقط)،
--   ولا تُرجعان أي بيانات ولا تعدّلان إلا بالرفض (RAISE).
-- ============================================================================

-- ── ١) حارس الكتابة: إشارة بند الخصم + قفل صف الفاتورة ────────────────────
create or replace function public.invoice_line_write_guard()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
declare
  v_invoice_id uuid;
  v_found boolean;
begin
  -- بند خصم بمبلغ موجب = خصم سالب القيمة — رفض صريح لا تجاهل صامت.
  if tg_op in ('INSERT', 'UPDATE')
     and new.line_type = 'discount' and new.amount > 0 then
    raise exception 'قيمة الخصم لا يمكن أن تكون سالبة';
  end if;

  -- قفل صف الفاتورة الأم: يُسرّع كتابات البنود المتزامنة على نفس
  -- الفاتورة حتى يرى فحص المجموع المؤجل حالة من سبقه كاملة.
  -- غياب الصف (حذف متسلسل جارٍ في نفس المعاملة) = تخطٍّ صامت:
  -- قيد المفتاح الخارجي يحكم الإدراج اليتيم أصلاً.
  v_invoice_id := coalesce(new.invoice_id, old.invoice_id);
  if v_invoice_id is not null then
    select true into v_found
      from public.invoices
      where id = v_invoice_id
      for update;
  end if;

  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_invoice_lines_write_guard on public.invoice_lines;
create trigger trg_invoice_lines_write_guard
  before insert or update or delete on public.invoice_lines
  for each row execute function public.invoice_line_write_guard();

-- ── ٢) حارس الإجمالي: مجموع بنود الفاتورة لا ينزل تحت صفر أبداً ───────────
create or replace function public.check_invoice_total_not_negative()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
declare
  v_invoice_id uuid;
  v_total numeric(12,2);
begin
  v_invoice_id := coalesce(new.invoice_id, old.invoice_id);
  if v_invoice_id is not null then
    select coalesce(sum(amount), 0) into v_total
      from public.invoice_lines
      where invoice_id = v_invoice_id;
    if v_total < 0 then
      raise exception 'الخصم أكبر من إجمالي الفاتورة';
    end if;
  end if;

  -- نقل بند لفاتورة أخرى (لا يحدث من التطبيق): الفاتورة القديمة
  -- تُفحص أيضاً حتى لا يترك النقل إجماليها سالباً.
  if tg_op = 'UPDATE' and old.invoice_id is distinct from new.invoice_id then
    select coalesce(sum(amount), 0) into v_total
      from public.invoice_lines
      where invoice_id = old.invoice_id;
    if v_total < 0 then
      raise exception 'الخصم أكبر من إجمالي الفاتورة';
    end if;
  end if;

  return null;
end;
$$;

drop trigger if exists trg_invoice_lines_total_not_negative on public.invoice_lines;
create constraint trigger trg_invoice_lines_total_not_negative
  after insert or update or delete on public.invoice_lines
  deferrable initially deferred
  for each row execute function public.check_invoice_total_not_negative();
