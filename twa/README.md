# Mister TWA — APK فيز ٢

Trusted Web Activity (TWA) تلفّ تطبيق مستر الحي كما هو، بقرار مالك 2026-12-05
(«هات الـAPK في فيز ٢ واتأكد إنه فيه كل حاجة»): محتوى الـAPK هو نفس التطبيق
الحي بالبناء، لا نسخة موازية.

## الحقائق

- **الأصل الملفوف:** `https://mister-demo.pages.dev/`
- **applicationId:** `app.mister.twa` — معرّف مملوك للمنتج، غير مشتق من
  الدومين الحالي. معرّف الحزمة لا يتغيّر أبداً بعد أول APK يخرج، فلا يصح أن
  يحمل اسم دومين الديمو المؤقت؛ عند الانتقال للإنتاج يتغيّر رابط الإقلاع
  وملف assetlinks على دومين الإنتاج فقط، والمعرّف ثابت.
- **النمط:** `LauncherActivity` الرسمي من
  `com.google.androidbrowserhelper:androidbrowserhelper:2.6.1` — بلا Bubblewrap.
  ملحوظة اعتماديات: POM المكتبة 2.6.1 مثبّت على `androidx.browser` نسخة
  ألفا (1.9.0-alpha04، تحتاج compileSdk 36)، فالمشروع يفرض النسخة المستقرة
  `1.8.0` (compileSdk 34) عبر `resolutionStrategy.force` في
  `app/build.gradle` — واجهات TWA المستخدمة مستقرة منذ زمن ولم تتغيّر فيها.
- **الأيقونة والاسم والألوان:** من أصول التطبيق القائمة —
  `public/icon-512.png` و`public/icon-maskable-512.png`، الاسم «مستر»،
  وألوان الـmanifest (`#4F46E5` / `#F7F8FC`).

## البناء — CI فقط

البناء المحلي مستحيل على محطة عمل المشروع (درس موثّق: Gradle daemon يحتاج
TCP على loopback وهو ممنوع هناك). البناء الوحيد عبر
`.github/workflows/twa-apk.yml` (يدوياً بـworkflow_dispatch أو بدفع على فرع
الميزة): JDK 17 + Gradle 8.2 + Android SDK على رنر GitHub، والناتج artifact
باسم `mister-twa-apk`.

## التوقيع

- مفتاح فيز ٢: keystore بصيغة PKCS12 (الصيغة الافتراضية لـkeytool الحديث)
  بـalias‏ `mister-twa`، محفوظ خارج الريبو إطلاقاً عند مسؤول الإصدار.
- قيم التوقيع تصل للبناء من GitHub Secrets بأسمائها فقط:
  `MISTER_TWA_KEYSTORE_B64` / `MISTER_TWA_KEYSTORE_PASSWORD` /
  `MISTER_TWA_KEY_PASSWORD` / `MISTER_TWA_KEY_ALIAS` — لا قيمة سرّية في
  الكود أو التاريخ (قاعدة AGENTS.md).
- بصمة SHA-256 للمفتاح (معلومة عامة — منشورة في assetlinks):
  `0B:B6:C0:E4:34:D4:9D:88:68:F8:F7:04:75:62:CE:BA:D9:62:04:2E:14:21:65:1A:E9:D8:ED:DE:B7:45:37:6A`

## Digital Asset Links

`public/.well-known/assetlinks.json` في جذر الريبو يربط `app.mister.twa`
بالبصمة أعلاه. وجوده في `public/` يعني أنه يُبنى مع الويب، لكنه **لا يفعَل على
الديمو إلا بعد أقرب إعادة نشر** للموقع — قبلها يفتح الـAPK داخل Chrome
بشريط عنوان، وبعدها يفتح بملء الشاشة بلا شريط (سلوك TWA الموثّق).
