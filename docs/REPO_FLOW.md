# نظام الريبوهات ومسار النشر (REPO_FLOW)

ملف مرجعي واحد يجاوب: الكود بيتطوّر فين، بيتنشر منين، وإيه الممنوع.

## الريبوهات التلاتة

| الريبو | الدور | مين بيدفع فيه |
| --- | --- | --- |
| `AbdullahOmaar/teacher-app` | **التطوير** — كل شغل جديد، ومنه **الديمو** | المطوّر (فرع منفصل دايماً، مش `main`) |
| ريبو الشركة | **نسخة مستقرة فقط** — مفيش تطوير عليه | نقل نسخة جاهزة بعد المراجعة |
| `mister-teachers-app/teacher-app` | **البرودكشن** — منه بيطلع نشر الإنتاج | نسخة مستقرة بعد موافقة المالك |

## المسار

```
تطوير على AbdullahOmaar/teacher-app (فرع)
   ↓ push + نشر
الديمو (mister-demo.pages.dev)
   ↓ مراجعة بودي
نسخة مستقرة → ريبو الشركة
   ↓
البرودكشن (mister-app.pages.dev)
```

## ممنوع

- تطوير على ريبو الشركة.
- نشر برودكشن من غير مراجعة بودي وموافقته.
- push على `main` في أي ريبو من غير موافقة.

## أوامر النشر الفعلية

> مهم: مشروعَي Pages **مش مربوطين بأي ريبو**. الـpush على GitHub **مش بينشر** حاجة —
  النشر بيحصل بأمر `wrangler pages deploy` من البيلد المحلي. الـpush للتوثيق والمراجعة بس.

### الديمو — مشروع `mister-demo`

إعدادات البناء (من بيلد الديمو المنشور فعلاً):

```
VITE_SUPABASE_URL=https://qkwdyqocazwhojpyifbv.supabase.co
VITE_SUPABASE_ANON_KEY=sb_publishable_-rNKD15el6L0-RwNObUgxA_AdXOv6Zp
```

```bash
npm ci
npm run build
npx wrangler pages deploy dist --project-name=mister-demo --branch=<اسم-الفرع>
```

- فرع غير `main` → رابط معاينة: `https://<اسم-الفرع>.mister-demo.pages.dev`
- `--branch=main` → `https://mister-demo.pages.dev` (بيئة الإنتاج داخل مشروع الديمو)

### البرودكشن — مشروع `mister-app`

إعدادات البناء (من بيلد البرودكشن المنشور فعلاً):

```
VITE_SUPABASE_URL=https://cxnbhixbcpjlqjejalhb.supabase.co
VITE_SUPABASE_ANON_KEY=<anon/publishable key بتاع Mister Production>
VITE_CAPTCHA_SITE_KEY=<Turnstile site key>
VITE_VAPID_PUBLIC_KEY=<المفتاح العام للـpush>
```

```bash
npm ci
npm run build
npx wrangler pages deploy dist --project-name=mister-app --branch=main
```

قبل أي نشر برودكشن: سجّل اسم النسخة الحالية (نقطة الرجوع) — الرجوع بأمر واحد
`wrangler pages rollback` على النسخة السابقة.

### قاعدة البيانات (Supabase)

- المهاجرات تُطبَّق كملف SQL واحد على مشروعها:

```bash
psql "host=<pooler-host> port=5432 user=postgres.<ref> dbname=postgres sslmode=require" \
  -v ON_ERROR_STOP=1 -f supabase/migrations/<الملف>.sql
```

- الدوال: `npx supabase functions deploy <slug> --project-ref <ref> --use-api --yes [--no-verify-jwt]`

## البيئات

| | الديمو | البرودكشن |
| --- | --- | --- |
| الواجهة | `mister-demo.pages.dev` | `mister-app.pages.dev` |
| حساب Cloudflare | 3aautomation.co | Mister |
| مشروع Supabase | `qkwdyqocazwhojpyifbv` | `cxnbhixbcpjlqjejalhb` |
| البيانات | تجريبية | حقيقية |

## تحذير منشور: `--commit-dirty` يحوّل النشر لـpreview

اتجرّب فعليًا 2026-12-13: أمر

```bash
npx wrangler pages deploy dist --project-name=mister-demo --branch=main --commit-dirty=true
```

طلع **deployment من نوع preview** (branch = اسم فرع الجيت الحالي) مش production،
والموقع فضل شغال على البيلد القديم من غير أي رسالة خطأ.

**القاعدة:** النشر على `main`/production يتم **بدون** `--commit-dirty`،
وبعده التأكد من الـAPI مش من رسالة wrangler:

```bash
curl -s -H "Authorization: Bearer $CF_TOKEN" \
  "https://api.cloudflare.com/client/v4/accounts/$ACCOUNT/pages/projects/mister-demo/deployments?per_page=1" \
  | jq -r '.result[0] | "\(.short_id) \(.environment) \(.deployment_trigger.metadata.branch)"'
```

لازم يطلع `production main`. وكمان اتأكد إن `assets/index-*.js` اللايف هو نفس
الملف في `dist/index.html`.
