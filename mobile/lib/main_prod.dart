import 'package:mister/core/config/app_flavor.dart';
import 'package:mister/main.dart' as app;

/// نقطة دخول البرودكشن — فلافيور prod (قيم مشروع البرودكشن من
/// ‏--dart-define عبر خط النشر فقط؛ الحرس في ‏AppConfig.configure
/// يمنع الإشارة لمشروع الديمو منعًا باتًا).
/// البناء: ‏flutter build apk --flavor prod -t lib/main_prod.dart
Future<void> main() => app.bootstrap(AppFlavor.prod);
