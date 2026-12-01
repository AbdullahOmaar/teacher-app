// اختبارات F3-T15 — شعار الهوية + الماسكوت (عقود v3.10 §9-12):
// تحقق الويب حرفيًا في الوهمي (صيغة/حجم/مسار)، وسلوك التنفيذ
// الحقيقي (upsert:true لمسار الشعار وحده + تنظيف القديم +
// كتابة show_mascot الجزئية).
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/settings/data/fake_settings_repository.dart';
import 'package:mister/features/settings/data/settings_repository_impl.dart';
import 'package:mister/features/settings/domain/models/teacher_settings.dart';

import 'assistant_test_fakes.dart';

/// خدمة تسجيل ضيقة للتنفيذ الحقيقي: select/upsert/upload/remove.
class _RecordingService implements SupabaseService {
  _RecordingService({this.settingsRow});

  Map<String, dynamic>? settingsRow;
  final List<({String table, Map<String, dynamic> values, String onConflict})>
      upserts = [];
  final List<({String bucket, String path, bool upsert})> uploads = [];
  final List<({String bucket, List<String> paths})> removals = [];

  @override
  Future<List<Map<String, dynamic>>> select(
    String table, {
    required String columns,
    required Map<String, Object> filters,
  }) async {
    if (settingsRow == null) return [];
    // أعمدة جزئية (brand_logo_path فقط) تُحترم كما في PostgREST.
    final wanted = columns.split(',').map((c) => c.trim()).toList();
    return [
      {for (final c in wanted) c: settingsRow![c]},
    ];
  }

  @override
  Future<void> upsertRow(
    String table,
    Map<String, dynamic> values, {
    required String onConflict,
  }) async {
    upserts.add((table: table, values: values, onConflict: onConflict));
    settingsRow = {...?settingsRow, ...values};
  }

  @override
  Future<void> uploadBytes(
    String bucket,
    String path,
    List<int> bytes,
    String contentType, {
    bool upsert = false,
  }) async {
    uploads.add((bucket: bucket, path: path, upsert: upsert));
  }

  @override
  Future<void> removeStorageFiles(String bucket, List<String> paths) async {
    removals.add((bucket: bucket, paths: paths));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

void main() {
  group('FakeSettingsRepository — الشعار والماسكوت', () {
    test('رفع PNG صالح ⇒ مسار <teacher>/logo.png ويُحفظ في الإعدادات',
        () async {
      final repo = FakeSettingsRepository();
      final path = await repo.uploadBrandLogo(
        'teacher-x',
        bytes: [1, 2, 3],
        contentType: 'image/png',
      );
      expect(path, 'teacher-x/logo.png');
      final settings = await repo.get('teacher-x');
      expect(settings.brandLogoPath, 'teacher-x/logo.png');
    });

    test('صيغة مرفوضة ⇒ مفتاح format_invalid', () async {
      final repo = FakeSettingsRepository();
      await expectLater(
        repo.uploadBrandLogo(
          'teacher-x',
          bytes: [1],
          contentType: 'image/gif',
        ),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'settings_settings_api_logo_format_invalid',
          ),
        ),
      );
    });

    test('أكبر من 2MB ⇒ مفتاح too_large', () async {
      final repo = FakeSettingsRepository();
      await expectLater(
        repo.uploadBrandLogo(
          'teacher-x',
          bytes: List.filled(brandLogoMaxBytes + 1, 0),
          contentType: 'image/jpeg',
        ),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'settings_settings_api_logo_too_large',
          ),
        ),
      );
    });

    test('الحذف يصفّر المسار، والماسكوت يكتب show_mascot وحده', () async {
      final repo = FakeSettingsRepository();
      await repo.uploadBrandLogo(
        'teacher-x',
        bytes: [1],
        contentType: 'image/webp',
      );
      await repo.removeBrandLogo('teacher-x');
      var settings = await repo.get('teacher-x');
      expect(settings.brandLogoPath, isNull);

      final before = settings;
      await repo.updateMascotVisibility('teacher-x', visible: false);
      settings = await repo.get('teacher-x');
      expect(settings.showMascot, isFalse);
      // الإكسسوار الموقوف لا يُلمس (v3.10).
      expect(settings.mascotAccessory, before.mascotAccessory);
    });
  });

  group('SettingsRepositoryImpl — الشعار والماسكوت', () {
    test('الرفع: upsert:true + كتابة المسار + حذف القديم المختلف',
        () async {
      final service = _RecordingService(
        settingsRow: {'brand_logo_path': 'teacher-x/logo.jpg'},
      );
      final repo = SettingsRepositoryImpl(service, FakeAuthGateway());
      final path = await repo.uploadBrandLogo(
        'teacher-x',
        bytes: [1, 2],
        contentType: 'image/png',
      );
      expect(path, 'teacher-x/logo.png');
      expect(service.uploads, hasLength(1));
      expect(service.uploads.single.bucket, 'brand-logos');
      expect(service.uploads.single.path, 'teacher-x/logo.png');
      expect(service.uploads.single.upsert, isTrue);
      expect(
        service.upserts.single.values,
        {'teacher_id': 'teacher-x', 'brand_logo_path': 'teacher-x/logo.png'},
      );
      expect(service.removals.single.paths, ['teacher-x/logo.jpg']);
    });

    test('الرفع بنفس الامتداد لا يحذف شيئًا', () async {
      final service = _RecordingService(
        settingsRow: {'brand_logo_path': 'teacher-x/logo.png'},
      );
      final repo = SettingsRepositoryImpl(service, FakeAuthGateway());
      await repo.uploadBrandLogo(
        'teacher-x',
        bytes: [1],
        contentType: 'image/png',
      );
      expect(service.removals, isEmpty);
    });

    test('الحذف: تصفير المسار أولًا ثم حذف الملف', () async {
      final service = _RecordingService(
        settingsRow: {'brand_logo_path': 'teacher-x/logo.webp'},
      );
      final repo = SettingsRepositoryImpl(service, FakeAuthGateway());
      await repo.removeBrandLogo('teacher-x');
      expect(
        service.upserts.single.values,
        {'teacher_id': 'teacher-x', 'brand_logo_path': null},
      );
      expect(service.removals.single.paths, ['teacher-x/logo.webp']);
    });

    test('الماسكوت: upsert جزئي بعمود show_mascot فقط', () async {
      final service = _RecordingService();
      final repo = SettingsRepositoryImpl(service, FakeAuthGateway());
      await repo.updateMascotVisibility('teacher-x', visible: false);
      expect(service.upserts.single.table, 'teacher_settings');
      expect(
        service.upserts.single.values,
        {'teacher_id': 'teacher-x', 'show_mascot': false},
      );
      expect(service.upserts.single.onConflict, 'teacher_id');
    });
  });

  group('brandLogoPublicUrl', () {
    test('يبني رابط التخزين العام ويسقط عند الغياب', () {
      expect(
        brandLogoPublicUrl('https://demo.supabase.co', 't/logo.png'),
        'https://demo.supabase.co/storage/v1/object/public/brand-logos/t/logo.png',
      );
      expect(brandLogoPublicUrl('', 't/logo.png'), isNull);
      expect(brandLogoPublicUrl('https://x', null), isNull);
    });
  });
}
