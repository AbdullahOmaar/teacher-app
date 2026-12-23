-- ============================================================================
-- 0165 — تغيير رقم ولي الأمر يلغي روابط بوابة ولي الأمر الحية (QA-3 #1)
-- ----------------------------------------------------------------------------
-- العَرَض (زين، build index--iBD2Iny.js): رابط بوابة ولي أمر قديم فضل
-- صالح بعد تغيير رقم ولي الأمر — يعني صاحب الرابط القديم لسه بيفتح بوابة
-- الطالب (بيانات + إجراءات مالية) رغم إن الرقم اتحوّل لولي أمر تاني.
--
-- السبب: 0161 بيزامن الهوية (guardians.phone / portal_identities /
-- portal_accounts.username) وبيقطع جلسات الدخول، لكنه **مش بيمسّ**
-- guardian_access_tokens — والتوكن ده هو الرابط نفسه.
--
-- الإصلاح هنا على السيرفر (العميل بقى بيلغيها كمان في نفس مسار الحفظ،
-- لكن ده الحارس الحقيقي: أي مسار كتابة — استيراد، مساعد، SQL مباشر —
-- بيلغي الروابط الحية لنفس الطالب لحظة تغيير الرقم).
--
-- ملاحظة تنفيذ: لا يُطبَّق إلا بأمر المالك، ومع 0163/0164.
-- ============================================================================
begin;

create or replace function public.students_revoke_guardian_links_on_phone_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_old text := regexp_replace(coalesce(OLD.guardian_phone, ''), '\D', '', 'g');
  v_new text := regexp_replace(coalesce(NEW.guardian_phone, ''), '\D', '', 'g');
begin
  if v_new = '' or v_new = v_old then
    return NEW;
  end if;
  update public.guardian_access_tokens
     set revoked_at = now()
   where teacher_id = NEW.teacher_id
     and student_id = NEW.id
     and revoked_at is null;
  return NEW;
exception when others then
  -- fail-safe مقصود (زي 0050/0161): إلغاء فاشل لا يكسر حفظ الطالب
  return NEW;
end $$;

revoke execute on function public.students_revoke_guardian_links_on_phone_change()
  from public, anon, authenticated;

drop trigger if exists students_guardian_links_revoke_trg on public.students;
create trigger students_guardian_links_revoke_trg
  after update of guardian_phone on public.students
  for each row execute function public.students_revoke_guardian_links_on_phone_change();

commit;
