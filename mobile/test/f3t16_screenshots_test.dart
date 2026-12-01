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
import 'package:mister/features/error_log/data/error_log_repository.dart';
import 'package:mister/features/error_log/domain/error_report.dart';
import 'package:mister/features/error_log/ui/error_log_view.dart';
import 'package:mister/features/groups/data/fake_groups_repository.dart';
import 'package:mister/features/plan/data/plan_repository.dart';
import 'package:mister/features/students/data/fake_students_repository.dart';
import 'package:mister/features/students/import/data/import_file_picker.dart';
import 'package:mister/features/students/import/data/import_share_service.dart';
import 'package:mister/features/students/import/ui/student_import_view.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';

/// لقطات F3-T16: شاشة استيراد الطلاب (اختيار/معاينة/نتيجة) +
/// سجل أخطاء التطبيق (بيانات/غير مفعّل) — من الودجت الحقيقية
/// على بيانات Fake — 375px × فاتح/داكن، عربي RTL.
/// التوليد: `flutter test --update-goldens test/f3t16_screenshots_test.dart`
/// الساعة مثبّتة 2026-11-28 18:30 (مرساة FakeDatabase) ولقطة
/// السجل مبنية على نفس التاريخ فلا تتعفّن بانزياح الأيام.

class _FakePicker implements ImportFilePicker {
  @override
  Future<PickedImportFile?> pickImportFile() async {
    const csv = 'الاسم,موبايل الطالب,الصف\r\n'
        'طالب مستورد,01012345678,الصف الأول الثانوي\r\n'
        'طالبة مستوردة,01098765432,الصف الأول الثانوي\r\n'
        ',01099998888,\r\n';
    return PickedImportFile(
      name: 'طلاب.csv',
      bytes: Uint8List.fromList(utf8.encode(csv)),
    );
  }
}

class _FakeShare implements ImportShareService {
  @override
  Future<ImportShareOutcome> shareBytesFile({
    required String filename,
    required Uint8List bytes,
    required String mimeType,
  }) async =>
      ImportShareOutcome.shared;
}

/// لقطة سجل ثابتة على تاريخ التثبيت: خطآن اليوم وواحد قبل يومين.
ErrorLogData _fixedSnapshot() {
  final today = DateTime(2026, 11, 28, 18, 30);
  final entries = [
    ErrorLogEntry(
      createdAt: DateTime(2026, 11, 28, 9, 15),
      kind: ErrorReportKind.unhandled,
      message: 'Null check operator used on a null value',
    ),
    ErrorLogEntry(
      createdAt: DateTime(2026, 11, 28, 8, 2),
      kind: ErrorReportKind.render,
      message: 'RenderFlex overflowed by 12 pixels',
    ),
    ErrorLogEntry(
      createdAt: DateTime(2026, 11, 26, 21, 40),
      kind: ErrorReportKind.rejection,
      message: 'Future not completed',
    ),
  ];
  return ErrorLogData(
    buckets: bucketErrorDays(entries, today),
    todayCount: 2,
    latestMessage: entries.first.message,
  );
}

List<Override> _overrides({ErrorLogSnapshot? snapshot}) => [
      studentsRepositoryProvider.overrideWithValue(FakeStudentsRepository()),
      groupsRepositoryProvider.overrideWithValue(FakeGroupsRepository()),
      planRepositoryProvider.overrideWithValue(FakePlanRepository()),
      teacherRepositoryProvider.overrideWithValue(FakeTeacherRepository()),
      authGatewayProvider.overrideWithValue(FakeAuthGateway()),
      importFilePickerProvider.overrideWithValue(_FakePicker()),
      importShareServiceProvider.overrideWithValue(_FakeShare()),
      errorLogRepositoryProvider.overrideWithValue(
        FakeErrorLogRepository(snapshot: snapshot ?? _fixedSnapshot()),
      ),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
      nowProvider.overrideWithValue(() => DateTime(2026, 11, 28, 18, 30)),
    ];

Widget _harness(Widget child, {required bool dark, ErrorLogSnapshot? snapshot}) {
  return ProviderScope(
    overrides: _overrides(snapshot: snapshot),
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
      home: child,
    ),
  );
}

void _phoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(375, 812);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 2000));
  await tester.pump();
}

void main() {
  final pinnedNow = DateTime(2026, 11, 28, 18, 30);

  setUpAll(() async {
    FakeDatabase.nowFn = () => pinnedNow;
    // بيئة الاختبار لا تحمّل خطوط pubspec تلقائيًا — حمّل IBM Plex
    // Sans Arabic صراحة حتى تُرسَم الحروف العربية لا مربعات بديلة
    // (نفس هارنس screenshots_test.dart — بدونه اللقطات توفو).
    TestWidgetsFlutterBinding.ensureInitialized();
    final loader = FontLoader('IBM Plex Sans Arabic');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      loader.addFont(
        rootBundle.load('assets/fonts/IBMPlexSansArabic-$weight.ttf'),
      );
    }
    await loader.load();
    // أيقونات Material خط أيضًا — تُحمَّل من حزمة الأصول حتى لا تظهر
    // كمربعات بديلة في اللقطات.
    final iconsLoader = FontLoader('MaterialIcons');
    iconsLoader.addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await iconsLoader.load();
  });

  group('F3-T16 — استيراد الطلاب', () {
    testWidgets('خطوة الاختيار — فاتح', (tester) async {
      _phoneSize(tester);
      const screen = StudentImportView();
      await tester.pumpWidget(_harness(screen, dark: false));
      await _settle(tester);
      await expectLater(
        find.byWidget(screen),
        matchesGoldenFile('goldens/f3t16_import_pick_light.png'),
      );
    });

    testWidgets('خطوة الاختيار — داكن', (tester) async {
      _phoneSize(tester);
      const screen = StudentImportView();
      await tester.pumpWidget(_harness(screen, dark: true));
      await _settle(tester);
      await expectLater(
        find.byWidget(screen),
        matchesGoldenFile('goldens/f3t16_import_pick_dark.png'),
      );
    });

    testWidgets('المعاينة بعد اختيار ملف — فاتح', (tester) async {
      _phoneSize(tester);
      const screen = StudentImportView();
      await tester.pumpWidget(_harness(screen, dark: false));
      await _settle(tester);
      await tester.tap(find.text('اختيار ملف Excel / CSV'));
      await _settle(tester);
      await expectLater(
        find.byWidget(screen),
        matchesGoldenFile('goldens/f3t16_import_preview_light.png'),
      );
    });

    testWidgets('نتيجة الاستيراد — فاتح', (tester) async {
      _phoneSize(tester);
      const screen = StudentImportView();
      await tester.pumpWidget(_harness(screen, dark: false));
      await _settle(tester);
      await tester.tap(find.text('اختيار ملف Excel / CSV'));
      await _settle(tester);
      await tester.tap(find.text('استيراد 2 طالب'));
      await _settle(tester);
      await expectLater(
        find.byWidget(screen),
        matchesGoldenFile('goldens/f3t16_import_done_light.png'),
      );
    });
  });

  group('F3-T16 — سجل أخطاء التطبيق', () {
    testWidgets('بيانات آخر ٧ أيام — فاتح', (tester) async {
      _phoneSize(tester);
      const screen = ErrorLogView();
      await tester.pumpWidget(_harness(screen, dark: false));
      await _settle(tester);
      await expectLater(
        find.byWidget(screen),
        matchesGoldenFile('goldens/f3t16_error_log_light.png'),
      );
    });

    testWidgets('بيانات آخر ٧ أيام — داكن', (tester) async {
      _phoneSize(tester);
      const screen = ErrorLogView();
      await tester.pumpWidget(_harness(screen, dark: true));
      await _settle(tester);
      await expectLater(
        find.byWidget(screen),
        matchesGoldenFile('goldens/f3t16_error_log_dark.png'),
      );
    });

    testWidgets('حالة «مش مفعّل» — فاتح', (tester) async {
      _phoneSize(tester);
      const screen = ErrorLogView();
      await tester.pumpWidget(
        _harness(screen, dark: false, snapshot: const ErrorLogNotActive()),
      );
      await _settle(tester);
      await expectLater(
        find.byWidget(screen),
        matchesGoldenFile('goldens/f3t16_error_log_not_active_light.png'),
      );
    });
  });
}
