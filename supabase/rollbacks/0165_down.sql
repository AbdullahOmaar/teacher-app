-- ============================================================================
-- rollback 0165 — إزالة إلغاء روابط البوابة عند تغيير رقم ولي الأمر
-- (يرجّع السلوك السابق: 0161 بيزامن الهوية ويقطع الجلسات فقط)
-- ============================================================================
begin;

drop trigger if exists students_guardian_links_revoke_trg on public.students;
drop function if exists public.students_revoke_guardian_links_on_phone_change();

commit;
