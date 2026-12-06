-- ============================================================================
-- 0136 — سياسة INSERT لـ push_digest_log (متابعة #345)
-- ----------------------------------------------------------------------------
-- السياق: #345 (0135) منحت push_digest_log قراءةً فقط — العميل يستورده
-- (INSERT) في النسخة الاحتياطية (apiBackup.ts — .from('push_digest_log')
-- .insert(payload))، لكن لم تكن توجد سياسة INSERT عليه إطلاقاً
-- (push_digest_log_owner_select فقط) فمنح INSERT حينها ما كان ليغيّر
-- شيئاً (RLS يرفض الإدراج). هذه المهاجرة تكمل المتابعة الموثقة في
-- جسم #345 واختبار 0135 (القسم 3).
--
-- السياسة: المالك أو عضو نشط في السنتر فقط — نمط 0118 member_insert.
-- teacher_id في صف الاستيراد هو دائماً المدرّس المستورِد
-- (toInsertRow في apiBackup.ts يعيد ربطه) فلا إدراج عبر السناتر.
-- الكتابة النظامية (دالة الملخص security definer في 0015) لا تتأثر:
-- دوال security definer تتجاوز RLS أصلاً.
--
-- المنح: 0135 منحت SELECT فقط؛ الإدراج المباشر كمصرّح يحتاج INSERT
-- grant أيضاً — بلا grant يرفض PostgREST الإدراج بـ 42501 قبل وصول
-- RLS أصلاً. anon مسحوب منه كل شيء صراحةً (درس فئة #12: سحب PUBLIC
-- وحده يترك anon — انظر PR #22 في اوس).
-- الإصلاح idempotent: revoke + grant (idempotent بطبيعتهما) و
-- drop policy if exists قبل create policy (نمط 0077/0079).
-- ============================================================================

-- --- المنح: SELECT موجود من 0135؛ أضف INSERT للمستورِد المصادق ---
revoke all on public.push_digest_log from public, anon;
grant select, insert on public.push_digest_log to authenticated;

-- --- السياسة: إدراج المالك أو العضو النشط في سنتره فقط ---
drop policy if exists push_digest_log_member_insert on public.push_digest_log;
create policy push_digest_log_member_insert on public.push_digest_log
  for insert
  with check (
    public.is_teacher_owner(teacher_id)
    or public.is_teacher_member(teacher_id)
  );
