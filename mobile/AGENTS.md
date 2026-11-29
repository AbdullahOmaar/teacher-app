# AGENTS.md — mister-mobile (قواعد البيت — ملزمة)

مأخوذة من قواعد ريبو الويب (`teacher-app/AGENTS.md`) ومكيّفة لـ Flutter،
ومن ملحق الاعتماد (أ) في FLUTTER-APP-PLAN.md.

## قبل أي كوميت

- شغّل `./scripts/check.sh` (analyze + l10n + ARB parity + tests) — أحمر = لا كوميت.
- لا `dynamic` هارب ولا تجاهل تحليلات بلا تعليل موثّق (`analysis_options.yaml`).

## الأمان (MASVS — الملحق أ أ-2)

- الجلسة والتوكنات في `flutter_secure_storage` فقط — لا SharedPreferences للجلسة.
- لا أسرار في الكود أو التاريخ — الإعدادات عبر `--dart-define` فقط.
- المفتاح القابل للنشر فقط في العميل — لا `service_role` أبدًا.
- RLS هي التفويض — العميل يخفي سطحًا للعرض فقط؛ أي جدول/دالة جديدة
  بسياسات مالك/عضو عبر `is_teacher_owner`/`member_has_permission`
  وحزمة authz خضراء قبل الدمج.
- البيومتري يفتح مفتاحًا محليًا لا قيمة Boolean.

## الفلافيورز (dev/prod)

- مدخلان رسميان: `lib/main_dev.dart` (الديمو فقط) و`lib/main_prod.dart`
  (البرودكشن) — و`main.dart` الافتراضي = prod. البيئة تُختار بالاسم
  (`--flavor` + ‏`-t`)، والقيم من `--dart-define` فقط كما هي دائمًا.
- حرس البيئة في `AppConfig.configure` (الحسم النقي في
  `core/config/app_flavor.dart`): ‏prod لا يشير للديمو أبدًا، وdev لا
  يشير لغير الديمو — التعارض = `StateError` عند الإقلاع.
- أندرويد (`productFlavors`): ‏dev لاحقة هوية `.dev` واسم «mister Dev»
  على الهاتف (يُثبَّت بجانب prod بلا خلط)، وprod الهوية الحالية
  `co.automation3a.mister` حرفيًا بلا تغيير. ‏iOS: المدخلان يعملان بـ`-t`؛
  سكيمات Xcode الأصلية مع F2-T7 (تحتاج macOS للتحقق).

## البيانات (عقود F1-T1 — FLUTTER-CONTRACTS-v1.md)

- الريبو هو الـSSOT — لا نداء Supabase من View/ViewModel.
- أعمدة الاستعلامات كما في الويب حرفيًا — لا `select('*')`.
- `public_code` لا يُرسل عند إنشاء طالب.
- الأرصدة من view ‏`student_balances` — لا حساب رصيد في العميل.
- الأوفلاين: حضور فقط — LWW + upsert idempotent + ‏MAX_ATTEMPTS=3؛
  المالية أونلاين فقط.

## الترجمة (الملحق أ أ-3)

- العربية لغة القالب (`app_ar.arb`) + الإنجليزي كامل في نفس الدفعة.
- ICU للجمع (ست فئات عربية)؛ ودجت اتجاهية start/end فقط — ممنوع left/right.
- لا نص خام يصل للواجهة — كل خطأ بمفتاح ARB (عقود §5).

## الفيتشرز النايمة

- أي فيتشر غير مُطلق يعرض حالة مصممة «قريبًا» — ممنوع خطأ خام أبدًا
  (بوابة QA — أمر مالك 2026-11-26).

## سطر الإصدار

- «الإصدار X — نُشر [date]» من بيانات البناء (`AppBuildInfo`) في السبلاش
  والإعدادات — لا كتابة يدوية.
