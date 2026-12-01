-- ===========================================================================
-- 0109 — حلّ الحساب برقم التليفون (بند مالك 2026-12-01 رقم 24)
--
-- إضافة عضو للفريق بقت بثلاث طرق: البريد (دعوة قائمة) · اليوزرنيم
-- (0104) · رقم التليفون (المهاجرة دي). الدالة مرآة 0104 بالعقد نفسه:
-- ‏{found, account_id, display_name, handle} — والحلّ داخلي بالكامل:
-- الـUUID ما بيظهرش في أي واجهة أبداً (مكانه الوحيد أدمن المنصة).
--
-- المطابقة على الرقم مُطبَّعاً على الجهتين: أرقام عربية/مشرقية →
-- لاتينية، حذف أي حرف غير رقمي، شيل بادئة ‏0020/20 الدولية، وإرجاع
-- الصفر الأول لو الرقم الوطني ناقصه. أكتر من حساب بنفس الرقم =
-- ‏found:false (لا اختيار صامت بين حسابين). مصادق فقط — الزائر
-- ممنوع تماماً (الدالة بترجع معرّف حساب: سطح حسّاس بالتصميم).
-- ===========================================================================

create or replace function public.find_account_by_phone(p_phone text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public', 'extensions'
as $$
declare
  v_digits text;
  v_count int;
  v_row record;
begin
  -- تطبيع المدخلات: أرقام عربية/مشرقية → لاتينية ثم أرقام فقط
  v_digits := translate(coalesce(p_phone, ''),
                        '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹',
                        '01234567890123456789');
  v_digits := regexp_replace(v_digits, '\D', '', 'g');
  if left(v_digits, 4) = '0020' then
    v_digits := substr(v_digits, 5);
  elsif left(v_digits, 2) = '20' and length(v_digits) = 12 then
    v_digits := substr(v_digits, 3);
  end if;
  if length(v_digits) = 10 and left(v_digits, 1) = '1' then
    v_digits := '0' || v_digits;
  end if;

  if length(v_digits) < 11 then
    return jsonb_build_object('found', false);
  end if;

  select count(*)
    into v_count
    from public.teachers t
   where t.deleted_at is null
     and t.phone is not null
     and (
       select regexp_replace(
                translate(t.phone,
                          '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹',
                          '01234567890123456789'),
                '\D', '', 'g')
     ) in (
       v_digits,
       -- صيغ مخزّنة محتملة: دولي بلا + / بصفر وطني ناقص
       '20' || v_digits,
       '0020' || v_digits,
       substr(v_digits, 2)
     );

  if v_count <> 1 then
    return jsonb_build_object('found', false);
  end if;

  select t.owner_user_id as account_id, t.display_name, t.handle
    into v_row
    from public.teachers t
   where t.deleted_at is null
     and t.phone is not null
     and (
       select regexp_replace(
                translate(t.phone,
                          '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹',
                          '01234567890123456789'),
                '\D', '', 'g')
     ) in (v_digits, '20' || v_digits, '0020' || v_digits, substr(v_digits, 2))
   limit 1;

  return jsonb_build_object(
    'found', true,
    'account_id', v_row.account_id,
    'display_name', v_row.display_name,
    'handle', v_row.handle);
end;
$$;

revoke all on function public.find_account_by_phone(text) from public;
revoke execute on function public.find_account_by_phone(text) from anon;
grant execute on function public.find_account_by_phone(text) to authenticated;
