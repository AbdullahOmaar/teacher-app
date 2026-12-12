import 'package:mister/core/config/app_flavor.dart';
import 'package:mister/core/data/supabase_service.dart';

/// بيانات البناء — سطر الإصدار الظاهر (قاعدة مالك 2026-11-25).
/// يُبنى من بيانات البناء نفسه لا يدويًا: --dart-define=APP_VERSION / APP_BUILT_AT
/// في CI (workflow check.yml يمرّرهما من git describe + وقت البناء).
/// السبلاش + شاشة الإعدادات يعرضان: «الإصدار X — نُشر [date/time]».
/// سطر dev يحمل وسم (dev) حتى لا يُخلط بناء ديمو ببناء برودكشن؛
/// سطر prod كما هو حرفيًا (والاختبارات بلا إقلاع = prod فالذهبيات ثابتة).
class AppBuildInfo {
  const AppBuildInfo._();

  static const String version = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: '0.1.0-dev',
  );

  static const String builtAt = String.fromEnvironment(
    'APP_BUILT_AT',
    defaultValue: 'dev',
  );

  /// سطر الإصدار كما يظهر للمستخدم.
  static String get releaseLine {
    final flavorMark = AppConfig.flavor == AppFlavor.dev ? ' (dev)' : '';
    return 'الإصدار $version — نُشر $builtAt$flavorMark';
  }
}
