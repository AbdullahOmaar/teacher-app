# النسخ الاحتياطي لمستر — مين بيشتغل إمتى، وبيطلع إيه، وبيروح فين

آخر تحديث: 2026-12-13

النسخة الاحتياطية للبرودكشن بتتعمل من **مسارين مستقلين**، كل واحد بيكتب صفّه
في `public.backup_runs` بمصدره، وبكل واحد اسم ملف بيفرّق بينهم. لو واحد وقف،
التاني بيكمل — والصفوف هي اللي بتقول أي واحد اشتغل.

## ١) مسار `pg_cron` — دالة `backup-run` على Supabase

| البند | القيمة |
| --- | --- |
| مين بيشغّله | مهمة pg_cron رقم **6** (`mister-backup-pgcron`) |
| إمتى | **`0 3 * * *` UTC** = **05:00 القاهرة** يوميًا |
| بيطلع إيه | بيانات الجداول (JSON لكل جدول) + `manifest.json` + `tables.txt` + `README.txt` داخل أرشيف واحد. **مش** فيه ملفات المهاجرات ولا كوميت الريبو |
| اسم الملف | `mister-production-pg_cron-<UTC timestamp>.tar.gz` |
| بيروح فين | درايف حساب مستر + درايف حساب الشركة، جوه مجلد `Mister Backups` |
| السجل | صف في `backup_runs` بـ `source = 'pg_cron'` + `drive_mister_id` و`drive_company_id` و`archive_sha256` و`archive_bytes` |
| الإشعار | Gmail لحساب مستر (`MAIL_TO_MISTER`) — `mail_mister_ok` في الصف |

الحماية قبل الرفع: فحص أسرار على كل الجداول لازم يطلع **صفر إصابات**، وإلا
التشغيل بيفشل ومبيرفعش حاجة. المانيفست بيسجل `db_counts_match` و`count_mismatches`
(مقارنة عدد صفوف كل جدول بين القاعدة والتصدير).

## ٢) مسار `github` — GitHub Actions

| البند | القيمة |
| --- | --- |
| مين بيشغّله | `.github/workflows/production-backup.yml` → `scripts/backup/run_daily.py` |
| إمتى | **`0 3 * * *` UTC** = **05:00 القاهرة** يوميًا (نفس توقيت pg_cron عمدًا)، ويدوي عبر `workflow_dispatch` |
| بيطلع إيه | نفس التصدير عبر `scripts/backup/backup.py` **+ ملفات المهاجرات + كوميت الريبو الحالي** |
| اسم الملف | `mister-production-github-<UTC timestamp>.tar.gz` |
| بيروح فين | درايف الحسابين، جوه مجلد `Mister Backups` |
| السجل | صف في `backup_runs` بـ `source = 'github'` + نفس الحقول |
| الإشعار | Gmail لحساب **الشركة** (`MAIL_TO_COMPANY`) — `mail_company_ok` في الصف |

الأسرار المطلوبة في الريبو: `SUPABASE_ACCESS_TOKEN` · `GDRIVE_CLIENT_ID` ·
`GDRIVE_CLIENT_SECRET` · `GDRIVE_REFRESH_MISTER` · `GDRIVE_REFRESH_COMPANY` ·
`MAIL_TO_COMPANY`. مفيش سر مكتوب في الكود ولا في الـlogs.

## ٣) إزاي نعرف إن واحد منهم وقف

1. **السجل المباشر:** `select source, started_at, status, error from backup_runs
   order by started_at desc limit 10;` — لازم يظهر صف ناجح لكل مصدر خلال آخر
   ٢٦ ساعة.
2. **تنبيه تلقائي:** مهمة pg_cron رقم **7** (`mister-backup-stale-alert`)
   بتفحص آخر نسخة ناجحة وبتبعت تحذير لو مفيش نسخة خلال ٢٦ ساعة.
   ⚠️ **حالتها الحالية `active = false`** — بتتفعّل بعد أول تشغيل ناجح للمسار
   الجديد، فمش دلوقتي حارس مستقل للمصدرين.
3. **درايف:** أحدث ملف في مجلد `Mister Backups` في حساب مستر وحساب الشركة —
   لو الاسم لسه `-pg_cron-` ومفيش `-github-`، يبقى مسار GitHub واقف.

## حدود معروفة (بتتقال صريحة، مش مفترضة)

- **الاسترجاع مش متجرّب** — الملف متحقق من اكتماله (مانيفست + sha256 + فحص
  أسرار)، مش باك أب مُختبَر استرجاعه.
- مسار `pg_cron` **مش** بيمسك ملفات المهاجرات ولا كوميت الريبو؛ دول في مسار
  `github` بس. النسختين مع بعض = صورة كاملة.
- مفيش نسخة ثالثة خارج درايف الحسابين؛ أرشيف GitHub Actions (7 أيام) نسخة
  ثانوية مؤقتة فقط.
