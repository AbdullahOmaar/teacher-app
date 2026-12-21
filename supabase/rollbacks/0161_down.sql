-- 0161_down — إرجاع مزامنة هوية ولي الأمر
-- يرجّع الحالة اللي قبل 0161 بالحرف: مفيش trigger ومفيش دالة.
-- آمن يتنفّذ أكتر من مرة (if exists).
begin;
drop trigger if exists students_guardian_identity_sync on public.students;
drop function if exists public.students_sync_guardian_identity();
commit;
