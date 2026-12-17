-- 0166 — مؤشر النسخ الاحتياطي «ب» لازم يشترط رفع فعلي على Drive.
--
-- المشكلة (2026-12-17): backup_alert_report() بتقرا
--   max(finished_at) from backup_runs where source='github' and status='success'
-- وفي backup_runs صفوف «github/success» بتتكتب يوميًا (~03:13–04:08Z) بس
-- drive_mister_id و drive_company_id فيها NULL — يعني مفيش رفع على Drive
-- خالص. النتيجة: التقرير بيقول «ب (GitHub Action): شغال — آخر نجاح 16/12 05:13»
-- بينما الـworkflow الحقيقي (production-backup) فاشل من 14/12.
-- مؤشر بيكدب أخطر من مؤشر غايب.
--
-- الإصلاح: مسار «ب» مايتحسبش ناجح إلا لو فيه ملف مرفوع فعلاً على درايف مستر
-- (drive_mister_id is not null). باقي المنطق زي ما هو.
--
-- ملاحظة: الملف ده مش مطبَّق. تطبيقه قرار المالك.

create or replace function public.backup_alert_report()
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'extensions'
as $function$
declare
  v_a timestamptz;
  v_b timestamptz;
  v_a_state text;
  v_b_state text;
  v_st public.backup_alert_state%rowtype;
  v_items jsonb := '[]'::jsonb;
  v_msg text;
begin
  select max(finished_at) into v_a
    from public.backup_runs
   where source = 'pg_cron' and status = 'success';

  -- مسار ب = GitHub Action، ولازم يكون فيه ملف مرفوع على درايف مستر
  select max(finished_at) into v_b
    from public.backup_runs
   where source = 'github' and status = 'success' and drive_mister_id is not null;

  v_a_state := case when (v_a is null or now() - v_a > interval '26 hours') then 'stale' else 'ok' end;
  v_b_state := case when (v_b is null or now() - v_b > interval '26 hours') then 'stale' else 'ok' end;

  insert into public.backup_alert_state(source) values ('pg_cron') on conflict (source) do nothing;
  insert into public.backup_alert_state(source) values ('github') on conflict (source) do nothing;

  select * into v_st from public.backup_alert_state where source = 'pg_cron';
  if v_a_state <> coalesce(v_st.last_reported_state, '')
     or (v_a_state = 'stale' and (v_st.last_report_at is null or now() - v_st.last_report_at >= interval '12 hours')) then
    v_items := v_items || jsonb_build_object(
      'path', 'أ', 'source', 'pg_cron', 'state', v_a_state,
      'last_success', v_a,
      'hours_ago', round(extract(epoch from (now() - v_a)) / 3600.0, 1));
    update public.backup_alert_state set last_reported_state = v_a_state, last_report_at = now() where source = 'pg_cron';
  end if;

  select * into v_st from public.backup_alert_state where source = 'github';
  if v_b_state <> coalesce(v_st.last_reported_state, '')
     or (v_b_state = 'stale' and (v_st.last_report_at is null or now() - v_st.last_report_at >= interval '12 hours')) then
    v_items := v_items || jsonb_build_object(
      'path', 'ب', 'source', 'github', 'state', v_b_state,
      'last_success', v_b,
      'hours_ago', round(extract(epoch from (now() - v_b)) / 3600.0, 1));
    update public.backup_alert_state set last_reported_state = v_b_state, last_report_at = now() where source = 'github';
  end if;

  v_msg := 'أ (bucket/Edge Function): ' || case when v_a_state = 'stale' then 'واقف' else 'شغال' end
        || ' — آخر نجاح: ' || coalesce(to_char(v_a at time zone 'Africa/Cairo', 'YYYY-MM-DD HH24:MI'), 'ولا مرة')
        || ' · ب (GitHub Action): ' || case when v_b_state = 'stale' then 'واقف' else 'شغال' end
        || ' — آخر نجاح: ' || coalesce(to_char(v_b at time zone 'Africa/Cairo', 'YYYY-MM-DD HH24:MI'), 'ولا مرة');

  return jsonb_build_object('message', v_msg, 'report', v_items, 'should_report', jsonb_array_length(v_items) > 0);
end
$function$;
