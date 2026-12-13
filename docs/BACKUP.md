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
2. **تنبيه تلقائي:** مهمة pg_cron رقم **7** (`mister-backup-stale-alert`،
   `10 * * * *`) بتفحص آخر نسخة ناجحة وبتبعت تحذير لو مفيش نسخة خلال ٢٦ ساعة.
   **حالتها `active = true`** (متفعّلة 2026-12-13)، و`backup_watched_sources`
   فيها صف واحد بس = `pg_cron` — يعني التنبيه بيراقب مسار pg_cron فقط
   ومسار GitHub مستبعد منه.
3. **درايف:** أحدث ملف في مجلد `Mister Backups` في حساب مستر وحساب الشركة —
   لو الاسم لسه `-pg_cron-` ومفيش `-github-`، يبقى مسار GitHub واقف.

## حدود معروفة (بتتقال صريحة، مش مفترضة)

- **الاسترجاع: اتحقق منه جزئيًا 2026-12-13 (restore drill بلا داتابيز).**
  اللي **اتأكد فعليًا** على أرشيف `mister-production-pg_cron-2026-12-13T0500.tar.gz`
  (85,122 بايت · sha256 `7fbc76eb9c74…` مطابق لصف `backup_runs`):
  - الأرشيف نزل من درايف مستر وفُك بنجاح، وجواه `manifest.json` + `schema/`
    (COMMIT.txt · live_schema.json · مجلد supabase) + `data/` + `tables.txt`.
  - **94 جدول من 94**: كل ملف `data/<table>.json` موجود، الـsha256 بتاعه مطابق
    للمانيفست، وJSON صالح (اتقرأ فعلًا).
  - **عدد الصفوف مطابق في 94/94 جدول**، ومجموع الصفوف 2,090 = `total_rows`
    في المانيفست، و`db_counts_match = true` و`count_mismatches = 0`.
  - فحص الأسرار: `hit_count = 0` على 7 أنماط، وجداول الأسرار مستبعدة
    (`teacher_ai_keys` · `device_push_tokens` · `guardian_access_tokens` ·
    `online_exam_tokens` · `student_access_tokens`).
  **اللي لسه محتاج داتابيز حقيقية (ومتعملش):** الاستيراد الفعلي في سكيما
  تجريبية، ترتيب المفاتيح الأجنبية، والوقت اللي بياخده الاسترجاع. يعني
  «الملف سليم وقابل للاسترجاع» مؤكد؛ «الاسترجاع نفسه مجرَّب» **لأ**.
- مسار `pg_cron` **مش** بيمسك ملفات المهاجرات ولا كوميت الريبو؛ دول في مسار
  `github` بس. النسختين مع بعض = صورة كاملة.
- مفيش نسخة ثالثة خارج درايف الحسابين؛ أرشيف GitHub Actions (7 أيام) نسخة
  ثانوية مؤقتة فقط.

## قاعدة النشر على production (إلزامية — 2026-12-13)

**أي نشر لـ`mister-app` (production) لازم يتبنى بـenv الإنتاج صريح.**
الريبو فيه `.env` بيشاور على **داتابيز الديمو** (`qkwdyqocazwhojpyifbv`)،
وبيلد محلي من غير env صريح بيطلع نسخة production بتتكلم مع داتابيز الديمو.
حصلت فعلًا 2026-12-13 (~٢:٢٧ دقيقة) واترجعت.

**قبل أي نشر production، تحقق من الباندل نفسه:**
1. `VITE_SUPABASE_URL` في الباندل المبني = `https://cxnbhixbcpjlqjejalhb.supabase.co` (production)، **مش** `qkwdyqocazwhojpyifbv` (ديمو).
2. بعد النشر: تأكد إن `assets/index-*.js` اللي بيخدمه الموقع = نفس اللي في `dist/`.
3. الرجوع الفوري: `POST /accounts/<acc>/pages/projects/mister-app/deployments/<prev_id>/rollback`.

**ممنوع:** البناء لـproduction من `.env` الريبو. **ممنوع:** نشر production بلا موافقة المالك.

## سكيما النسخ الاحتياطي في الريبو + ترقيم الـmigrations (2026-12-13)

جدول `public.backup_runs` ودالة `public.backup_health()` والـpolicy
`backup_runs_admin_read` والمنح كانوا موجودين على **production بس**، ومكانوش
مكتوبين في الريبو. دلوقتي مثبتين في
`supabase/migrations/0156_backup_runs_schema.sql` بشكل **آمن يتنفّذ
أكتر من مرة**: `create table if not exists` · `add column if not exists` ·
`create index if not exists` · `drop policy if exists` قبل `create policy` ·
`grant` متكرر بأمان · والدالة بتتعمل **بس لو مش موجودة** فمش بتستبدل نسخة
production.

**الملف ده لسه متنفّذش على production ولا على الديمو.** اللي اتعمل: كتابته في
الريبو + دمجه على `main`. تشغيل أي migrations على production
بموافقة المالك بس.

**ترقيم الـmigrations:** فيه رقم مكرر قديم من قبل الشغل ده — `0152` مستخدم في
`0152_phone_login_cooldown.sql` و`0152_usage_counter_guard.sql`. وكمان
`0154` و`0155` مستخدمين في النسخة المستقرة (`mister-teachers-app/teacher-app`). **متغيّرش
أسماء migrations متطبّقة** عشان سجل التطبيق ميتلخبطش. أي migration جديد ياخد
رقم **أعلى من 0156**.
