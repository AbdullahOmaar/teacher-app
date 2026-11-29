import 'package:mister/core/config/app_flavor.dart';
import 'package:mister/main.dart' as app;

/// نقطة دخول التطوير — فلافيور dev (مشروع الديمو فقط؛ الحرس في
/// ‏AppConfig.configure يمنع الإشارة لأي مشروع آخر).
/// التشغيل: ‏flutter run --flavor dev -t lib/main_dev.dart
Future<void> main() => app.bootstrap(AppFlavor.dev);
