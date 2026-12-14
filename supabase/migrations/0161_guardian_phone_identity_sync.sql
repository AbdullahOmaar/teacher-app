-- 0161 — QA #8: تغيير رقم ولي الأمر من شاشة المدرس لازم يلغي صلاحية الرقم القديم
-- ---------------------------------------------------------------------------
-- العَرَض (جولة زين ١٤ ديسمبر، بناء index-C7CYrDzZ.js):
--   بعد تغيير موبايل ولي الأمر، الدخول بالرقم القديم ظل شغّالًا، والجديد بلا وصول.
-- السبب: شاشة الطالب تكتب students.guardian_phone فقط، وبوابة ولي الأمر
--   تبني هوية الدخول على guardians.phone / portal_accounts.username / portal_identities.phone
--   وكلها كانت تبقى على الرقم القديم.
-- الإصلاح: تريجر على students.guardian_phone يزامن الثلاثة ويلغي الجلسات المفتوحة.
-- تحقق حي على الديمو (١٤ ديسمبر ٢٠٢٦): قبل → القديم نجح والجديد فشل؛ بعد → القديم فشل والجديد نجح.
-- ---------------------------------------------------------------------------
create or replace function public.students_sync_guardian_identity()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'extensions'
as $fn$
declare
  v_old text := regexp_replace(coalesce(OLD.guardian_phone, ''), '\D', '', 'g');
  v_new text := regexp_replace(coalesce(NEW.guardian_phone, ''), '\D', '', 'g');
  r record;
  v_existing uuid;
  v_ident uuid;
  v_clash uuid;
  v_acct uuid;
begin
  if v_new = '' or v_new = v_old then
    return NEW;
  end if;
  for r in
    select g.id from public.guardians g
      join public.guardian_students gs on gs.guardian_id = g.id
     where gs.student_id = NEW.id and g.teacher_id = NEW.teacher_id
  loop
    for v_acct in select id from public.portal_accounts where guardian_id = r.id loop
      update public.portal_sessions set revoked_at = now()
       where account_id = v_acct and revoked_at is null;
    end loop;
    select id into v_ident from public.portal_identities
      where role = 'guardian' and phone = v_old limit 1;
    if v_ident is not null then
      select id into v_clash from public.portal_identities
        where role = 'guardian' and phone = v_new and id <> v_ident limit 1;
      if v_clash is null then
        update public.portal_identities set phone = v_new, updated_at = now() where id = v_ident;
      else
        update public.portal_identities
           set phone = null,
               password_hash = crypt(gen_random_uuid()::text, gen_salt('bf')),
               updated_at = now()
         where id = v_ident;
      end if;
    end if;
    select id into v_existing from public.guardians
      where teacher_id = NEW.teacher_id and regexp_replace(phone, '\D', '', 'g') = v_new limit 1;
    if v_existing is not null and v_existing <> r.id then
      insert into public.guardian_students (teacher_id, guardian_id, student_id, relationship)
        select NEW.teacher_id, v_existing, NEW.id, gs.relationship
          from public.guardian_students gs
         where gs.guardian_id = r.id and gs.student_id = NEW.id
        on conflict do nothing;
      delete from public.guardian_students where guardian_id = r.id and student_id = NEW.id;
      if not exists (select 1 from public.guardian_students where guardian_id = r.id) then
        delete from public.guardians where id = r.id;
      end if;
    else
      update public.guardians set phone = v_new, updated_at = now() where id = r.id;
      update public.portal_accounts pa
         set username = v_new, updated_at = now()
       where pa.guardian_id = r.id and pa.role = 'guardian'
         and not exists (
           select 1 from public.portal_accounts pa2
            where pa2.teacher_id = NEW.teacher_id and pa2.username = v_new and pa2.id <> pa.id
         );
    end if;
  end loop;
  return NEW;
end $fn$;
drop trigger if exists students_guardian_identity_sync on public.students;
create trigger students_guardian_identity_sync
after update of guardian_phone on public.students
for each row execute function public.students_sync_guardian_identity();
