import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/groups/data/fake_groups_repository.dart';
import 'package:mister/features/plan/data/plan_repository.dart';
import 'package:mister/features/students/data/fake_students_repository.dart';
import 'package:mister/features/students/import/data/import_file_picker.dart';
import 'package:mister/features/students/import/data/import_share_service.dart';
import 'package:mister/features/students/import/ui/student_import_view.dart';
import 'package:mister/l10n/app_localizations.dart';

/// منتقي ملف وهمي يرجع CSV ثابتًا (صف صالح + صف بلا اسم).
class _FakePicker implements ImportFilePicker {
  @override
  Future<PickedImportFile?> pickImportFile() async {
    const csv = 'الاسم,موبايل الطالب\r\n'
        'طالب مستورد,01012345678\r\n'
        ',01099998888\r\n';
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

/// F3-T16 — تدفق شاشة الاستيراد على الودجت الحقيقية ببيانات
/// وهمية: اختيار ⇒ معاينة (جاهز/خطأ) ⇒ استيراد ⇒ نتيجة.
void main() {
  testWidgets('التدفق الكامل: اختيار ثم معاينة ثم استيراد', (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          studentsRepositoryProvider
              .overrideWithValue(FakeStudentsRepository()),
          groupsRepositoryProvider.overrideWithValue(FakeGroupsRepository()),
          planRepositoryProvider.overrideWithValue(FakePlanRepository()),
          importFilePickerProvider.overrideWithValue(_FakePicker()),
          importShareServiceProvider.overrideWithValue(_FakeShare()),
          currentTeacherIdProvider
              .overrideWith((ref) async => FakeDatabase.teacherId),
          nowProvider.overrideWithValue(() => DateTime(2026, 11, 28, 18, 30)),
        ],
        child: MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: AppTheme.light(),
          home: const StudentImportView(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2000));

    // خطوة الاختيار.
    expect(find.text('اختيار ملف Excel / CSV'), findsOneWidget);

    await tester.tap(find.text('اختيار ملف Excel / CSV'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2000));
    await tester.pump();

    // المعاينة: جاهز ١ + خطأ ١ (صف بلا اسم) وزر الاستيراد بعدد ١.
    expect(find.text('جاهز 1'), findsOneWidget);
    expect(find.text('استيراد 1 طالب'), findsOneWidget);

    await tester.tap(find.text('استيراد 1 طالب'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2000));
    await tester.pump();

    // النتيجة: أُنشئ ١.
    expect(find.text('أُنشئ 1'), findsOneWidget);
  });
}
