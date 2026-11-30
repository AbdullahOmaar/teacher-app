import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/config/app_flavor.dart';

void main() {
  const demoUrl = 'https://$kDemoProjectRef.supabase.co';
  const prodUrl = 'https://prod-project-ref.supabase.co';
  const demoOrigin = kDemoWebOrigin;
  const otherOrigin = 'https://other.example.com';

  group('resolveFlavorConfig — حرس الفلافيورز', () {
    test('dev + رابط الديمو = يمر كما هو', () {
      final r = resolveFlavorConfig(
        AppFlavor.dev,
        supabaseUrl: demoUrl,
        supabaseAnonKey: 'key',
        webOrigin: '',
      );
      expect(r.supabaseUrl, demoUrl);
      expect(r.supabaseAnonKey, 'key');
      expect(r.webOrigin, isEmpty);
    });

    test('dev + بلا قيم = إقلاع دخاني كما هو', () {
      final r = resolveFlavorConfig(
        AppFlavor.dev,
        supabaseUrl: '',
        supabaseAnonKey: '',
        webOrigin: '',
      );
      expect(r.supabaseUrl, isEmpty);
      expect(r.supabaseAnonKey, isEmpty);
    });

    test('dev + مشروع آخر = يرمي', () {
      expect(
        () => resolveFlavorConfig(
          AppFlavor.dev,
          supabaseUrl: prodUrl,
          supabaseAnonKey: 'key',
          webOrigin: '',
        ),
        throwsStateError,
      );
    });

    test('prod + رابط الديمو = يرمي (حماية يوم الإطلاق)', () {
      expect(
        () => resolveFlavorConfig(
          AppFlavor.prod,
          supabaseUrl: demoUrl,
          supabaseAnonKey: 'key',
          webOrigin: '',
        ),
        throwsStateError,
      );
    });

    test('prod + قيم البرودكشن = تمر كما هي', () {
      final r = resolveFlavorConfig(
        AppFlavor.prod,
        supabaseUrl: prodUrl,
        supabaseAnonKey: 'prod-key',
        webOrigin: '',
      );
      expect(r.supabaseUrl, prodUrl);
      expect(r.supabaseAnonKey, 'prod-key');
    });

    test('prod + بلا قيم = إقلاع دخاني كما هو', () {
      final r = resolveFlavorConfig(
        AppFlavor.prod,
        supabaseUrl: '',
        supabaseAnonKey: '',
        webOrigin: '',
      );
      expect(r.supabaseUrl, isEmpty);
    });
  });

  group('resolveFlavorConfig — حرس أصل الويب (F3-T11)', () {
    test('dev + أصل الديمو = يمر كما هو', () {
      final r = resolveFlavorConfig(
        AppFlavor.dev,
        supabaseUrl: demoUrl,
        supabaseAnonKey: 'key',
        webOrigin: demoOrigin,
      );
      expect(r.webOrigin, demoOrigin);
    });

    test('dev + أصل آخر = يرمي', () {
      expect(
        () => resolveFlavorConfig(
          AppFlavor.dev,
          supabaseUrl: demoUrl,
          supabaseAnonKey: 'key',
          webOrigin: otherOrigin,
        ),
        throwsStateError,
      );
    });

    test('dev + أصل فارغ = إقلاع دخاني كما هو', () {
      final r = resolveFlavorConfig(
        AppFlavor.dev,
        supabaseUrl: demoUrl,
        supabaseAnonKey: 'key',
        webOrigin: '',
      );
      expect(r.webOrigin, isEmpty);
    });

    test('prod + أصل الديمو = يرمي (حماية يوم الإطلاق)', () {
      expect(
        () => resolveFlavorConfig(
          AppFlavor.prod,
          supabaseUrl: prodUrl,
          supabaseAnonKey: 'prod-key',
          webOrigin: demoOrigin,
        ),
        throwsStateError,
      );
    });

    test('prod + أصل آخر = يمر كما هو (بلا قيمة إنتاج مثبّتة)', () {
      final r = resolveFlavorConfig(
        AppFlavor.prod,
        supabaseUrl: prodUrl,
        supabaseAnonKey: 'prod-key',
        webOrigin: otherOrigin,
      );
      expect(r.webOrigin, otherOrigin);
    });

    test('prod + أصل فارغ = يمر (بلا أصل مهيأ — روابط غير متاحة)', () {
      final r = resolveFlavorConfig(
        AppFlavor.prod,
        supabaseUrl: prodUrl,
        supabaseAnonKey: 'prod-key',
        webOrigin: '',
      );
      expect(r.webOrigin, isEmpty);
    });

    test('الشرطة الأخيرة تُزال من الأصل المُرجَع', () {
      final r = resolveFlavorConfig(
        AppFlavor.dev,
        supabaseUrl: demoUrl,
        supabaseAnonKey: 'key',
        webOrigin: '$demoOrigin/',
      );
      expect(r.webOrigin, demoOrigin);
    });

    test('prod + أصل الديمو بشرطة أخيرة = يرمي أيضًا', () {
      expect(
        () => resolveFlavorConfig(
          AppFlavor.prod,
          supabaseUrl: prodUrl,
          supabaseAnonKey: 'prod-key',
          webOrigin: '$demoOrigin/',
        ),
        throwsStateError,
      );
    });
  });
}
