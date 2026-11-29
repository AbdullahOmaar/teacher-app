// فلافيورز البيئة الرسمية — اختيار البيئة بالاسم لا بالقيم اليدوية.
// القيم نفسها من --dart-define فقط (قواعد البيت: لا أسرار في الكود) —
// الفلافيور يختار البيئة ويحرسها، ولا يحمل أي قيمة بيئة بداخله.

/// بيئة التطبيق: dev = مشروع الديمو، prod = مشروع البرودكشن.
enum AppFlavor { dev, prod }

/// مرجع مشروع الديمو (فيز 1) — معرّف عام (يظهر في كل روابط API)،
/// يُستخدم لحرس البيئة فقط: كشف أن رابطًا يشير للديمو. ليس سرًّا
/// ولا يُبنى منه أي رابط اتصال.
const String kDemoProjectRef = 'qkwdyqocazwhojpyifbv';

/// يحسم إعدادات البيئة من قيم --dart-define كما هي حرفيًا (صفر تغيير
/// قيم) ويتحقق من حرس الفلافيور:
/// - ‏prod لا يشير إلى مشروع الديمو أبدًا (حماية يوم الإطلاق).
/// - ‏dev لا يشير إلا إلى مشروع الديمو (أو يبقى فارغًا = إقلاع دخاني).
/// التعارض يرمي [StateError] عند الإقلاع — خطأ واضح خير من تطبيق
/// برودكشن يشير للديمو بصمت.
({String supabaseUrl, String supabaseAnonKey}) resolveFlavorConfig(
  AppFlavor flavor, {
  required String supabaseUrl,
  required String supabaseAnonKey,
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
  return (supabaseUrl: supabaseUrl, supabaseAnonKey: supabaseAnonKey);
}
