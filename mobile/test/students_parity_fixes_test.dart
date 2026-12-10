import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/groups/data/fake_groups_repository.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/students/data/fake_students_repository.dart';
import 'package:mister/features/students/domain/models/student.dart';
import 'package:mister/features/students/ui/enroll_student_sheet.dart';
import 'package:mister/features/students/ui/student_card_sheet.dart';
import 'package:mister/features/students/ui/student_detail_view.dart';
import 'package:mister/features/students/ui/student_form_sheet.dart';
import 'package:mister/features/students/ui/students_list_view.dart';
import 'package:mister/features/plan/data/plan_repository.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';

List<Override> _overrides() => [
      studentsRepositoryProvider.overrideWithValue(FakeStudentsRepository()),
      groupsRepositoryProvider.overrideWithValue(FakeGroupsRepository()),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
      nowProvider.overrideWithValue(() => DateTime(2026, 11, 28, 18, 30)),
      teacherRepositoryProvider.overrideWithValue(FakeTeacherRepository()),
      authGatewayProvider.overrideWithValue(FakeAuthGateway()),
      planRepositoryProvider.overrideWithValue(FakePlanRepository()),
    ];

Widget _harness(Widget child) => ProviderScope(
      overrides: _overrides(),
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
        home: Scaffold(body: child),
      ),
    );

void main() {
  setUp(() {
    FakeDatabase.nowFn = () => DateTime(2026, 11, 28, 18, 30);
  });

  group('حراس الريبو الوهمي (مرآة الويب)', () {
    test('الأرصدة: موجب = باقي، وبلا صف = بلا فواتير', () async {
      final repo = FakeStudentsRepository();
      final balances = await repo.balances(FakeDatabase.teacherId);
      expect(balances['s2'], greaterThan(0));
      expect(balances.containsKey('s9'), isFalse);
    });

    test('تسجيل جديد في مجموعة ممتلئة مرفوض، والتحديث معفى', () async {
      final repo = FakeStudentsRepository();
      final db = FakeDatabase.instance;
      final group = db.groups.firstWhere((g) => g.capacity != null);
      final memberIds = db.enrollments
          .where((e) => e.groupId == group.id)
          .map((e) => e.studentId)
          .toSet();
      final outsider = db.students.firstWhere(
        (s) => !memberIds.contains(s.id) && !s.paused,
      );
      // اجعل السعة ممتلئة فعليًا بعدد النشطين الحالي.
      final activeCount = db.enrollments
          .where((e) => e.groupId == group.id)
          .where(
            (e) => !db.students.firstWhere((s) => s.id == e.studentId).paused,
          )
          .length;
      final idx = db.groups.indexWhere((g) => g.id == group.id);
      db.groups[idx] = Group(
        id: group.id,
        teacherId: group.teacherId,
        name: group.name,
        billingType: group.billingType,
        price: group.price,
        days: group.days,
        startTime: group.startTime,
        durationMinutes: group.durationMinutes,
        room: group.room,
        capacity: activeCount,
        assistantName: group.assistantName,
        links: group.links,
        archivedAt: group.archivedAt,
        createdAt: group.createdAt,
        updatedAt: group.updatedAt,
      );
      await expectLater(
        repo.enroll(
          FakeDatabase.teacherId,
          EnrollmentInput(studentId: outsider.id, groupId: group.id),
        ),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'students_enroll_group_full',
          ),
        ),
      );
      final member = db.students.firstWhere((s) => memberIds.contains(s.id));
      await repo.enroll(
        FakeDatabase.teacherId,
        EnrollmentInput(
          studentId: member.id,
          groupId: group.id,
          priceOverride: 123,
        ),
      );
    });

    test('بصمة الحذف: صاحب فواتير محجوب وبلا فواتير مسموح', () async {
      final repo = FakeStudentsRepository();
      final withInvoices =
          await repo.footprint(FakeDatabase.teacherId, 's2');
      expect(withInvoices.canDelete, isFalse);
      final clean = await repo.footprint(FakeDatabase.teacherId, 's9');
      expect(clean.canDelete, isTrue);
    });

    test('تكرار الرقم يُكتشف مع استبعاد النفس', () async {
      final repo = FakeStudentsRepository();
      final db = FakeDatabase.instance;
      final existing = db.students.firstWhere((s) => s.phone != null);
      final clash = await repo.findPhoneClash(
        FakeDatabase.teacherId,
        StudentInput(name: 'جديد', phone: existing.phone),
      );
      expect(clash?.id, existing.id);
      final self = await repo.findPhoneClash(
        FakeDatabase.teacherId,
        StudentInput(name: existing.name, phone: existing.phone),
        excludeStudentId: existing.id,
      );
      expect(self, isNull);
    });

    test('التعديل المتفائل يرفض نسخة قديمة', () async {
      final repo = FakeStudentsRepository();
      final student = FakeDatabase.instance.students.first;
      await expectLater(
        repo.update(
          FakeDatabase.teacherId,
          student.id,
          StudentInput(name: student.name),
          expectedUpdatedAt: DateTime(2020),
        ),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'students_form_conflict_error',
          ),
        ),
      );
    });
  });

  group('لقطات 375px', () {
    Future<void> loadFonts() async {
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
    }

    Future<void> shot(
      WidgetTester tester,
      String name,
      Widget screen,
    ) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_harness(screen));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 600));
      }
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/$name.png'),
      );
      await tester.pump(const Duration(seconds: 5));
    }

    testWidgets('قائمة الطلاب بشارات الرصيد الصحيحة', (tester) async {
      await loadFonts();
      await shot(
        tester,
        'parity_students_list_375',
        const StudentsListView(),
      );
    });

    testWidgets('ملف طالب بإجراءات الترويسة ومنطقة الخطر', (tester) async {
      await loadFonts();
      await shot(
        tester,
        'parity_student_detail_375',
        const StudentDetailView(studentId: 's2'),
      );
    });

    testWidgets('نموذج طالب بمجموعات checkbox', (tester) async {
      await loadFonts();
      await shot(
        tester,
        'parity_student_form_375',
        const StudentFormSheet(),
      );
    });

    testWidgets('ورقة تسجيل في مجموعة', (tester) async {
      await loadFonts();
      final student = FakeDatabase.instance.students.first;
      await shot(
        tester,
        'parity_enroll_sheet_375',
        EnrollStudentSheet(fixedStudent: student),
      );
    });

    testWidgets('الكارت الرقمي QR', (tester) async {
      await loadFonts();
      final student = FakeDatabase.instance.students.first;
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _harness(
          Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () => showStudentCardSheet(
                  context,
                  student: student,
                  groupNames: const ['مجموعة'],
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 600));
      }
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/parity_student_card_375.png'),
      );
    });
  });
}
