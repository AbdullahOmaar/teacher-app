import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/backup/data/backup_file_picker.dart';
import 'package:mister/features/backup/data/backup_repository.dart';
import 'package:mister/features/backup/data/backup_share_service.dart';
import 'package:mister/features/backup/data/fake_backup_repository.dart';
import 'package:mister/features/backup/domain/backup_builders.dart';
import 'package:mister/features/backup/domain/models/backup.dart';
import 'package:mister/features/backup/domain/models/backup_import.dart';
import 'package:mister/features/backup/ui/backup_restore_card.dart';
import 'package:mister/features/backup/ui/backup_view.dart';
import 'package:mister/features/backup/ui/backup_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:mister/l10n/app_localizations_ar.dart';

/// اختبارات F3-T3 — بطاقة استعادة النسخة (عقود v3.2 §9-2):
/// `parseBackupJson` النقية + `Fake.importJson` الحتمي + فيوموديل
/// الاستعادة + ويدجت (اختيار ملف/لصق/ملف فاسد/ملخص/تأكيد/تقرير).
/// اللقطات الذهبية في `f3t3_backup_restore_screenshots_test.dart`.
final _anchor = DateTime(2026, 11, 28, 18, 30);
final _l10n = AppLocalizationsAr();

void _resetExportStamp() {
  FakeDatabase.instance.teacherSettings =
      FakeDatabase.instance.teacherSettings.copyWith(clearLastExportAt: true);
}

class _FakeShare implements BackupShareService {
  @override
  Future<ShareOutcome> shareTextFile({
    required String filename,
    required String content,
    required String mimeType,
  }) async =>
      ShareOutcome.shared;
}

class _FakePicker implements BackupFilePicker {
  _FakePicker(this.text);

  /// null = ألغى المستخدم.
  final String? text;

  @override
  Future<String?> pickJsonText() async => text;
}

/// نسخة صالحة: مجموعة موجودة (`g1` → تُتخطى) + مجموعة جديدة +
/// طالب جديد + صف إعدادات — التقرير المتوقع: مستورَد 2 / متخطى 1.
String _validFixture({String teacherId = 'fake-teacher'}) => jsonEncode({
      'format': 'teacher-app-backup',
      'version': 1,
      'exported_at': '2026-11-28T16:30:00.000Z',
      'teacher_id': teacherId,
      'data': {
        'groups': [
          {'id': 'g1', 'name': 'مجموعة السبت'},
          {'id': 'g-new', 'name': 'مجموعة جديدة'},
        ],
        'students': [
          {'id': 's-new', 'name': 'طالب جديد'},
        ],
        'teacher_settings': {'theme': 'light'},
      },
    });

ProviderContainer _container({
  BackupRepository? repo,
  BackupFilePicker? picker,
}) {
  final container = ProviderContainer(
    overrides: [
      backupRepositoryProvider.overrideWithValue(
        repo ?? FakeBackupRepository(),
      ),
      backupShareServiceProvider.overrideWithValue(_FakeShare()),
      backupFilePickerProvider.overrideWithValue(
        picker ?? _FakePicker(null),
      ),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
      nowProvider.overrideWithValue(() => _anchor),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

Widget _harness({BackupRepository? repo, BackupFilePicker? picker}) {
  return ProviderScope(
    overrides: [
      backupRepositoryProvider.overrideWithValue(
        repo ?? FakeBackupRepository(),
      ),
      backupShareServiceProvider.overrideWithValue(_FakeShare()),
      backupFilePickerProvider.overrideWithValue(
        picker ?? _FakePicker(null),
      ),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
      nowProvider.overrideWithValue(() => _anchor),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.light(),
      home: const Scaffold(body: BackupView()),
    ),
  );
}

/// تمرير يدوي للأسفل حتى يظهر الهدف — `scrollUntilVisible` بلا
/// `scrollable` صريح يرمي «Too many elements» (درس F2-T6).
Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  for (var i = 0; i < 12; i++) {
    if (tester.any(target.hitTestable())) return;
    await tester.fling(
      find.byType(SingleChildScrollView),
      const Offset(0, -500),
      1000,
    );
    await tester.pumpAndSettle();
  }
  expect(tester.any(target.hitTestable()), isTrue);
}

Future<void> _checkPaste(WidgetTester tester, String text) async {
  // F3-T16: بطاقة الاستيراد السريع أضافت حقل نص آخر لنفس الشاشة —
  // الباحث يُحصَر في بطاقة الاستعادة (نفس الحقل المقصود أصلًا).
  final pasteField = find.descendant(
    of: find.byType(BackupRestoreCard),
    matching: find.byType(TextField),
  );
  await _scrollTo(tester, pasteField);
  await tester.enterText(pasteField, text);
  await tester.pump();
  await tester.tap(find.text(_l10n.settings_backup_check_pasted));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    FakeDatabase.nowFn = () => _anchor;
    _resetExportStamp();
  });

  setUp(_resetExportStamp);

  group('parseBackupJson — مسارات التحقق الـ11 + الصالح', () {
    test('نص ليس JSON ← not_json', () {
      final v = parseBackupJson('مش json');
      expect(v.ok, isFalse);
      expect(v.errors.single.arbKey, 'settings_settings_api_backup_not_json');
    });

    test('جذر مصفوفة ← bad_structure', () {
      final v = parseBackupJson('[1,2]');
      expect(v.ok, isFalse);
      expect(
        v.errors.single.arbKey,
        'settings_settings_api_backup_bad_structure',
      );
    });

    test('نسخة مرجعية قديمة (`state`) ← legacy_format', () {
      final v = parseBackupJson(
        jsonEncode(<String, Object?>{
          'state': <String, Object?>{},
          'format': 'teacher-app-backup',
        }),
      );
      expect(v.ok, isFalse);
      expect(
        v.errors.single.arbKey,
        'settings_settings_api_backup_legacy_format',
      );
    });

    test('صيغة غريبة ← unknown_format', () {
      final v = parseBackupJson(jsonEncode({'format': 'other'}));
      expect(v.ok, isFalse);
      expect(
        v.errors.single.arbKey,
        'settings_settings_api_backup_unknown_format',
      );
    });

    test('إصدار مفقود ← version_missing', () {
      final v = parseBackupJson(
        jsonEncode({'format': 'teacher-app-backup'}),
      );
      expect(v.ok, isFalse);
      expect(
        v.errors.single.arbKey,
        'settings_settings_api_backup_version_missing',
      );
    });

    test('إصدار أحدث ← version_too_new (2 مقابل 1)', () {
      final v = parseBackupJson(
        jsonEncode({'format': 'teacher-app-backup', 'version': 2}),
      );
      expect(v.ok, isFalse);
      final error = v.errors.single;
      expect(
        error.arbKey,
        'settings_settings_api_backup_version_too_new',
      );
      expect(error.version, 2);
      expect(error.supported, backupVersion);
      expect(
        localizeBackupValidationError(_l10n, error),
        _l10n.settings_settings_api_backup_version_too_new('1', '2'),
      );
    });

    test('قسم data مفقود ← data_missing', () {
      final v = parseBackupJson(
        jsonEncode({'format': 'teacher-app-backup', 'version': 1}),
      );
      expect(v.ok, isFalse);
      expect(
        v.errors.single.arbKey,
        'settings_settings_api_backup_data_missing',
      );
    });

    test('قسم ليس قائمة ← section_not_list (بتسمية الجدول)', () {
      final v = parseBackupJson(
        jsonEncode({
          'format': 'teacher-app-backup',
          'version': 1,
          'data': {
            'groups': {'id': 'g1'},
          },
        }),
      );
      expect(v.ok, isFalse);
      final error = v.errors.single;
      expect(
        error.arbKey,
        'settings_settings_api_backup_section_not_list',
      );
      expect(error.tableKey, 'groups');
      expect(
        localizeBackupValidationError(_l10n, error),
        _l10n.settings_settings_api_backup_section_not_list(
          backupTableLabel(_l10n, 'groups'),
        ),
      );
    });

    test('صفوف غير كائنات ← section_bad_rows', () {
      final v = parseBackupJson(
        jsonEncode({
          'format': 'teacher-app-backup',
          'version': 1,
          'data': {
            'groups': ['g1'],
          },
        }),
      );
      expect(v.ok, isFalse);
      expect(
        v.errors.single.arbKey,
        'settings_settings_api_backup_section_bad_rows',
      );
      expect(v.errors.single.tableKey, 'groups');
    });

    test('إعدادات ليست كائنًا ← settings_invalid', () {
      final v = parseBackupJson(
        jsonEncode({
          'format': 'teacher-app-backup',
          'version': 1,
          'data': {
            'teacher_settings': 'x',
          },
        }),
      );
      expect(v.ok, isFalse);
      expect(
        v.errors.single.arbKey,
        'settings_settings_api_backup_settings_invalid',
      );
    });

    test('فارغة (صفر صفوف بلا إعدادات) ← empty', () {
      final v = parseBackupJson(
        jsonEncode({
          'format': 'teacher-app-backup',
          'version': 1,
          'data': <String, Object?>{},
        }),
      );
      expect(v.ok, isFalse);
      expect(v.errors.single.arbKey, 'settings_settings_api_backup_empty');
    });

    test('أخطاء الأقسام تُجمع كلها بلا توقف عند الأول', () {
      final v = parseBackupJson(
        jsonEncode({
          'format': 'teacher-app-backup',
          'version': 1,
          'data': {
            'groups': {'id': 'g1'},
            'students': ['s1'],
          },
        }),
      );
      expect(v.ok, isFalse);
      expect(v.errors.length, 2);
      expect(
        v.errors.map((e) => e.tableKey),
        containsAll(['groups', 'students']),
      );
    });

    test('صالحة كاملة: إصدار + تاريخ + معرّف + عدّادات + إعدادات', () {
      final v = parseBackupJson(_validFixture());
      expect(v.ok, isTrue);
      expect(v.errors, isEmpty);
      expect(v.version, 1);
      expect(v.exportedAt, DateTime.parse('2026-11-28T16:30:00.000Z'));
      expect(v.sourceTeacherId, 'fake-teacher');
      expect(v.counts['groups'], 2);
      expect(v.counts['students'], 1);
      expect(v.hasSettings, isTrue);
    });

    test('صالحة بإعدادات فقط (صفر صفوف) — ليست فارغة', () {
      final v = parseBackupJson(
        jsonEncode({
          'format': 'teacher-app-backup',
          'version': 1,
          'data': {
            'teacher_settings': {'theme': 'light'},
          },
        }),
      );
      expect(v.ok, isTrue);
      expect(v.hasSettings, isTrue);
    });
  });

  group('FakeBackupRepository.importJson — حتمي بلا كتابة', () {
    test('ملف غير صالح ← AppError بمفتاح التحقق الأول', () async {
      final repo = FakeBackupRepository();
      await expectLater(
        repo.importJson('fake-teacher', 'مش json'),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'settings_settings_api_backup_not_json',
          ),
        ),
      );
    });

    test('النسخة الصالحة: موجود يُتخطى + جديد يُستورَد + تقرير الـ28',
        () async {
      final repo = FakeBackupRepository();
      final report = await repo.importJson(
        'fake-teacher',
        _validFixture(),
      );
      expect(report.tables.length, 28);
      expect(report.totalImported, 2);
      expect(report.totalSkipped, 1);
      expect(report.totalFailed, 0);
      expect(report.settingsUpdated, isTrue);
      expect(report.errorSamples, isEmpty);
      final groups = report.tables.firstWhere((t) => t.key == 'groups');
      expect((groups.imported, groups.skipped), (1, 1));
    });

    test('الذهاب والإياب: تصدير الـFake ثم استيراده = كل شيء متخطى', () async {
      final repo = FakeBackupRepository();
      final download = await repo.exportJson('fake-teacher');
      final report = await repo.importJson(
        'fake-teacher',
        download.content,
      );
      expect(report.totalImported, 0);
      expect(report.totalSkipped, download.rowCount);
      expect(report.totalFailed, 0);
    });
  });

  group('BackupViewModel — الاستعادة', () {
    test('لصق صالح ← ملخص + بلا ملاحظة حساب آخر', () async {
      final container = _container();
      final vm = container.read(backupViewModelProvider.notifier);
      await vm.checkPastedRestore(_validFixture());
      final state = container.read(backupViewModelProvider);
      expect(state.restoreValidation?.ok, isTrue);
      expect(state.restoreValidation?.counts['groups'], 2);
      expect(state.restoreFromOther, isFalse);
      expect(state.restoreReport, isNull);
    });

    test('لصق من حساب تاني ← restoreFromOther (معلوماتية فقط)', () async {
      final container = _container();
      final vm = container.read(backupViewModelProvider.notifier);
      await vm.checkPastedRestore(
        _validFixture(teacherId: 'other-teacher'),
      );
      final state = container.read(backupViewModelProvider);
      expect(state.restoreValidation?.ok, isTrue);
      expect(state.restoreFromOther, isTrue);
    });

    test('لصق فاسد ← تحقق فاشل + بلا تقرير', () async {
      final container = _container();
      final vm = container.read(backupViewModelProvider.notifier);
      await vm.checkPastedRestore('مش json');
      final state = container.read(backupViewModelProvider);
      expect(state.restoreValidation?.ok, isFalse);
      expect(
        state.restoreValidation?.errors.single.arbKey,
        'settings_settings_api_backup_not_json',
      );
      expect(state.restoreReport, isNull);
    });

    test('اختيار ملف صالح ← ملخص؛ والإلغاء ← بلا تغيير', () async {
      final container = _container(picker: _FakePicker(_validFixture()));
      final vm = container.read(backupViewModelProvider.notifier);
      await vm.pickRestoreFile();
      expect(
        container.read(backupViewModelProvider).restoreValidation?.ok,
        isTrue,
      );

      final cancelled = _container(picker: _FakePicker(null));
      final vm2 = cancelled.read(backupViewModelProvider.notifier);
      await vm2.pickRestoreFile();
      expect(
        cancelled.read(backupViewModelProvider).restoreValidation,
        isNull,
      );
    });

    test('إدخال جديد يمسح التقرير والتأكيد', () async {
      final container = _container();
      final vm = container.read(backupViewModelProvider.notifier);
      await vm.checkPastedRestore(_validFixture());
      vm.armRestoreConfirm();
      await vm.importBackup();
      expect(
        container.read(backupViewModelProvider).restoreReport,
        isNotNull,
      );
      await vm.checkPastedRestore(_validFixture());
      final state = container.read(backupViewModelProvider);
      expect(state.restoreReport, isNull);
      expect(state.restoreConfirming, isFalse);
    });

    test('تسليح/فك تسليح التأكيد', () async {
      final container = _container();
      final vm = container.read(backupViewModelProvider.notifier);
      vm.armRestoreConfirm();
      expect(
        container.read(backupViewModelProvider).restoreConfirming,
        isFalse,
      ); // بلا ملخص صالح — لا تسليح.
      await vm.checkPastedRestore(_validFixture());
      vm.armRestoreConfirm();
      expect(
        container.read(backupViewModelProvider).restoreConfirming,
        isTrue,
      );
      vm.disarmRestoreConfirm();
      expect(
        container.read(backupViewModelProvider).restoreConfirming,
        isFalse,
      );
    });

    test('استيراد بلا ملخص ← لا شيء (حماية الضغطة المبكرة)', () async {
      final container = _container();
      final vm = container.read(backupViewModelProvider.notifier);
      await vm.importBackup();
      expect(
        container.read(backupViewModelProvider).restoreReport,
        isNull,
      );
    });

    test('استيراد كامل: تقرير + مسح الملخص/اللصق/التأكيد', () async {
      final container = _container();
      final vm = container.read(backupViewModelProvider.notifier);
      await vm.checkPastedRestore(_validFixture());
      vm.armRestoreConfirm();
      await vm.importBackup();
      final state = container.read(backupViewModelProvider);
      expect(state.restoreReport, isNotNull);
      expect(state.restoreReport!.totalImported, 2);
      expect(state.restoreReport!.totalSkipped, 1);
      expect(state.restoreValidation, isNull);
      expect(state.restoreText, '');
      expect(state.restoreConfirming, isFalse);
      expect(state.restoreErrorKey, isNull);
    });

    test('فشل التنفيذ الكلي ← settings_import_failed', () async {
      final container = _container(repo: _FailingBackupRepository());
      final vm = container.read(backupViewModelProvider.notifier);
      await vm.checkPastedRestore(_validFixture());
      vm.armRestoreConfirm();
      await vm.importBackup();
      final state = container.read(backupViewModelProvider);
      expect(state.restoreErrorKey, 'settings_import_failed');
      expect(state.restoreReport, isNull);
    });

    test('فشل التحقق داخل importJson ← مفتاحه مباشرة', () async {
      final container = _container(
        repo: _ValidationFailingBackupRepository(),
      );
      final vm = container.read(backupViewModelProvider.notifier);
      await vm.checkPastedRestore(_validFixture());
      vm.armRestoreConfirm();
      await vm.importBackup();
      final state = container.read(backupViewModelProvider);
      expect(
        state.restoreErrorKey,
        'settings_settings_api_backup_not_json',
      );
    });
  });

  group('BackupRestoreCard — ويدجت', () {
    testWidgets('لصق فاسد ← صندوق خطأ التحقق', (tester) async {
      await tester.pumpWidget(_harness());
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      await _checkPaste(tester, 'مش json');
      expect(
        find.text(_l10n.settings_settings_api_backup_not_json),
        findsOneWidget,
      );
      expect(find.text(_l10n.settings_backup_import_action), findsNothing);
    });

    testWidgets('لصق صالح ← ملخص + زر استيراد', (tester) async {
      await tester.pumpWidget(_harness());
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      await _checkPaste(tester, _validFixture());
      expect(find.textContaining('النسخة سليمة'), findsOneWidget);
      expect(find.text(_l10n.settings_backup_import_action), findsOneWidget);
      // عدّاد المجموعات: صفان في الملخص.
      expect(find.text(_l10n.settings_backup_row_count(2)), findsOneWidget);
    });

    testWidgets('لصق من حساب تاني ← ملاحظة الحساب الآخر', (tester) async {
      await tester.pumpWidget(_harness());
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      await _checkPaste(
        tester,
        _validFixture(teacherId: 'other-teacher'),
      );
      expect(find.textContaining('من حساب تاني'), findsOneWidget);
    });

    testWidgets('اختيار ملف صالح ← ملخص', (tester) async {
      await tester.pumpWidget(
        _harness(picker: _FakePicker(_validFixture())),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      await _scrollTo(
        tester,
        find.text(_l10n.settings_backup_choose_file),
      );
      await tester.tap(find.text(_l10n.settings_backup_choose_file));
      await tester.pumpAndSettle();
      expect(find.textContaining('النسخة سليمة'), findsOneWidget);
    });

    testWidgets('تأكيد مزدوج ← تقرير الاستيراد', (tester) async {
      await tester.pumpWidget(_harness());
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      await _checkPaste(tester, _validFixture());
      // الضغطة الأولى تسلّح زر الخطر فقط — بلا تقرير بعد.
      await _scrollTo(
        tester,
        find.text(_l10n.settings_backup_import_action),
      );
      await tester.tap(find.text(_l10n.settings_backup_import_action));
      await tester.pump();
      expect(find.text(_l10n.settings_backup_import_confirm), findsOneWidget);
      expect(find.text(_l10n.settings_backup_imported_note), findsNothing);
      // الضغطة الثانية تنفّذ.
      await _scrollTo(
        tester,
        find.text(_l10n.settings_backup_import_confirm),
      );
      await tester.tap(find.text(_l10n.settings_backup_import_confirm));
      await tester.pumpAndSettle();
      // ملاحظة: سطر الملخص يضم لاحقة الإعدادات (`settings_updated`)
      // في نفس الـText — فالمطابقة هنا جزئية لا حرفية.
      expect(
        find.textContaining(
          _l10n.settings_backup_report_summary('2', '1'),
        ),
        findsOneWidget,
      );
      expect(find.text(_l10n.settings_backup_imported_note), findsOneWidget);
      // الملخص واللصق اتمسحا بعد النجاح.
      expect(find.textContaining('النسخة سليمة'), findsNothing);
    });

    testWidgets('فشل التنفيذ الكلي ← رسالة settings_import_failed',
        (tester) async {
      await tester.pumpWidget(_harness(repo: _FailingBackupRepository()));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      await _checkPaste(tester, _validFixture());
      await _scrollTo(
        tester,
        find.text(_l10n.settings_backup_import_action),
      );
      await tester.tap(find.text(_l10n.settings_backup_import_action));
      await tester.pump();
      await _scrollTo(
        tester,
        find.text(_l10n.settings_backup_import_confirm),
      );
      await tester.tap(find.text(_l10n.settings_backup_import_confirm));
      await tester.pumpAndSettle();
      expect(find.text(_l10n.settings_import_failed), findsOneWidget);
    });
  });
}

/// ريبو يفشل تنفيذ الاستيراد (شبكة) — بعد نجاح التحقق الجاف.
class _FailingBackupRepository extends FakeBackupRepository {
  @override
  Future<BackupImportReport> importJson(
    String teacherId,
    String jsonText,
  ) async {
    throw const AppError(
      kind: AppErrorKind.network,
      arbKey: 'common_network_error',
    );
  }
}

/// ريبو يفشل التحقق داخل `importJson` نفسه.
class _ValidationFailingBackupRepository extends FakeBackupRepository {
  @override
  Future<BackupImportReport> importJson(
    String teacherId,
    String jsonText,
  ) async {
    throw const AppError(
      kind: AppErrorKind.validation,
      arbKey: 'settings_settings_api_backup_not_json',
    );
  }
}
