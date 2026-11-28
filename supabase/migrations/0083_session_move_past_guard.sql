-- ============================================================================
-- 0083 — حارس نقل الحصة للماضي خادمياً (MR-D20 — عيب زين دفعة 5ب):
-- «نقل حصة» قبل نقل حصة لـ2020-01-01 وقال «تم» على بناء الديمو، لأن
-- حارس العميل الوحيد كان غائباً أصلاً: moveSession() لم يفحص التاريخ
-- إطلاقاً. هذه المهاجرة هي الضمان الصلب: trigger قبل INSERT/UPDATE
-- على sessions يرفض أي نقل لتاريخ ماضٍ — بما فيه الإدراج المباشر في
-- الجدول عبر الـ API.
--
-- الدلالات (مرآة حارس العميل في moveSession — لازم يتفقا):
-- • النقل = إنشاء نسخة kind='moved' (حصة regular) أو تعديل تاريخ صف
--   extra/moved نفسه. التريجر يحكم المسارين: إدراج kind='moved'
--   بتاريخ ماضٍ مرفوض، وتغيير session_date إلى ماضٍ بتحديث مرفوض.
-- • التوليد (generate_group_sessions + 0022) يدخل regular بتاريخ ماضٍ
--   بالتصميم (أفق الفصل — حكم مدير 2026-11-28 في قضية الـ27 حصة):
--   الإدراج لا يمسّ regular أبداً، والتحديث لا يمسّ تغيير الحالة
--   (إلغاء/استرجاع) ولا تعديل الوقت وحده.
-- • حصة إضافية (extra) في الماضي مسموحة بالإدراج — تسجيل رجعي لحصة
--   أُعطيت فعلاً (مثال: تعويض أمس يُسجَّل اليوم)؛ المنع يخص النقل فقط.
--
-- حدود موثقة (لا تغيير سلوك خارجها):
-- • لا أثر رجعي: الحصة المنقولة لـ2020-01-01 الموجودة أصلاً على
--   الديمو (حالة اختبار زين) تبقى كما هي — التريجر يحكم الكتابات
--   الجديدة فقط.
-- • تصحيح تاريخ حصة ماضية إلى ماضٍ آخر مرفوض أيضاً: التطبيق لا يملك
--   مسار «تصحيح تاريخ» منفصلاً عن النقل — أي تغيير تاريخ لماضٍ هو
--   نقل لماضٍ بالتعريف.
-- • رسالة الرفض علّامة ثابتة (session_move_to_past) يطابقها العميل
--   ليترجمها للعربية — النص الخام لا يصل للمستخدم أبداً.
--
-- لماذا الدالة ليست security definer (نمط set_updated_at في 0001
-- ونمط 0078): الدالة لا تُستدعى إلا عبر الـtrigger عند كتابة في
-- sessions — وهي كتابة مقيَّدة أصلاً بسياسات RLS (مالك الحصة فقط) —
-- ولا تقرأ أي جدول ولا تُرجع أي بيانات ولا تعدّل إلا الصف الجاري
-- (RETURN NEW أو RAISE). لا منح تنفيذ إضافي ولا أسرار.
-- ============================================================================

create or replace function public.reject_session_move_to_past()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if tg_op = 'INSERT' then
    -- نقل حصة regular يُنشئ نسخة kind='moved': تاريخها الماضٍ مرفوض.
    -- التوليد (regular) وحصة إضافية (extra) بتاريخ ماضٍ يمران.
    if new.kind = 'moved' and new.session_date < CURRENT_DATE then
      raise exception 'session_move_to_past' using errcode = 'check_violation';
    end if;
    return new;
  end if;
  -- UPDATE: رفض تغيير التاريخ إلى ماضٍ فقط. تعديل الوقت أو الحالة
  -- (إلغاء/استرجاع) لا يمسّ التاريخ فلا يُحجَب. المسار الوحيد الذي
  -- يغيّر session_date في التطبيق هو نقل extra/moved (moveSession).
  if new.session_date < CURRENT_DATE
    and new.session_date is distinct from old.session_date then
    raise exception 'session_move_to_past' using errcode = 'check_violation';
  end if;
  return new;
end;
$$;

drop trigger if exists trg_sessions_no_move_to_past on public.sessions;
create trigger trg_sessions_no_move_to_past
  before insert or update on public.sessions
  for each row execute function public.reject_session_move_to_past();
