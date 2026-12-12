# CLAUDE.md

## بناء البرودكشن

البرودكشن يتبني بـ`npm run build` **بس**.

`npx vite build` بيتخطى `tsc -b` و`scripts/stamp-sw.mjs`، فالـ`sw.js` بيطلع باسم كاش ثابت (`teacher-app-shell-v2`).
النتيجة: العامل ما بيتغيرش بين النشرات، المتصفح ما بيثبتش الجديد، وأي عميل عنده قشرة قديمة بيفضل عليها — ظهر فعليًا في ٢٠٢٦-١٢-١١ كتطبيق واقف على شاشة الإقلاع.

```bash
npm run build   # tsc -b && vite build && node scripts/stamp-sw.mjs
```

قبل أي نشر، اتأكد إن الختم موجود:

```bash
rg -o "teacher-app-shell-[0-9]+" dist/sw.js
```
