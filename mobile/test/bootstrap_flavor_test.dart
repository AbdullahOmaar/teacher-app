// بوابة حرس الفلافيور عند الإقلاع — بتتشغّل بنفس قيم البناء الفعلية
// (dart-define) عشان تمنع تكرار اللي حصل في APK ١٢ ديسمبر:
// `bootstrap` كان بينادي `AppConfig.configure` **قبل** المنطقة
// المحروسة، فـWEB_ORIGIN غلط لفلافيور dev رمى StateError وقتل
// العملية قبل أول فريم — سبلاش أندرويد فضل واقف للأبد بلا رسالة.
//
// التشغيل (نفس قيم البناء):
//   flutter test test/bootstrap_flavor_test.dart \
//     --dart-define=WEB_ORIGIN=https://teacher-app-prod.pages.dev \
//     --dart-define=SUPABASE_URL=https://qkwdyqocazwhojpyifbv.supabase.co \
//     --dart-define=SUPABASE_ANON_KEY=demo-anon
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/config/app_flavor.dart';
import 'package:mister/core/data/supabase_service.dart';

void main() {
  test('configure(dev) مبيرميش — وبيقبل قيم البناء لما تكون ممرّرة', () {
    // نفس أول سطر في bootstrap — ده اللي كان بيرمي.
    AppConfig.configure(AppFlavor.dev);
    expect(AppConfig.flavor, AppFlavor.dev);
    const origin = String.fromEnvironment('WEB_ORIGIN');
    const url = String.fromEnvironment('SUPABASE_URL');
    if (origin.isNotEmpty) {
      // البناء الحقيقي: الأصل لازم يكون أصل الديمو الموثّق بالحرف.
      expect(AppConfig.webOrigin, kDemoWebOrigin);
    } else {
      // `flutter test` بلا defines (زي خطوة CI): الفارغ مسموح بحالة مصممة.
      expect(AppConfig.webOrigin, isEmpty);
    }
    if (url.isNotEmpty) {
      expect(AppConfig.supabaseUrl, contains(kDemoProjectRef));
    }
  });

  test('الأصل الغلط لفلافيور dev بيترفض — الحرس شغّال', () {
    expect(
      () => resolveFlavorConfig(
        AppFlavor.dev,
        supabaseUrl: '',
        supabaseAnonKey: '',
        webOrigin: 'https://mister-demo.pages.dev',
      ),
      throwsA(isA<StateError>()),
    );
  });
}
