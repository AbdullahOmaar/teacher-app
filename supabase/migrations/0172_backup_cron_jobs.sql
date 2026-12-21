-- 0172_backup_cron_jobs.sql
-- back-port (2026-12-21): وظيفتا pg_cron بتاعتا النسخ والتنبيه موجودتان على
-- برودكشن مستر فقط. النص منسوخ حرفيًا من cron.job على production.
-- السر بيُقرأ من Supabase Vault (mister_backup_run_secret) — مفيش أي سر مكتوب هنا.
-- idempotent: نفس نمط المشروع (0015/0094/0097/0132) — إلغاء الجدولة بالاسم ثم إعادة إنشائها.
begin;

select cron.unschedule('mister-backup-pgcron')
where exists (select 1 from cron.job where jobname = 'mister-backup-pgcron');

select cron.schedule(
  'mister-backup-pgcron',
  '0 3 * * *',
  $job$
  select net.http_post(
    url := 'https://cxnbhixbcpjlqjejalhb.supabase.co/functions/v1/backup-run',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-backup-secret', coalesce((select decrypted_secret from vault.decrypted_secrets where name = 'mister_backup_run_secret'), '')
    ),
    body := jsonb_build_object('mode', 'backup', 'source', 'pg_cron'),
    timeout_milliseconds := 600000
  );
  $job$
);

select cron.unschedule('mister-backup-stale-alert')
where exists (select 1 from cron.job where jobname = 'mister-backup-stale-alert');

select cron.schedule(
  'mister-backup-stale-alert',
  '10 */12 * * *',
  $job$select public.backup_alert_tick()$job$
);

commit;
