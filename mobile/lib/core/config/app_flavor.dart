// فلافيورز البيئة الرسمية — اختيار البيئة بالاسم لا بالقيم اليدوية.
// القيم نفسها من --dart-define فقط (قواعد البيت: لا أسرار في الكود) —
// الفلافيور يختار البيئة ويحرسها، ولا يحمل أي قيمة بيئة بداخله.

/// بيئة التطبيق: dev = مشروع الديمو، prod = مشروع البرودكشن.
enum AppFlavor { dev, prod }

/// مرجع مشروع الديمو (فيز 1) — معرّف عام (يظهر في كل روابط API)،
/// يُستخدم لحرس البيئة فقط: كشف أن رابطًا يشير للديمو. ليس سرًّا
/// ولا يُبنى منه أي رابط اتصال.
const String kDemoProjectRef = 'qkwdyqocazwhojpyifbv';

/// أصل موقع الويب العام للديمو (الصفحات العامة) — معرّف عام،
/// يُستخدم لحرس البيئة فقط: كشف أن أصلًا يشير للديمو. ليس سرًّا
/// ولا يُبنى منه أي رابط اتصال.
/// القيمة الوحيدة الموثقة حيًا هي أصل الديمو؛ أصل الإنتاج لسه
/// مش موثّق (سؤال معلّق عند المدير/المالك) — فلا قيمة إنتاج
/// مثبّتة هنا أبدًا، والفارغ مسموح في الاتنين (= «بلا أصل مهيأ»).
const String kDemoWebOrigin = 'https://teacher-app-prod.pages.dev';

/// يحسم إعدادات البيئة من قيم --dart-define كما هي حرفيًا (صفر تغيير
/// قيم) ويتحقق من حرس الفلافيور:
/// - ‏prod لا يشير إلى مشروع الديمو أبدًا (حماية يوم الإطلاق).
/// - ‏dev لا يشير إلا إلى مشروع الديمو (أو يبقى فارغًا = إقلاع دخاني).
/// - أصل الويب: prod لا يشير لأصل الديمو أبدًا؛ dev لا يشير إلا
///   لأصل الديمو أو يبقى فارغًا؛ والفارغ مسموح في الاتنين
///   (= «بلا أصل مهيأ» — الروابط غير متاحة بحالة مصممة).
/// التعارض يرمي [StateError] عند الإقلاع — خطأ واضح خير من تطبيق
/// برودكشن يشير للديمو بصمت.
({String supabaseUrl, String supabaseAnonKey, String webOrigin})
    resolveFlavorConfig(
  AppFlavor flavor, {
  required String supabaseUrl,
  required String supabaseAnonKey,
  required String webOrigin,
}) {
  final pointsToDemo = supabaseUrl.contains(kDemoProjectRef);
  if (flavor == AppFlavor.prod && pointsToDemo) {
    throw StateError(
      'prod build must never point at the demo project — '
      'use lib/main_dev.dart for the demo environment',
    );
  }
  if (flavor == AppFlavor.dev && supabaseUrl.isNotEmpty && !pointsToDemo) {
    throw StateError(
      'dev build must point at the demo project only — '
      'use lib/main_prod.dart for production values',
    );
  }
  // الأصل يُقارَن بلا شرطة أخيرة (الشرطة لا تغيّر الأصل)؛ والقيمة
  // المُرجَعة هي الصيغة المهيأة بلا شرطة أخيرة حتى لا يبني
  // `buildPublicProfileUrl` رابطًا بشرطتين.
  final origin = webOrigin.replaceAll(RegExp(r'/+$'), '');
  final pointsToDemoOrigin = origin == kDemoWebOrigin;
  if (flavor == AppFlavor.prod && pointsToDemoOrigin) {
    throw StateError(
      'prod build must never point at the demo web origin — '
      'set WEB_ORIGIN to the confirmed production origin',
    );
  }
  if (flavor == AppFlavor.dev && origin.isNotEmpty && !pointsToDemoOrigin) {
    throw StateError(
      'dev build must point at the demo web origin only (or stay empty) — '
      'use the confirmed production origin in lib/main_prod.dart',
    );
  }
  return (supabaseUrl: supabaseUrl, supabaseAnonKey: supabaseAnonKey, webOrigin: origin);
}
