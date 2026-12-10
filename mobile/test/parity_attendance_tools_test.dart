import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/attendance/domain/celebration.dart';
import 'package:mister/features/attendance/domain/models/attendance.dart';
import 'package:mister/features/attendance/domain/wa_messages.dart';
import 'package:mister/features/attendance/ui/attendance_session_view.dart';
import 'package:mister/features/auth/domain/models/teacher.dart';
import 'package:mister/features/groups/data/fake_groups_repository.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/schedule/data/fake_schedule_repository.dart';
import 'package:mister/features/settings/data/fake_settings_repository.dart';
import 'package:mister/features/students/data/fake_students_repository.dart';
import 'package:mister/features/students/domain/models/student.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'f1t5_login_attendance_fakes.dart';

/// أدوات الحضور داخل الحصة (مزامنة الويب 2026-12-10): ماسح QR
/// بإدخال يدوي، بطاقة واتساب وصل/غادر + نسخ الكل، احتفال إكمال +
/// تراجع انصراف بخطوتين، روابط ملازم، تنبيه فواتير، بطاقة واجب
/// منظمة، وبطاقة صلاحية المساعد. ساعة مثبّتة سبت 2026-11-28 18:30؛
/// حصة g2 (رياضيات — فوترة حضور) الأحد 2026-11-29 وطلابها s3..s6.

const _sessionId = 'sess-g2-20261129';

class _FakeLauncher extends UrlLauncherPlatform {
  final launchedUrls = <String>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async => true;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launchedUrls.add(url);
    return true;
  }
}

AttendanceRecord _record(
  String studentId,
  AttendanceValue value, {
  DateTime? leftAt,
}) {
  return AttendanceRecord(
    teacherId: FakeDatabase.teacherId,
    sessionId: _sessionId,
    studentId: studentId,
    value: value,
    leftAt: leftAt,
    createdAt: DateTime(2026, 11, 29),
    updatedAt: DateTime(2026, 11, 29),
  );
}

Student _student({
  String? guardianName,
  String? guardianPhone,
  String? phone,
}) {
  return Student(
    id: 'sx',
    teacherId: 't1',
    publicCode: 'ABCD1234',
    name: 'أحمد محمد علي',
    phone: phone,
    guardianName: guardianName,
    guardianPhone: guardianPhone,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );
}

void main() {
  final pinnedNow = DateTime(2026, 11, 28, 18, 30);
  late _FakeLauncher launcher;
  late UrlLauncherPlatform previousLauncher;

  setUpAll(() async {
    FakeDatabase.nowFn = () => pinnedNow;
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

  setUp(() {
    launcher = _FakeLauncher();
    previousLauncher = UrlLauncherPlatform.instance;
    UrlLauncherPlatform.instance = launcher;
  });

  tearDown(() {
    UrlLauncherPlatform.instance = previousLauncher;
  });

  group('منطق نقي — احتفال ورسائل وروابط', () {
    test('الاحتفال: انتقال فقط، مرة واحدة، إخفاء عند الفك/الإغلاق', () {
      var t = CelebrationTracker.initial;
      // فتح مكتمل أصلًا: ملاحظة أولى تُسجَّل ولا تُطلق.
      t = t.observe('s1', true);
      expect(t.visibleSessionId, isNull);
      // فكّ ثم إعادة اكتمال انتقال حقيقي أثناء العمل — يحتفل
      // (دلالة الويب: الحماية من الفتح المكتمل فقط).
      t = t.observe('s1', false);
      t = t.observe('s1', true);
      expect(t.visibleSessionId, 's1');

      var u = CelebrationTracker.initial;
      u = u.observe('s2', false);
      expect(u.visibleSessionId, isNull);
      u = u.observe('s2', true);
      expect(u.visibleSessionId, 's2');
      u = u.observe('s2', false);
      expect(u.visibleSessionId, isNull);
      u = u.observe('s2', true);
      expect(u.visibleSessionId, isNull, reason: 'مرة واحدة لكل حصة');

      var v = CelebrationTracker.initial.observe('s3', false);
      v = v.observe('s3', true);
      v = v.dismiss();
      expect(v.visibleSessionId, isNull);
      // «غير جاهز» ليس ملاحظة.
      final w = CelebrationTracker.initial.observe('s4', null);
      expect(w.prevComplete, isEmpty);
    });

    test('حلّ ولي الأمر: مرتبط ثم حقول الطالب ثم بديل الاسم الأول', () {
      final linked = resolveGuardianForStudent(
        _student(guardianName: 'اسم قديم', guardianPhone: '0100'),
        const GuardianContact(name: 'أم أحمد', phone: '0111'),
        guardianFallback: (f) => 'ولي أمر $f',
      );
      expect(linked.name, 'أم أحمد');
      expect(linked.phone, '0111');

      final fallback = resolveGuardianForStudent(
        _student(phone: '0122'),
        null,
        guardianFallback: (f) => 'ولي أمر $f',
      );
      expect(fallback.name, 'ولي أمر أحمد');
      expect(fallback.phone, '0122');
    });

    test('روابط واتساب وصل/غياب بنص مرمّز، وبلا رقم = null', () {
      const texts = (
        arrivalMessage: _arrival,
        departureMessage: _departure,
        arrivalPlace: _arrivalPlace,
        departurePlace: _departurePlace,
        guardianFallback: _fallback,
      );
      const ctx = AttendanceWaContext(
        sessionDate: '2026-11-29',
        groupName: 'رياضيات',
        centreName: 'سنتر النور',
      );
      final url = arrivalWaUrl(
        _student(guardianPhone: '01110000003'),
        null,
        ctx,
        texts,
      );
      expect(url, startsWith('https://wa.me/201110000003?text='));
      expect(
        Uri.decodeComponent(url!.split('text=').last),
        contains('إلى سنتر النور'),
      );
      expect(
        arrivalWaUrl(_student(), null, ctx, texts),
        isNull,
      );
      final absence = absenceWaUrl(
        _student(guardianPhone: '01110000003'),
        null,
        guardianFallback: _fallback,
        message: ({required guardian, required name, required date}) =>
            'غياب $name $date',
        sessionDate: '2026-11-29',
      );
      expect(absence, startsWith('https://wa.me/201110000003?text='));
    });

    test('رابط خارجي آمن: http/https فقط', () {
      expect(
        safeExternalUrl(' https://example.com/a '),
        'https://example.com/a',
      );
      expect(safeExternalUrl('javascript:alert(1)'), isNull);
      expect(safeExternalUrl('example.com'), isNull);
      expect(safeExternalUrl('  '), isNull);
    });
  });

  List<Override> overrides(
    FakeAttendanceRepository attendance, {
    TeacherMember? membership,
  }) =>
      [
        attendanceRepositoryProvider.overrideWithValue(attendance),
        scheduleRepositoryProvider.overrideWithValue(FakeScheduleRepository()),
        studentsRepositoryProvider.overrideWithValue(FakeStudentsRepository()),
        groupsRepositoryProvider.overrideWithValue(FakeGroupsRepository()),
        settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository()),
        currentTeacherIdProvider
            .overrideWith((ref) async => FakeDatabase.teacherId),
        currentMembershipProvider.overrideWith((ref) async => membership),
      ];

  Widget harness(
    FakeAttendanceRepository attendance, {
    TeacherMember? membership,
    bool dark = false,
  }) {
    return ProviderScope(
      overrides: overrides(attendance, membership: membership),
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
        home: const AttendanceSessionView(sessionId: _sessionId),
      ),
    );
  }

  void phoneSize(WidgetTester tester, {double height = 2400}) {
    tester.view.physicalSize = Size(375, height);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Future<void> settle(WidgetTester tester) async {
    // سلاسل الوهميات (250ms لكل نداء ريبو) + أدوات جانبية.
    await tester.pump(const Duration(milliseconds: 2600));
    await tester.pump();
  }

  testWidgets('البطاقات: فواتير وروابط وواجب وواتساب وملخص', (tester) async {
    phoneSize(tester);
    final attendance = FakeAttendanceRepository()
      ..hasInvoices = true
      ..rosterRows = [
        _record('s3', const AttendanceValue(status: AttendanceStatus.present)),
        _record('s4', const AttendanceValue(status: AttendanceStatus.absent)),
      ];
    // روابط ملازم على مجموعة g2 في القاعدة الوهمية المشتركة.
    final db = FakeDatabase.instance;
    final g2 = db.groups.firstWhere((g) => g.id == 'g2');
    db.groups[db.groups.indexOf(g2)] = _groupWithLinks(g2);
    addTearDown(() {
      db.groups[db.groups.indexOf(db.groups.firstWhere((g) => g.id == 'g2'))] =
          g2;
    });

    await tester.pumpWidget(harness(attendance));
    await settle(tester);

    // تنبيه الفواتير (فوترة حضور + فواتير صادرة) وقابل للإغلاق.
    expect(find.textContaining('تم إصدار فواتير هذا الشهر'), findsOneWidget);
    // روابط الملازم الآمنة فقط.
    expect(find.text('روابط الملازم والواجبات'), findsOneWidget);
    expect(find.text('https://example.com/handout.pdf'), findsOneWidget);
    expect(find.text('javascript:alert(1)'), findsNothing);
    // بطاقة الواجب المنظمة + بطاقة واتساب + ملخص بعدّادات ومسح.
    expect(find.text('تسليم الواجب'), findsOneWidget);
    expect(find.text('متابعة منظمة'), findsOneWidget);
    expect(find.text('تنبيهات ولي الأمر — واتساب'), findsOneWidget);
    expect(find.text('إرسال «وصل»'), findsOneWidget);
    expect(find.text('مسح QR'), findsOneWidget);
    expect(find.text('الكل حاضر'), findsOneWidget);
    // إبلاغ غياب للغائب.
    expect(find.text('إبلاغ ولي الأمر بالغياب'), findsOneWidget);

    await tester.tap(find.byTooltip('إغلاق تنبيه الفواتير'));
    await tester.pump();
    expect(find.textContaining('تم إصدار فواتير هذا الشهر'), findsNothing);
  });

  testWidgets('إرسال وصل يفتح wa.me ونسخ الكل ينسخ الرسائل', (tester) async {
    phoneSize(tester);
    final attendance = FakeAttendanceRepository()
      ..rosterRows = [
        _record('s3', const AttendanceValue(status: AttendanceStatus.present)),
      ];
    String? clipboard;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await tester.pumpWidget(harness(attendance));
    await settle(tester);

    await tester.tap(find.text('إرسال «وصل»'));
    await tester.pump();
    expect(launcher.launchedUrls, hasLength(1));
    expect(launcher.launchedUrls.single, startsWith('https://wa.me/'));

    await tester.tap(find.text('نسخ كل الرسائل'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(clipboard, contains('بوصول الطالب'));
    expect(find.textContaining('اتنسخ 1 رسالة'), findsOneWidget);
  });

  testWidgets('الاحتفال يظهر عند الانتقال للاكتمال لا عند الفتح',
      (tester) async {
    phoneSize(tester);
    final attendance = FakeAttendanceRepository()
      ..rosterRows = [
        _record('s3', const AttendanceValue(status: AttendanceStatus.present)),
        _record('s4', const AttendanceValue(status: AttendanceStatus.present)),
        _record('s5', const AttendanceValue(status: AttendanceStatus.present)),
        // s6 بلا حالة — تعليمه يكمل الحصة.
      ];
    await tester.pumpWidget(harness(attendance));
    await settle(tester);
    expect(find.textContaining('الحضور اتاخد كله'), findsNothing);

    await tester.tap(find.text('حاضر').last);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.textContaining('الحضور اتاخد كله'), findsOneWidget);

    await tester.tap(find.byTooltip('إغلاق'));
    await tester.pump();
    expect(find.textContaining('الحضور اتاخد كله'), findsNothing);
  });

  testWidgets('تراجع الانصراف بخطوتين', (tester) async {
    phoneSize(tester);
    final attendance = FakeAttendanceRepository()
      ..rosterRows = [
        _record(
          's3',
          const AttendanceValue(status: AttendanceStatus.present),
          leftAt: DateTime(2026, 11, 29, 19, 5),
        ),
      ];
    await tester.pumpWidget(harness(attendance));
    await settle(tester);

    expect(find.textContaining('انصرف'), findsWidgets);
    await tester.tap(find.byTooltip('تراجع'));
    await tester.pump();
    expect(find.text('متأكد؟ اضغط تاني للتراجع'), findsOneWidget);
    expect(attendance.leftCleared, isEmpty);

    await tester.tap(find.text('متأكد؟ اضغط تاني للتراجع'));
    await settle(tester);
    expect(attendance.leftCleared, ['s3']);
  });

  testWidgets('مساعد بلا صلاحية حضور يرى بطاقة الصلاحية', (tester) async {
    phoneSize(tester);
    final attendance = FakeAttendanceRepository();
    final membership = TeacherMember(
      id: 'm1',
      teacherId: FakeDatabase.teacherId,
      userId: 'u-assistant',
      role: MemberRole.assistant,
      permissions: const MemberPermissions(),
      status: MemberStatus.active,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );
    await tester.pumpWidget(harness(attendance, membership: membership));
    await settle(tester);
    expect(find.text('لا صلاحية لتسجيل الحضور'), findsOneWidget);
    expect(find.textContaining('RLS'), findsOneWidget);
  });

  testWidgets('الماسح: إدخال يدوي يسجّل وكود مجهول يُرفض', (tester) async {
    phoneSize(tester, height: 812);
    final attendance = FakeAttendanceRepository();
    await tester.pumpWidget(harness(attendance));
    await settle(tester);

    await tester.scrollUntilVisible(find.text('مسح QR'), 200, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.text('مسح QR'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('مسح QR'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    // حالة كاميرا مصممة (لا اعتماد كاميرا) + عدّاد حي.
    expect(find.text('مسح QR — تسجيل حضور عند الباب'), findsOneWidget);
    expect(find.textContaining('لا توجد كاميرا متاحة'), findsOneWidget);
    expect(find.text('0/4 اتحضّروا'), findsOneWidget);

    await tester.tap(find.text('إدخال الكود يدوياً'));
    await tester.pump();
    // كود s3 = ST1003XY (بذور القاعدة الوهمية).
    await tester.enterText(find.byType(TextField), 'st1003xy');
    await tester.tap(find.text('تسجيل حاضر'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.textContaining('تم تسجيل حضور'), findsOneWidget);
    expect(
      attendance.saved['s3']?.status,
      AttendanceStatus.present,
    );

    await tester.enterText(find.byType(TextField), 'NOPE0000');
    await tester.tap(find.text('تسجيل حاضر'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.textContaining('مش موجود في الحصة دي'), findsOneWidget);

    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(
      find.widgetWithText(OutlinedButton, 'الرجوع لقائمة الحضور'),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('مسح QR — تسجيل حضور عند الباب'), findsNothing);
  });

  for (final dark in [false, true]) {
    final suffix = dark ? 'dark' : 'light';
    testWidgets('ذهبية 375px أدوات الحصة ($suffix)', (tester) async {
      phoneSize(tester, height: 812);
      final attendance = FakeAttendanceRepository()
        ..hasInvoices = true
        ..rosterRows = [
          _record(
            's3',
            const AttendanceValue(
              status: AttendanceStatus.present,
              homeworkDone: true,
            ),
            leftAt: DateTime(2026, 11, 29, 19, 5),
          ),
          _record('s4', const AttendanceValue(status: AttendanceStatus.absent)),
          _record('s5', const AttendanceValue(status: AttendanceStatus.late)),
        ];
      await tester.pumpWidget(harness(attendance, dark: dark));
      await settle(tester);
      await expectLater(
        find.byType(AttendanceSessionView),
        matchesGoldenFile('goldens/parity_attendance_tools_$suffix.png'),
      );
    });

    testWidgets('ذهبية 375px الماسح ($suffix)', (tester) async {
      phoneSize(tester, height: 812);
      final attendance = FakeAttendanceRepository()
        ..rosterRows = [
          _record(
            's3',
            const AttendanceValue(status: AttendanceStatus.present),
          ),
        ];
      await tester.pumpWidget(harness(attendance, dark: dark));
      await settle(tester);
      await tester.scrollUntilVisible(find.text('مسح QR'), 200, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('مسح QR'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/parity_attendance_scanner_$suffix.png'),
      );
    });
  }
}

String _fallback(String first) => 'ولي أمر $first';

String _arrivalPlace(String centre) => ' إلى $centre';
String _departurePlace(String centre) => ' من $centre';

String _arrival({
  required String guardian,
  required String name,
  required String place,
  required String group,
  required String date,
}) =>
    'أهلاً $guardian، وصول $name$place — $group $date';

String _departure({
  required String guardian,
  required String name,
  required String place,
  required String group,
  required String date,
}) =>
    'أهلاً $guardian، مغادرة $name$place — $group $date';

Group _groupWithLinks(Group group) {
  // Group بلا copyWith — إعادة بناء بنفس الحقول + روابط ملازم.
  return Group(
    id: group.id,
    teacherId: group.teacherId,
    name: group.name,
    billingType: group.billingType,
    price: group.price,
    days: group.days,
    startTime: group.startTime,
    durationMinutes: group.durationMinutes,
    room: group.room,
    capacity: group.capacity,
    assistantName: group.assistantName,
    links: const ['https://example.com/handout.pdf', 'javascript:alert(1)'],
    archivedAt: group.archivedAt,
    createdAt: group.createdAt,
    updatedAt: group.updatedAt,
  );
}
