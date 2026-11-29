import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/config/app_flavor.dart';

void main() {
  const demoUrl = 'https://$kDemoProjectRef.supabase.co';
  const prodUrl = 'https://prod-project-ref.supabase.co';

  group('resolveFlavorConfig — حرس الفلافيورز', () {
    test('dev + رابط الديمو = يمر كما هو', () {
      final r = resolveFlavorConfig(
        AppFlavor.dev,
        supabaseUrl: demoUrl,
        supabaseAnonKey: 'key',
      );
      expect(r.supabaseUrl, demoUrl);
      expect(r.supabaseAnonKey, 'key');
    });

    test('dev + بلا قيم = إقلاع دخاني كما هو', () {
      final r = resolveFlavorConfig(
        AppFlavor.dev,
        supabaseUrl: '',
        supabaseAnonKey: '',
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
        ),
        throwsStateError,
      );
    });

    test('prod + قيم البرودكشن = تمر كما هي', () {
      final r = resolveFlavorConfig(
        AppFlavor.prod,
        supabaseUrl: prodUrl,
        supabaseAnonKey: 'prod-key',
      );
      expect(r.supabaseUrl, prodUrl);
      expect(r.supabaseAnonKey, 'prod-key');
    });

    test('prod + بلا قيم = إقلاع دخاني كما هو', () {
      final r = resolveFlavorConfig(
        AppFlavor.prod,
        supabaseUrl: '',
        supabaseAnonKey: '',
      );
      expect(r.supabaseUrl, isEmpty);
    });
  });
}
