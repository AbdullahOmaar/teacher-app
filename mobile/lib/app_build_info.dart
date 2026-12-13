import 'package:intl/intl.dart';
import 'package:mister/core/config/app_flavor.dart';
import 'package:mister/l10n/app_localizations.dart';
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

  /// سطر الختم مترجمًا — مرآة `versionStampLine()` في الويب
  /// (`src/lib/buildInfo.ts`): النص من مفتاح `common.versionStamp`
  /// نفسه، والوقت يُنسَّق بتوقيت `Africa/Cairo` حصرًا (لحظة النشر
  /// واقعة واحدة، وعرضها بتوقيت جهاز القارئ يظهر أوقاتًا مختلفة).
  /// لا نص مكتوب يدويًا هنا.
  static String versionStamp(
    AppLocalizations l10n, {
    String? versionOverride,
    String? builtAtOverride,
  }) {
    return l10n.common_version_stamp(
      versionOverride ?? version,
      _formatBuiltAt(builtAtOverride ?? builtAt),
    );
  }

  static String _formatBuiltAt(String raw) {
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return raw;
    final cairo = parsed.toUtc().add(const Duration(hours: 2));
    return DateFormat.yMd('ar').add_jm().format(cairo);
  }
}
