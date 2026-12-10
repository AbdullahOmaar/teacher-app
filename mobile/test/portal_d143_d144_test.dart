// انحدار D143 + D144 — مزامنة بوابة الطالب مع الويب:
// أرشفة المجموعات (0138: start_time/slots null + archived +
// active_group_count) وشارات/ملخص الفواتير (خالصة/مسدد بدفعة فعلية فقط).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_theme.dart';
import 'package:mister/features/auth/data/app_lock_service.dart';
import 'package:mister/features/portal/data/fake_exams_repository.dart';
import 'package:mister/features/portal/data/fake_portal_auth_service.dart';
import 'package:mister/features/portal/data/fake_portal_repository.dart';
import 'package:mister/features/portal/data/portal_auth_service.dart';
import 'package:mister/features/portal/domain/models/portal.dart';
import 'package:mister/features/portal/ui/portal_mode_view.dart';
import 'package:mister/l10n/app_localizations.dart';

StudentPortalInvoice _invoice({
  String status = 'issued',
  double total = 500,
  double paid = 0,
  double balance = 500,
  bool isPaid = false,
}) =>
    StudentPortalInvoice(
      periodMonth: '2026-11-01',
      groupName: 'مجموعة تجريبية',
      total: total,
      paid: paid,
      balance: balance,
      isPaid: isPaid,
      status: status,
    );

class _MemoryStore implements SecureKeyValueStore {
  final Map<String, String> values = {};

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> delete(String key) async => values.remove(key);
}

/// نظرة طالب بعد 0138: مجموعة مؤرشفة واحدة (لا نشطة) وفواتير
/// ملغاة/صفرية فقط — السيناريو الذي كان يكسر/يكذب قبل D143/D144.
class _ArchivedPortalRepository extends FakePortalRepository {
  @override
  Future<StudentPortalOverview> studentOverview(String rawToken) async {
    return const StudentPortalOverview(
      studentName: 'طالب تجريبي',
      studentCode: 'T-001',
      studentGrade: 'الصف الثالث',
      activeGroupCount: 0,
      brand: PortalBrand(
        name: 'منصة تجريبية',
        logoUrl: null,
        accent: '#2563eb',
        showMascot: true,
      ),
      sections: {
        StudentSectionKey.schedule: true,
        StudentSectionKey.homework: true,
        StudentSectionKey.grades: true,
        StudentSectionKey.money: true,
      },
      attendanceRate: 92,
      balance: 0,
      groups: [
        PortalGroup(
          name: 'مجموعة مؤرشفة',
          days: [1, 3],
          startTime: null,
          slots: [],
          room: null,
          links: [],
          archived: true,
        ),
      ],
      upcomingSessions: [],
      homework: [],
      homeworkMarked: 0,
      homeworkSubmitted: 0,
      grades: [],
      examResults: [],
      invoices: [
        StudentPortalInvoice(
          periodMonth: '2026-11-01',
          groupName: 'مجموعة مؤرشفة',
          total: 0,
          paid: 0,
          balance: 0,
          isPaid: true,
          status: 'voided',
        ),
        StudentPortalInvoice(
          periodMonth: '2026-10-01',
          groupName: 'مجموعة مؤرشفة',
          total: 0,
          paid: 0,
          balance: 0,
          isPaid: true,
        ),
      ],
      recentPayments: [],
    );
  }
}

Widget _harness() {
  return ProviderScope(
    overrides: [
      portalAuthServiceProvider.overrideWithValue(FakePortalAuthService()),
      portalRepositoryProvider.overrideWithValue(_ArchivedPortalRepository()),
      examsRepositoryProvider.overrideWithValue(FakeExamsRepository()),
      portalSessionStoreProvider
          .overrideWithValue(PortalSessionStore(_MemoryStore())),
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
      home: const Scaffold(
        body: PortalModeView(
          role: PortalAccountRole.student,
          rawToken: 'fake-token',
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(() async {
    // نمط screenshots_test.dart — بلا FontLoader الذهبيات tofu.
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

  group('D143 — نموذج المجموعة المؤرشفة', () {
    test('start_time/slots بقيمة null لا يكسر القراءة', () {
      final group = PortalGroup.fromJson({
        'name': 'مجموعة مؤرشفة',
        'days': [1, 3],
        'start_time': null,
        'slots': null,
        'room': null,
        'links': <String>[],
        'archived': true,
      });
      expect(group.archived, isTrue);
      expect(group.startTime, isNull);
      expect(group.slots, isEmpty);
    });

    test('غياب الحقول على الدالة القديمة يقرأ نشطة بلا كسر', () {
      final group = PortalGroup.fromJson({
        'name': 'مجموعة نشطة',
        'days': [1],
        'start_time': '16:00:00',
        'slots': [
          {'day': 1, 'start_time': '16:00:00'},
        ],
        'room': 'قاعة 1',
        'links': <String>[],
      });
      expect(group.archived, isFalse);
      expect(group.startTime, '16:00:00');
    });

    test('active_group_count يُقرأ وغيابه null', () {
      Map<String, dynamic> overviewJson(Map<String, dynamic> student) => {
            'student': student,
            'sections': <String, dynamic>{},
            'balance': 0,
            'groups': <dynamic>[],
            'upcoming_sessions': <dynamic>[],
            'homework': <dynamic>[],
            'grades': <dynamic>[],
            'exam_results': <dynamic>[],
            'invoices': <dynamic>[],
            'recent_payments': <dynamic>[],
          };
      final withCount = StudentPortalOverview.fromJson(
        overviewJson({
          'name': 'طالب',
          'code': 'T-1',
          'grade': null,
          'active_group_count': 0,
        }),
      );
      expect(withCount.activeGroupCount, 0);
      final without = StudentPortalOverview.fromJson(
        overviewJson({'name': 'طالب', 'code': 'T-1', 'grade': null}),
      );
      expect(without.activeGroupCount, isNull);
    });
  });

  group('D144 — شارة الفاتورة', () {
    test('الملغاة ملغاة مهما كانت الأرقام', () {
      expect(
        studentPortalInvoiceBadge(
          _invoice(status: 'voided', total: 0, balance: 0, isPaid: true),
        ),
        StudentPortalInvoiceBadge.voided,
      );
    });

    test('خالصة بدفعة فعلية فقط', () {
      expect(
        studentPortalInvoiceBadge(
          _invoice(paid: 500, balance: 0, isPaid: true),
        ),
        StudentPortalInvoiceBadge.paid,
      );
      // is_paid من الرصيد بلا دفع — ليست خالصة.
      expect(
        studentPortalInvoiceBadge(_invoice(balance: 0, isPaid: true)),
        StudentPortalInvoiceBadge.remaining,
      );
    });

    test('الصفرية بلا دفع بدون مستحق', () {
      expect(
        studentPortalInvoiceBadge(
          _invoice(total: 0, balance: 0, isPaid: true),
        ),
        StudentPortalInvoiceBadge.nothingDue,
      );
    });

    test('غير المدفوعة متبقٍّ وغياب status يفترض issued', () {
      expect(
        studentPortalInvoiceBadge(_invoice()),
        StudentPortalInvoiceBadge.remaining,
      );
      final parsed = StudentPortalInvoice.fromJson({
        'period_month': '2026-11-01',
        'group_name': 'مجموعة',
        'total': 500,
        'paid': 0,
        'balance': 500,
        'is_paid': false,
      });
      expect(parsed.status, 'issued');
    });
  });

  group('D144 — ملخص الموقف المالي', () {
    test('رصيد موجب = مستحق', () {
      expect(
        studentPortalSummaryState(balance: 300, invoices: [_invoice()]),
        StudentPortalSummaryState.due,
      );
    });

    test('بلا فواتير = لا فواتير', () {
      expect(
        studentPortalSummaryState(balance: 0, invoices: const []),
        StudentPortalSummaryState.noInvoices,
      );
    });

    test('كل الفواتير ملغاة = مفيش مستحق لا مسدد', () {
      expect(
        studentPortalSummaryState(
          balance: 0,
          invoices: [
            _invoice(status: 'voided', total: 0, balance: 0, isPaid: true),
          ],
        ),
        StudentPortalSummaryState.noDues,
      );
    });

    test('فواتير صفرية بلا دفع = مفيش مستحق', () {
      expect(
        studentPortalSummaryState(
          balance: 0,
          invoices: [_invoice(total: 0, balance: 0, isPaid: true)],
        ),
        StudentPortalSummaryState.noDues,
      );
    });

    test('دفعة فعلية على فاتورة حية = مسدد', () {
      expect(
        studentPortalSummaryState(
          balance: 0,
          invoices: [
            _invoice(status: 'voided', total: 0, balance: 0, isPaid: true),
            _invoice(paid: 500, balance: 0, isPaid: true),
          ],
        ),
        StudentPortalSummaryState.paid,
      );
    });
  });

  testWidgets(
    'نظرة الطالب: شارة مؤرشف + سطر لا مجموعة نشطة + مفيش مستحق',
    (tester) async {
      tester.view.physicalSize = const Size(375, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_harness());
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      await tester.pump();

      expect(find.text('الطالب ده مش على مجموعة نشطة'), findsOneWidget);
      expect(find.text('مؤرشف'), findsOneWidget);
      expect(find.text('مفيش مستحق'), findsOneWidget);
      expect(find.text('ملغاة'), findsOneWidget);
      expect(find.text('بدون مستحق'), findsOneWidget);
      expect(find.text('خالصة'), findsNothing);
      expect(find.text('مسدد'), findsNothing);
      // الملغاة والصفرية بلا سطر مال.
      expect(find.textContaining('الإجمالي'), findsNothing);

      await expectLater(
        find.byType(PortalModeView),
        matchesGoldenFile('goldens/portal_d143_d144_student_light.png'),
      );
    },
  );
}
