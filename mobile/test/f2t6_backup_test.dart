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
import 'package:mister/core/ui/format.dart';
import 'package:mister/features/backup/data/backup_repository.dart';
import 'package:mister/features/backup/data/backup_share_service.dart';
import 'package:mister/features/backup/data/fake_backup_repository.dart';
import 'package:mister/features/backup/domain/backup_builders.dart';
import 'package:mister/features/backup/domain/models/backup.dart';
import 'package:mister/features/backup/ui/backup_view.dart';
import 'package:mister/features/backup/ui/backup_view_model.dart';
import 'package:mister/features/grades/domain/models/assessment.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/settings/data/fake_settings_repository.dart';
import 'package:mister/features/settings/ui/delete_account_dialog.dart';
import 'package:mister/features/settings/ui/settings_view.dart';
import 'package:mister/features/students/domain/models/student.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:mister/l10n/app_localizations_ar.dart';

/// اختبارات F2-T6 — شاشة النسخ الاحتياطي (تصدير فقط — عقود v2.3 §8-7):
/// دوال نقية + ريبو Fake + فيوموديل + ويدجت (زر JSON + نوع CSV +
/// حالة التنبيه + قفل المالك + رابط حوار الحذف + صف الإعدادات).
final _anchor = DateTime(2026, 11, 28, 18, 30);

void _resetExportStamp() {
  FakeDatabase.instance.teacherSettings = FakeDatabase
      .instance
      .teacherSettings
      .copyWith(clearLastExportAt: true);
}

class _FakeShare implements BackupShareService {
  _FakeShare([this.outcome = ShareOutcome.shared]);

  final ShareOutcome outcome;
  final calls = <({String filename, String content, String mimeType})>[];

  @override
  Future<ShareOutcome> shareTextFile({
    required String filename,
    required String content,
    required String mimeType,
  }) async {
    calls.add((filename: filename, content: content, mimeType: mimeType));
    return outcome;
  }
}

class _NonOwnerBackupRepository extends FakeBackupRepository {
  @override
  Future<bool> isOwner(String teacherId) async => false;
}

List<Override> _fakeOverrides({
  BackupRepository? repo,
  BackupShareService? share,
}) => [
      backupRepositoryProvider.overrideWithValue(
        repo ?? FakeBackupRepository(),
      ),
      backupShareServiceProvider.overrideWithValue(
        share ?? _FakeShare(),
      ),
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
      nowProvider.overrideWithValue(() => _anchor),
    ];

Widget _harness(
  Widget child, {
  BackupRepository? repo,
  BackupShareService? share,
}) {
  return ProviderScope(
    overrides: _fakeOverrides(repo: repo, share: share),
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
}

Student _student(String id, String name, {bool paused = false}) =>
    Student(
      id: id,
      teacherId: FakeDatabase.teacherId,
      publicCode: 'ST${id}XY',
      name: name,
      grade: '3 ثانوي',
      school: 'مدرسة النور',
      paused: paused,
      phone: '01000000000',
      guardianName: 'ولي أمر $name',
      guardianPhone: '01110000000',
      createdAt: DateTime(2026, 1, 5, 9),
      updatedAt: DateTime(2026, 1, 5, 9),
    );

void main() {
  setUpAll(() {
    FakeDatabase.nowFn = () => _anchor;
    _resetExportStamp();
  });

  setUp(_resetExportStamp);

  group('عقد §8-7 — الثوابت والأسماء', () {
    test('الجداول الـ28 بالترتيب حرفيًا', () {
      expect(backupTables.length, 28);
      expect(backupTables.first.key, 'groups');
      expect(backupTables.last.key, 'at_risk_followups');
      expect(
        backupTables.map((s) => s.key).toSet().length,
        28,
      );
      expect(backupFormat, 'teacher-app-backup');
      expect(backupVersion, 1);
      expect(backupDueDays, 30);
    });

    test('أسماء الملفات تحمل تاريخ اليوم', () {
      expect(
        backupFileName(DateTime(2026, 11, 29)),
        'mister-backup-2026-11-29.json',
      );
      expect(
        csvFileName(CsvKind.students, DateTime(2026, 11, 29)),
        'students-2026-11-29.csv',
      );
      expect(
        csvFileName(CsvKind.expenses, DateTime(2026, 11, 29)),
        'expenses-2026-11-29.csv',
      );
    });

    test('backupIsDue: null أو ≥ 30 يومًا', () {
      expect(backupIsDue(null, _anchor), isTrue);
      expect(
        backupIsDue(_anchor.subtract(const Duration(days: 29)), _anchor),
        isFalse,
      );
      expect(
        backupIsDue(
          _anchor.subtract(const Duration(days: 29, hours: 23)),
          _anchor,
        ),
        isFalse,
      );
      expect(
        backupIsDue(_anchor.subtract(const Duration(days: 30)), _anchor),
        isTrue,
      );
      expect(
        backupIsDue(_anchor.subtract(const Duration(days: 31)), _anchor),
        isTrue,
      );
    });
  });

  group('دوال CSV النقية — lib/csv.ts حرفيًا', () {
    test('csvEsc: فاصلة واقتباس وسطر وحقن صيغ', () {
      expect(csvEsc(null), '');
      expect(csvEsc(400.0), '400');
      expect(csvEsc(400.5), '400.5');
      expect(csvEsc('a,b'), '"a,b"');
      expect(csvEsc('say "hi"'), '"say ""hi"""');
      expect(csvEsc('a\nb'), '"a\nb"');
      expect(csvEsc('=2+2'), "'=2+2");
      expect(csvEsc('@cmd'), "'@cmd");
      expect(csvEsc('-50'), '-50');
      expect(csvEsc(-50), '-50');
      expect(csvEsc('عادي'), 'عادي');
    });

    test('toCsv: فاصل أسطر \\r\\n بلا BOM', () {
      expect(
        toCsv(
          ['a', 'b'],
          [
            [1, 'x,y'],
            [null, 'q"q'],
          ],
        ),
        'a,b\r\n1,"x,y"\r\n,"q""q"',
      );
      expect(buildCsvContent(['a'], []), '\uFEFFa');
    });
  });

  group('بناء ملف JSON النقي', () {
    test('الشكل: format/version/exported_at/teacher_id/data', () {
      final file = buildBackupFile(
        teacherId: 't1',
        exportedAt: _anchor,
        settingsRow: {'teacher_id': 't1'},
        tableRows: {
          'groups': [
            {'id': 'g1'},
          ],
        },
      );
      expect(file['format'], 'teacher-app-backup');
      expect(file['version'], 1);
      expect(file['exported_at'], '2026-11-28T18:30:00.000');
      expect(file['teacher_id'], 't1');
      final data = file['data'] as Map<String, dynamic>;
      expect(data.keys.first, 'teacher_settings');
      expect(data['teacher_settings'], {'teacher_id': 't1'});
      expect(data['groups'], [
        {'id': 'g1'},
      ]);
      // الغائب = قائمة فارغة؛ والمستثنى لا يظهر أبدًا.
      expect(data['students'], isEmpty);
      expect(data.containsKey('teachers'), isFalse);
      expect(data.containsKey('teacher_members'), isFalse);
      expect(data.containsKey('guardian_access_tokens'), isFalse);
      expect(data.containsKey('student_access_tokens'), isFalse);
      expect(data.containsKey('online_exam_tokens'), isFalse);
      expect(data.containsKey('enrolment_links'), isFalse);
      expect(data.keys.length, 29);
    });

    test('صف الإعدادات بأعمدة SETTINGS_COLS ومنها last_export_at', () {
      final row = teacherSettingsRow(FakeDatabase.instance.teacherSettings);
      expect(row['teacher_id'], FakeDatabase.teacherId);
      expect(row['theme'], 'auto');
      expect(row.containsKey('last_export_at'), isTrue);
      expect(row['portal_link_ttl_days'], 30);
    });
  });

  group('صفوف CSV النقية', () {
    final l10n = AppLocalizationsAr();

    test('الطلاب: المجموعات بفاصل «، » والحالة موقوف/نشط', () {
      final group = Group(
        id: 'g1',
        teacherId: FakeDatabase.teacherId,
        name: 'فيزياء السبت',
        billingType: BillingType.monthlyFixed,
        price: 400.0,
        days: const [6],
        startTime: '16:00:00',
        durationMinutes: 90,
        createdAt: DateTime(2026, 1, 5, 9),
        updatedAt: DateTime(2026, 1, 5, 9),
      );
      final rows = studentsCsvRows(
        l10n: l10n,
        students: [
          _student('s1', 'أحمد'),
          _student('s2', 'سارة', paused: true),
        ],
        groups: [group],
        enrollments: [
          Enrollment(
            id: 'e1',
            teacherId: FakeDatabase.teacherId,
            studentId: 's1',
            groupId: 'g1',
            createdAt: DateTime(2026, 1, 5, 9),
          ),
        ],
      );
      expect(rows.length, 2);
      expect(rows[0][7], 'فيزياء السبت');
      expect(rows[0][8], 'نشط');
      expect(rows[1][7], '');
      expect(rows[1][8], 'موقوف');
      expect(csvHeaders(l10n, CsvKind.students).length, 10);
      expect(csvHeaders(l10n, CsvKind.students).first, 'الكود');
    });

    test('الدرجات: النسبة% والترتيب الأحدث أولًا', () {
      final assessment = Assessment(
        id: 'a1',
        teacherId: FakeDatabase.teacherId,
        groupId: 'g1',
        title: 'امتحان الجبر',
        type: AssessmentType.exam,
        assessDate: '2026-11-22',
        maxScore: 20.0,
        passScore: 10.0,
        createdAt: DateTime(2026, 1, 5, 9),
        updatedAt: DateTime(2026, 1, 5, 9),
      );
      final rows = scoresCsvRows(
        scores: [
          Score(
            teacherId: FakeDatabase.teacherId,
            assessmentId: 'a1',
            studentId: 's1',
            score: 18.0,
            source: ScoreSource.manual,
            createdAt: DateTime(2026, 1, 5, 9),
            updatedAt: DateTime(2026, 1, 5, 9),
          ),
        ],
        assessments: [assessment],
        students: [_student('s1', 'أحمد')],
        groups: const [],
      );
      expect(rows.length, 1);
      expect(rows[0][4], 18);
      expect(rows[0][5], 20);
      expect(rows[0][6], 90);
      expect(csvHeaders(l10n, CsvKind.scores).length, 7);
    });

    test('formatFullDate: «السبت 28 نوفمبر 2026» بأرقام لاتينية', () {
      expect(
        formatFullDate(l10n, DateTime(2026, 11, 28)),
        'السبت 28 نوفمبر 2026',
      );
    });
  });

  group('ريبو Fake — exportJson/exportCsv', () {
    test('exportJson: 52 صفًا من 28 جدولًا + صف الإعدادات', () async {
      final repo = FakeBackupRepository();
      final file = await repo.exportJson(FakeDatabase.teacherId);
      expect(file.filename, 'mister-backup-2026-11-28.json');
      expect(file.rowCount, 52);
      expect(file.tableCount, 28);
      final parsed = jsonDecode(file.content) as Map<String, dynamic>;
      expect(parsed['format'], 'teacher-app-backup');
      expect(parsed['version'], 1);
      final data = parsed['data'] as Map<String, dynamic>;
      expect((data['students'] as List).length, 10);
      expect((data['groups'] as List).length, 4);
      expect((data['enrollments'] as List).length, 13);
      expect((data['activity_log'] as List).length, 7);
      expect(data['guardians'], isEmpty);
      expect(data['invoices'], isEmpty);
      expect(data.containsKey('teachers'), isFalse);
      final settings = data['teacher_settings'] as Map<String, dynamic>;
      expect(settings['teacher_id'], FakeDatabase.teacherId);
      expect(settings['last_export_at'], isNull);
    });

    test('exportCsv: الطلاب 10 صفوف + الدرجات 10 + الفواتير ترويسات فقط',
        () async {
      final repo = FakeBackupRepository();
      final students = await repo.exportCsv(
        FakeDatabase.teacherId,
        CsvKind.students,
      );
      expect(students.filename, 'students-2026-11-28.csv');
      expect(students.rowCount, 10);
      expect(students.content.startsWith('\uFEFF'), isTrue);
      final lines = students.content.split('\r\n');
      expect(lines.length, 11);
      expect(lines.first, contains('الكود'));
      final scores = await repo.exportCsv(
        FakeDatabase.teacherId,
        CsvKind.scores,
      );
      expect(scores.rowCount, 10);
      final invoices = await repo.exportCsv(
        FakeDatabase.teacherId,
        CsvKind.invoices,
      );
      expect(invoices.rowCount, 0);
      expect(invoices.content.split('\r\n').length, 1);
    });

    test('touchLastExportAt يحدّث الطابع ولا يمس غيره', () async {
      final repo = FakeBackupRepository();
      expect(await repo.lastExportAt(FakeDatabase.teacherId), isNull);
      await repo.touchLastExportAt(FakeDatabase.teacherId);
      expect(
        await repo.lastExportAt(FakeDatabase.teacherId),
        _anchor,
      );
    });
  });

  group('فيوموديل — بناء ← مشاركة ← لمس ← إعادة تحميل', () {
    ProviderContainer container({BackupShareService? share}) =>
        ProviderContainer(overrides: _fakeOverrides(share: share));

    test('downloadJson الناجح يشارك ويلمس ويعيد التحميل', () async {
      final share = _FakeShare();
      final c = container(share: share);
      addTearDown(c.dispose);
      final notifier = c.read(backupViewModelProvider.notifier);
      await notifier.load();
      var state = c.read(backupViewModelProvider);
      expect((state.overview as UiData<BackupOverview>).value.isOwner, isTrue);
      expect(
        (state.overview as UiData<BackupOverview>).value.lastExportAt,
        isNull,
      );
      await notifier.downloadJson();
      state = c.read(backupViewModelProvider);
      expect(share.calls.length, 1);
      expect(share.calls.single.mimeType, 'application/json');
      expect(
        share.calls.single.filename,
        'mister-backup-2026-11-28.json',
      );
      expect(state.success, isNotNull);
      expect(state.success!.rowCount, 52);
      expect(state.success!.tableCount, 28);
      expect(
        (state.overview as UiData<BackupOverview>).value.lastExportAt,
        _anchor,
      );
    });

    test('exportCsv الناجح يشارك ملف النوع بتاريخ اليوم', () async {
      final share = _FakeShare();
      final c = container(share: share);
      addTearDown(c.dispose);
      final notifier = c.read(backupViewModelProvider.notifier);
      await notifier.load();
      await notifier.exportCsv(CsvKind.students);
      final state = c.read(backupViewModelProvider);
      expect(share.calls.length, 1);
      expect(share.calls.single.mimeType, 'text/csv');
      expect(share.calls.single.filename, 'students-2026-11-28.csv');
      expect(state.success!.kind, CsvKind.students);
      expect(state.success!.rowCount, 10);
      expect(
        (state.overview as UiData<BackupOverview>).value.lastExportAt,
        _anchor,
      );
    });

    test('إلغاء ورقة المشاركة: لا نجاح ولا لمس ولا خطأ', () async {
      final share = _FakeShare(ShareOutcome.dismissed);
      final c = container(share: share);
      addTearDown(c.dispose);
      final notifier = c.read(backupViewModelProvider.notifier);
      await notifier.load();
      await notifier.downloadJson();
      final state = c.read(backupViewModelProvider);
      expect(state.success, isNull);
      expect(state.errorKey, isNull);
      expect(
        (state.overview as UiData<BackupOverview>).value.lastExportAt,
        isNull,
      );
    });

    test('تعذّر المشاركة: مفتاحا *_create_failed القائمان', () async {
      final share = _FakeShare(ShareOutcome.unavailable);
      final c = container(share: share);
      addTearDown(c.dispose);
      final notifier = c.read(backupViewModelProvider.notifier);
      await notifier.load();
      await notifier.downloadJson();
      expect(
        c.read(backupViewModelProvider).errorKey,
        'settings_backup_create_failed',
      );
      await notifier.exportCsv(CsvKind.scores);
      final state = c.read(backupViewModelProvider);
      expect(state.errorKey, 'settings_export_create_failed');
      expect(state.errorKind, CsvKind.scores);
    });
  });

  group('ويدجت — شاشة /backup', () {
    testWidgets('تعرض الحالة والزر وصفوف CSV الستة', (tester) async {
      await tester.pumpWidget(_harness(const BackupView()));
      await tester.pumpAndSettle();
      expect(find.text('حالة النسخ الاحتياطي'), findsOneWidget);
      expect(find.text('لسه معملتش أي تصدير أو نسخة احتياطية'), findsOneWidget);
      expect(
        find.text('مفيش نسخة احتياطية حديثة — اعمل نسخة دلوقتي واحفظها بره التطبيق (ملفاتك أو بريدك).'),
        findsOneWidget,
      );
      expect(find.text('عمل نسخة الآن وتنزيلها'), findsOneWidget);
      expect(find.text('الطلاب'), findsOneWidget);
      expect(find.text('الفواتير'), findsOneWidget);
      expect(find.text('الدفعات'), findsOneWidget);
      expect(find.text('الحضور'), findsOneWidget);
      expect(find.text('الدرجات'), findsOneWidget);
      expect(find.text('المصروفات'), findsOneWidget);
      // فقرة المحتوى المدمجة (عقد §8-7): أسماء الجداول + الاستثناءات.
      expect(find.textContaining('المجموعات'), findsWidgets);
      expect(find.textContaining('فريق المساعدين'), findsOneWidget);
    });

    testWidgets('زر JSON: مشاركة ثم رسالة نجاح وتحديث آخر تصدير',
        (tester) async {
      final share = _FakeShare();
      await tester.pumpWidget(_harness(const BackupView(), share: share));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('عمل نسخة الآن وتنزيلها'));
      await tester.tap(find.text('عمل نسخة الآن وتنزيلها'));
      await tester.pumpAndSettle();
      expect(share.calls.length, 1);
      expect(
        share.calls.single.filename,
        'mister-backup-2026-11-28.json',
      );
      expect(find.textContaining('52 صف'), findsOneWidget);
      expect(
        find.textContaining('السبت 28 نوفمبر 2026'),
        findsOneWidget,
      );
      expect(
        find.text('النسخة حديثة (أقل من 30 يوم) — تنبيه النسخ الاحتياطي هيظهر تاني بعد 30 يوم من آخر تصدير.'),
        findsOneWidget,
      );
    });

    testWidgets('زر CSV للطلاب: مشاركة الملف ورسالة نجاح باسمه',
        (tester) async {
      final share = _FakeShare();
      await tester.pumpWidget(_harness(const BackupView(), share: share));
      await tester.pumpAndSettle();
      final row = find.ancestor(
        of: find.text('الطلاب'),
        matching: find.byType(Row),
      );
      await tester.ensureVisible(
        find.descendant(of: row, matching: find.text('تنزيل')),
      );
      await tester.tap(
        find.descendant(of: row, matching: find.text('تنزيل')),
      );
      await tester.pumpAndSettle();
      expect(share.calls.length, 1);
      expect(share.calls.single.filename, 'students-2026-11-28.csv');
      expect(find.textContaining('«الطلاب»'), findsOneWidget);
      expect(find.textContaining('10 صف'), findsOneWidget);
    });

    testWidgets('غير المالك: حالة «للمالك فقط» بلا بيانات ولا أزرار',
        (tester) async {
      await tester.pumpWidget(
        _harness(const BackupView(), repo: _NonOwnerBackupRepository()),
      );
      await tester.pumpAndSettle();
      expect(find.text('النسخ الاحتياطي للمالك فقط'), findsOneWidget);
      expect(find.text('عمل نسخة الآن وتنزيلها'), findsNothing);
      expect(find.text('تصدير CSV'), findsNothing);
    });
  });

  group('ربط الشاشة — حوار الحذف وصف الإعدادات', () {
    testWidgets('رابط تلميح الحذف يستدعي فتح /backup', (tester) async {
      var opened = false;
      await tester.pumpWidget(
        _harness(
          DeleteAccountDialog(onOpenBackup: () => opened = true),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('قبل الحذف: نزّل نسخة احتياطية كاملة من صفحة النسخ الاحتياطي.'),
        findsOneWidget,
      );
      await tester.tap(find.text('فتح صفحة النسخ الاحتياطي'));
      expect(opened, isTrue);
    });

    testWidgets('صف النسخ الاحتياطي في الإعدادات', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsRepositoryProvider
                .overrideWithValue(FakeSettingsRepository()),
            currentTeacherIdProvider
                .overrideWith((ref) async => FakeDatabase.teacherId),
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
            home: const Scaffold(body: SettingsView()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // الصف في أسفل صفحة طويلة — `ListView` يبني العناصر كسولًا
      // (SliverChildListDelegate) فلا يوجد في الشجرة قبل التمرير.
      // تمرير يدوي: `scrollUntilVisible` لا ينفع هنا لأن الشجرة
      // فيها عدة `Scrollable` (حقول النص لها قوابل تمرير داخلية)
      // فيرمي «Too many elements».
      for (var i = 0; i < 15; i++) {
        if (find.byIcon(Icons.backup_outlined).evaluate().isNotEmpty) {
          break;
        }
        await tester.fling(
          find.byType(ListView).first,
          const Offset(0, -600),
          1000,
        );
        await tester.pumpAndSettle();
      }
      expect(find.text('النسخ الاحتياطي'), findsOneWidget);
    });
  });
}
