import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/backup/data/backup_file_picker.dart';
import 'package:mister/features/backup/data/backup_share_service.dart';
import 'package:mister/features/backup/data/fake_backup_repository.dart';
import 'package:mister/features/backup/ui/backup_restore_card.dart';
import 'package:mister/features/backup/ui/backup_view.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:mister/l10n/app_localizations_ar.dart';

/// لقطات F3-T3 لبطاقة الاستعادة — 375px × فاتح/داكن، عربي RTL
/// (نفس هارنس لقطات F2-T6).
/// التوليد: `flutter test --update-goldens test/f3t3_backup_restore_screenshots_test.dart`
/// المرساة `FakeDatabase.nowFn` (سبت 2026-11-28 18:30) تثبّت
/// «آخر تصدير» في البذرة (null هنا — فالتنبيه ظاهر) وتاريخ تصدير
/// النسخة في الملخص، فلا تتعفّن اللقطة مع مرور الأيام.
final _l10n = AppLocalizationsAr();
final _anchor = DateTime(2026, 11, 28, 18, 30);

/// نسخة صالحة — نفس نسخة اختبارات الوحدة: مجموعة موجودة (`g1`) +
/// مجموعة جديدة + طالب جديد + إعدادات (مستورَد 2 / متخطى 1).
final _fixture = jsonEncode({
  'format': 'teacher-app-backup',
  'version': 1,
  'exported_at': '2026-11-28T16:30:00.000Z',
  'teacher_id': 'fake-teacher',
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

class _NoopShareService implements BackupShareService {
  @override
  Future<ShareOutcome> shareTextFile({
    required String filename,
    required String content,
    required String mimeType,
  }) async =>
      ShareOutcome.dismissed;
}

List<Override> _fakeOverrides() => [
      backupRepositoryProvider.overrideWithValue(FakeBackupRepository()),
      backupShareServiceProvider.overrideWithValue(_NoopShareService()),
      backupFilePickerProvider.overrideWithValue(_NoopPicker()),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
      nowProvider.overrideWithValue(() => _anchor),
    ];

class _NoopPicker implements BackupFilePicker {
  @override
  Future<String?> pickJsonText() async => null;
}

Widget _harness({required bool dark}) {
  return ProviderScope(
    overrides: _fakeOverrides(),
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
      theme: dark ? AppTheme.dark() : AppTheme.light(),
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

void main() {
  setUpAll(() async {
    FakeDatabase.nowFn = () => _anchor;
    FakeDatabase.instance.teacherSettings =
        FakeDatabase.instance.teacherSettings.copyWith(clearLastExportAt: true);
    TestWidgetsFlutterBinding.ensureInitialized();
    final loader = FontLoader('IBM Plex Sans Arabic');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      loader.addFont(
        rootBundle.load('assets/fonts/IBMPlexSansArabic-$weight.ttf'),
      );
    }
    await loader.load();
    final iconsLoader = FontLoader('MaterialIcons');
    iconsLoader.addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await iconsLoader.load();
  });

  for (final dark in [false, true]) {
    final suffix = dark ? 'dark' : 'light';

    testWidgets('لقطة ملخص ما قبل الاستيراد F3-T3 ($suffix)', (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_harness(dark: dark));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      // F3-T16: بطاقة الاستيراد السريع أضافت حقل نص آخر لنفس
      // الشاشة — الباحث يُحصَر في بطاقة الاستعادة.
      final pasteField = find.descendant(
        of: find.byType(BackupRestoreCard),
        matching: find.byType(TextField),
      );
      await _scrollTo(tester, pasteField);
      await tester.enterText(pasteField, _fixture);
      await tester.pump();
      await tester.tap(find.text(_l10n.settings_backup_check_pasted));
      await tester.pumpAndSettle();
      expect(find.textContaining('النسخة سليمة'), findsOneWidget);
      // تمرير حتى يظهر الملخص نفسه (لا حقل الإدخال فقط) في اللقطة.
      await _scrollTo(tester, find.textContaining('النسخة سليمة'));
      await expectLater(
        find.byType(BackupView),
        matchesGoldenFile('goldens/f3_restore_summary_$suffix.png'),
      );
    });

    testWidgets('لقطة تقرير الاستيراد F3-T3 ($suffix)', (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_harness(dark: dark));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      // F3-T16: بطاقة الاستيراد السريع أضافت حقل نص آخر لنفس
      // الشاشة — الباحث يُحصَر في بطاقة الاستعادة.
      final pasteField = find.descendant(
        of: find.byType(BackupRestoreCard),
        matching: find.byType(TextField),
      );
      await _scrollTo(tester, pasteField);
      await tester.enterText(pasteField, _fixture);
      await tester.pump();
      await tester.tap(find.text(_l10n.settings_backup_check_pasted));
      await tester.pumpAndSettle();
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
      await _scrollTo(
        tester,
        find.textContaining(
          _l10n.settings_backup_report_summary('2', '1'),
        ),
      );
      expect(
        find.textContaining(
          _l10n.settings_backup_report_summary('2', '1'),
        ),
        findsOneWidget,
      );
      await expectLater(
        find.byType(BackupView),
        matchesGoldenFile('goldens/f3_restore_report_$suffix.png'),
      );
    });
  }
}
