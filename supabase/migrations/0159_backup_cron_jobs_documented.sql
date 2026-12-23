-- ============================================================================
-- 0159 — توثيق وظيفتي نسخ الاحتياطي في pg_cron (سكيما فقط — **مش بيتنفذ**)
-- ----------------------------------------------------------------------------
-- المشكلة (جرد 2026-12-13): production فيه وظيفتين pg_cron شغالين
-- ومش معرّفين في أي migration — موجودين في docs/BACKUP.md بس:
--
--   mister-backup-pgcron        '0 3 * * *'   (نسخة يومية 03:00 UTC)
--   mister-backup-stale-alert   '10 * * * *'  (تنبيه لو مفيش نسخة حديثة)
--
-- والاتنين بينادوا Edge Function `backup-run` بـ`net.http_post`،
-- والسر بياخدوه من Supabase Vault (`mister_backup_run_secret`) — عشان
-- كده التعريف بيشتغل في production بس، مش في أي بيئة تانية.
--
-- الهدف هنا: يبقى التعريف **موجود في الريبو** (اللي على production موجود
-- في الريبو)، من غير ما حد يشغّل الملف ده بالغلط.
--
-- ⚠️ **الملف ده مقصود إنه مش يتنفذ تلقائيًا:** مفيش `begin;` — الجسم كله
-- جوه بلوك `do $$ ... $$` بيتوقف قبل أي تنفيذ إلا لو اللي بينفذ غيّر
-- المتغيّر `apply_backup_cron` لـ`on` صريح. السبب إن `cron.schedule`
-- بتستبدل الوظيفة الشغالة، ومش عايزين أي migration runner يلمس
-- النسخ الاحتياطي بالغلط.
--
-- لو احتجت تطبيقها فعلًا (بموافقة صريحة): نفّذ الملف بعد
-- `set app.apply_backup_cron = 'on';` في نفس الجلسة.
--
-- idempotent: `cron.schedule` بنفس الاسم بتستبدل الوظيفة مش تكررها.
-- ============================================================================

do $doc$
begin
  if coalesce(current_setting('app.apply_backup_cron', true), '') <> 'on' then
    raise notice '0159: توثيق فقط — التعريف مش هيتنفذ. (set app.apply_backup_cron = on) لو عايز تطبقه.';
    return;
  end if;

  -- ١) النسخة اليومية 03:00 UTC
  perform cron.schedule(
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

  -- ٢) تنبيه النسخة القديمة — كل ساعة عند الدقيقة 10
  perform cron.schedule(
    'mister-backup-stale-alert',
    '10 * * * *',
    $job$
    select net.http_post(
      url := 'https://cxnbhixbcpjlqjejalhb.supabase.co/functions/v1/backup-run',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'x-backup-secret', coalesce((select decrypted_secret from vault.decrypted_secrets where name = 'mister_backup_run_secret'), '')
      ),
      body := jsonb_build_object('mode', 'alert', 'source', 'pg_cron'),
      timeout_milliseconds := 60000
    );
    $job$
  );

  raise notice '0159: اتنفذت — الوظيفتين اتعملهم schedule من جديد.';
end
$doc$;

-- Rollback (لو اتعملت فعلًا):
--   select cron.unschedule('mister-backup-pgcron');
--   select cron.unschedule('mister-backup-stale-alert');
