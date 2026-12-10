// اختبارات مطابقة شاشات المال الأربع مع الويب: حسابات نقية +
// تنفيذ الريبو (أعمدة/ترتيب/ازدواج/تدقيق) + ودجت الشاشات عند
// 375px (بوابة مالك، تبويبات، أوراق إدخال، حالات فراغ).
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
import 'package:mister/features/finance/data/fake_money_repository.dart';
import 'package:mister/features/finance/data/money_repository_impl.dart';
import 'package:mister/features/finance/domain/models/money.dart';
import 'package:mister/features/finance/domain/money_calc.dart';
import 'package:mister/features/finance/ui/money_day_view.dart';
import 'package:mister/features/finance/ui/money_index_view.dart';
import 'package:mister/features/finance/ui/money_ledger_view.dart';
import 'package:mister/features/finance/ui/money_month_view.dart';
import 'package:mister/features/students/data/fake_students_repository.dart';
import 'package:mister/l10n/app_localizations.dart';

import 'assistant_test_fakes.dart';
import 'data_layer_test.dart' show FakeSupabaseService;

final _pinnedNow = DateTime(2026, 11, 28, 18, 30);

class _EmptyMoneyRepository extends FakeMoneyRepository {
  @override
  Future<List<MonthlyProfit>> monthlyProfit(String teacherId) async => const [];
  @override
  Future<double> centerSharePercent(String teacherId) async => 0;
  @override
  Future<List<Expense>> monthExpenses(
    String teacherId,
    String monthStart,
  ) async =>
      const [];
  @override
  Future<List<RecurringExpense>> recurring(String teacherId) async => const [];
  @override
  Future<List<PurchaseListItem>> purchases(String teacherId) async => const [];
  @override
  Future<List<SaleListItem>> sales(String teacherId) async => const [];
  @override
  Future<List<Supplier>> suppliers(String teacherId) async => const [];
  @override
  Future<List<SupplierPayable>> supplierPayables(String teacherId) async =>
      const [];
  @override
  Future<List<MonthlyCentreFinance>> monthlyCentreFinance(
    String teacherId,
  ) async =>
      const [];
}

Widget _harness(
  Widget child, {
  bool owner = true,
  FakeMoneyRepository? moneyRepository,
}) {
  return ProviderScope(
    overrides: [
      currentTeacherIdProvider
          .overrideWith((ref) async => FakeDatabase.teacherId),
      teacherRepositoryProvider.overrideWithValue(FakeTeacherRepository()),
      authGatewayProvider.overrideWithValue(
        FakeAuthGateway(currentUserId: owner ? 'owner-uid' : 'assistant-uid'),
      ),
      moneyRepositoryProvider
          .overrideWithValue(moneyRepository ?? FakeMoneyRepository()),
      studentsRepositoryProvider.overrideWithValue(FakeStudentsRepository()),
      nowProvider.overrideWithValue(() => _pinnedNow),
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
      home: child,
    ),
  );
}

Future<void> _pumpScreen(
  WidgetTester tester,
  Widget screen, {
  double height = 5000,
}) async {
  tester.view.physicalSize = Size(375, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_harness(screen));
  await tester.pump(const Duration(milliseconds: 900));
  await tester.pump();
}

void main() {
  setUpAll(() {
    FakeDatabase.nowFn = () => _pinnedNow;
  });

  group('حسابات المال النقية', () {
    test('summaryOf/lastSixMonths: غياب الصف أصفار وستة شهور مرتبة', () {
      const rows = [
        MonthlyProfit(
          teacherId: 't1',
          month: '2026-11-01',
          collected: 5000,
          expenses: 2150,
          centerShareAmount: 500,
          netProfit: 2350,
        ),
      ];
      expect(summaryOf(rows, '2026-10-01').collected, 0);
      final six = lastSixMonths(rows, '2026-11-01');
      expect(six.map((r) => r.month), [
        '2026-06-01',
        '2026-07-01',
        '2026-08-01',
        '2026-09-01',
        '2026-10-01',
        '2026-11-01',
      ]);
      expect(six.last.netProfit, 2350);
    });

    test('amountError: أرقام عربية ورفض صارم وسقف وallowZero', () {
      expect(amountError('١٢٣.٥'), isNull);
      expect(amountError('12ab'), AmountErrorKind.invalid);
      expect(amountError(''), AmountErrorKind.required);
      expect(amountError('0'), AmountErrorKind.notPositive);
      expect(amountError('0', allowZero: true), isNull);
      expect(amountError('-1', allowZero: true), AmountErrorKind.negative);
      expect(amountError('10000000000'), AmountErrorKind.tooLarge);
      expect(parseAmount(' ١٢ '), 12);
    });

    test('diffState/balanceOf/linesError/salePaymentError', () {
      expect(diffState(0.004), DiffState.match);
      expect(diffState(1), DiffState.surplus);
      expect(diffState(-1), DiffState.shortage);
      expect(balanceOf(100, 100).status, BalanceStatus.paid);
      expect(balanceOf(100, 40).status, BalanceStatus.partial);
      expect(balanceOf(100, 0).status, BalanceStatus.unpaid);
      expect(balanceOf(100, 120).status, BalanceStatus.overpaid);
      expect(
        linesError(const [
          LedgerLine(description: 'كتاب', quantity: 1, unitPrice: 0),
        ]),
        LinesErrorKind.priceRequired,
      );
      expect(salePaymentError(100, 101), SalePaymentErrorKind.exceeds);
      expect(salePaymentError(100, -1), SalePaymentErrorKind.negative);
    });

    test('aging/audit: فئات العمر وقضايا التدقيق بترتيب ثابت', () {
      final aging = summarizePayables(
        [
          (purchaseDate: '2026-11-20', remaining: 100),
          (purchaseDate: '2026-10-01', remaining: 200),
          (purchaseDate: '2026-01-01', remaining: 300),
          (purchaseDate: '2026-11-01', remaining: 0),
        ],
        '2026-11-28',
      );
      expect(aging[AgingBucket.d0_30], 100);
      expect(aging[AgingBucket.d31_60], 200);
      expect(aging[AgingBucket.over90], 300);
      expect(
        summarizeDailyAudit(
          const DailyAuditData(
            date: '2026-11-28',
            closingExists: false,
            cashboxDiffers: true,
            pendingProofs: 2,
            failedNotifications: 1,
          ),
        ),
        [
          DailyAuditIssue.dayOpen,
          DailyAuditIssue.pendingProofs,
          DailyAuditIssue.failedNotifications,
        ],
      );
    });
  });

  group('MoneyRepositoryImpl — مطابقة الويب', () {
    test('monthExpenses: نطاق الشهر وترتيب التاريخ/الإنشاء تنازليًا', () async {
      final service = FakeSupabaseService();
      Map<String, dynamic> row(String id, String date, String created) => {
            'id': id,
            'teacher_id': 't1',
            'expense_date': date,
            'category': 'أدوات',
            'amount': 10,
            'note': null,
            'created_at': created,
          };
      service.tables['expenses'] = [
        row('old', '2026-10-31', '2026-10-31T00:00:00Z'),
        row('a', '2026-11-03', '2026-11-03T01:00:00Z'),
        row('b', '2026-11-03', '2026-11-03T02:00:00Z'),
        row('c', '2026-11-01', '2026-11-01T00:00:00Z'),
      ];
      final repo = MoneyRepositoryImpl(service);
      final items = await repo.monthExpenses('t1', '2026-11-01');
      expect(items.map((e) => e.id), ['b', 'a', 'c']);
    });

    test('applyRecurring: الازدواج بالفئة والمبلغ والملحوظة معًا', () async {
      final service = FakeSupabaseService();
      service.tables['recurring_expenses'] = [
        {
          'id': 'r1',
          'teacher_id': 't1',
          'category': 'إيجار قاعات',
          'amount': 2000,
          'note': 'إيجار القاعة الشهري',
          'created_at': '2026-10-01T00:00:00Z',
          'updated_at': '2026-10-01T00:00:00Z',
        },
        {
          'id': 'r2',
          'teacher_id': 't1',
          'category': 'إيجار قاعات',
          'amount': 2000,
          'note': 'قاعة ثانية',
          'created_at': '2026-10-02T00:00:00Z',
          'updated_at': '2026-10-02T00:00:00Z',
        },
      ];
      service.tables['expenses'] = [
        {
          'id': 'e1',
          'teacher_id': 't1',
          'expense_date': '2026-11-01',
          'category': 'إيجار قاعات',
          'amount': 2000,
          'note': 'إيجار القاعة الشهري',
          'created_at': '2026-11-01T00:00:00Z',
        },
      ];
      final repo = MoneyRepositoryImpl(service);
      final result = await repo.applyRecurring('t1', '2026-11-01');
      expect(result.created, 1);
      expect(result.skipped, 1);
      expect(result.total, 2);
      expect(service.inserts.single.table, 'expenses');
      expect(service.inserts.single.values['note'], 'قاعة ثانية');
    });

    test('purchases: عمود remaining من view الأرصدة', () async {
      final service = FakeSupabaseService();
      service.tables['purchases'] = [
        {
          'id': 'p1',
          'teacher_id': 't1',
          'supplier_id': 's1',
          'purchase_date': '2026-11-10',
          'note': null,
          'created_at': '2026-11-10T00:00:00Z',
          'updated_at': '2026-11-10T00:00:00Z',
          'suppliers': {'name': 'مطبعة النور'},
        },
      ];
      service.tables['purchase_balances'] = [
        {
          'purchase_id': 'p1',
          'teacher_id': 't1',
          'supplier_id': 's1',
          'purchase_date': '2026-11-10',
          'total': 1000,
          'paid': 400,
          'remaining': 600,
        },
      ];
      final items = await MoneyRepositoryImpl(service).purchases('t1');
      expect(items.single.supplierName, 'مطبعة النور');
      expect(items.single.remaining, 600);
    });

    test('closings/dailyAudit: ترتيب السجل وعدّ التدقيق', () async {
      final service = FakeSupabaseService();
      Map<String, dynamic> closing(String date, double counted) => {
            'id': 'c-$date',
            'teacher_id': 't1',
            'closing_date': date,
            'expected_cash': 200,
            'expected_electronic': 300,
            'expenses_total': 0,
            'counted_cash': counted,
            'counted_electronic': 300,
            'note': null,
            'closed_by': 't1',
            'created_at': '${date}T21:00:00Z',
            'updated_at': '${date}T21:00:00Z',
          };
      service.tables['daily_closings'] = [
        closing('2026-11-27', 200),
        closing('2026-11-28', 190),
      ];
      service.tables['payment_proofs'] = [
        {'teacher_id': 't1', 'status': 'pending'},
        {'teacher_id': 't1', 'status': 'approved'},
      ];
      service.tables['push_delivery_log'] = [
        {
          'id': 'n1',
          'teacher_id': 't1',
          'status': 'failed',
          'created_at': DateTime(2026, 11, 28, 10).toIso8601String(),
        },
        {
          'id': 'n2',
          'teacher_id': 't1',
          'status': 'failed',
          'created_at': DateTime(2026, 11, 27, 10).toIso8601String(),
        },
      ];
      final repo = MoneyRepositoryImpl(service);
      expect(
        (await repo.closings('t1')).map((c) => c.closingDate),
        ['2026-11-28', '2026-11-27'],
      );
      final audit = await repo.dailyAudit('t1', '2026-11-28');
      expect(audit.closingExists, isTrue);
      expect(audit.cashboxDiffers, isTrue);
      expect(audit.pendingProofs, 1);
      expect(audit.failedNotifications, 1);
    });

    test('createSale/deleteSupplier: باراميترات RPC ورسالة FK', () async {
      final service = FakeSupabaseService();
      final repo = MoneyRepositoryImpl(service);
      await repo.createSale(
        't1',
        const SaleInput(
          buyerName: 'مشتري',
          saleDate: '2026-11-28',
          amountPaid: 50,
          lines: [
            LedgerLine(description: ' كتاب ', quantity: 2, unitPrice: 100),
          ],
        ),
      );
      expect(service.rpcCalls.single.name, 'create_sale');
      expect(service.rpcCalls.single.params['p_buyer_name'], 'مشتري');
      expect(
        (service.rpcCalls.single.params['p_lines'] as List).single,
        {'description': 'كتاب', 'quantity': 2.0, 'unit_price': 100.0},
      );
      service.errorToThrow = AppError.fromPostgresCode('23503');
      expect(
        () => repo.deleteSupplier('s1'),
        throwsA(
          isA<AppError>().having(
            (e) => e.arbKey,
            'arbKey',
            'money_ledger_supplier_delete_error',
          ),
        ),
      );
    });
  });

  group('شاشات المال عند 375px', () {
    testWidgets('الفهرس: مجموعات وصفوف تنقّل للمالك', (tester) async {
      await _pumpScreen(tester, const MoneyIndexView());
      expect(find.text('الأرباح والمصروفات الشهرية'), findsOneWidget);
      expect(find.text('نوفمبر 2026'), findsOneWidget);
      expect(find.text('الإغلاق اليومي وتدقيق اليوم'), findsOneWidget);
      expect(find.text('دفتر السنتر'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('الفهرس: المساعد يرى القفل فقط بلا صفوف', (tester) async {
      tester.view.physicalSize = const Size(375, 5000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_harness(const MoneyIndexView(), owner: false));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('المصروفات والأرباح للمالك فقط'), findsOneWidget);
      expect(find.text('دفتر السنتر'), findsNothing);
    });

    testWidgets('الشهر: مؤشرات ونسبة سنتر ثم تبويب المصروفات والقوالب',
        (tester) async {
      await _pumpScreen(tester, const MoneyMonthView());
      expect(find.text('محصّل الشهر'), findsOneWidget);
      expect(find.text('5,000 ج'), findsWidgets);
      expect(find.text('نسبة السنتر 10%'), findsOneWidget);
      expect(find.text('آخر 6 شهور'), findsOneWidget);
      await tester.tap(find.text('المصروفات').first);
      await tester.pump();
      expect(find.text('تسجيل مصروف'), findsOneWidget);
      expect(find.text('إضافة الثوابت (1)'), findsOneWidget);
      expect(find.text('أقلام وسبورات'), findsOneWidget);
      await tester.ensureVisible(find.text('المصروفات الشهرية الثابتة'));
      await tester.pump();
      expect(find.text('شهرياً · إيجار القاعة الشهري'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('الشهر: ورقة مصروف ترفض الصفر ثم تحفظ الصحيح', (tester) async {
      await _pumpScreen(tester, const MoneyMonthView(), height: 812);
      await tester.tap(find.text('المصروفات').first);
      await tester.pump();
      await tester.tap(find.text('تسجيل مصروف'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 1200));
      await tester.pump();
      final amountField = find.byType(TextField).first;
      await tester.enterText(amountField, '0');
      await tester.scrollUntilVisible(
        find.text('تسجيل المصروف').last,
        300,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pump();
      await tester.tap(find.text('تسجيل المصروف').last);
      await tester.pump();
      expect(find.text('المبلغ لازم يكون أكبر من صفر'), findsOneWidget);
      await tester.enterText(amountField, '75');
      await tester.scrollUntilVisible(
        find.text('تسجيل المصروف').last,
        300,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pump();
      await tester.tap(find.text('تسجيل المصروف').last);
      await tester.pump(const Duration(milliseconds: 900));
      await tester.pump();
      expect(find.text('اتسجل المصروف'), findsOneWidget);
      expect(find.text('75 ج'), findsWidgets);
    });

    testWidgets('الشهر فارغ: حالة مصممة للمصروفات والقوالب', (tester) async {
      tester.view.physicalSize = const Size(375, 5000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _harness(
          const MoneyMonthView(),
          moneyRepository: _EmptyMoneyRepository(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));
      await tester.tap(find.text('المصروفات').first);
      await tester.pump();
      expect(find.text('مفيش مصروفات في الشهر ده'), findsOneWidget);
      await tester.ensureVisible(find.text('مفيش مصروفات ثابتة متسجلة'));
      await tester.pump();
      expect(find.text('مفيش مصروفات ثابتة متسجلة'), findsOneWidget);
    });

    testWidgets('اليوم: تدقيق وخزنة وإغلاق بورقة تحقق', (tester) async {
      await _pumpScreen(tester, const MoneyDayView(), height: 812);
      expect(find.text('تدقيق اليوم'), findsWidgets);
      expect(find.text('الإغلاق اليومي للخزنة'), findsOneWidget);
      expect(find.text('متوقع نقدي'), findsOneWidget);
      await tester.tap(find.text('دقّق اليوم'));
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.textContaining('اليوم لسه مفتوح'), findsOneWidget);
      await tester.ensureVisible(find.text('إغلاق اليوم'));
      await tester.pump();
      await tester.tap(find.text('إغلاق اليوم'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 1200));
      await tester.pump();
      expect(find.text('الفرق بعد إدخال المعدود'), findsWidgets);
      await tester.enterText(find.byType(TextField).first, '200');
      await tester.pump();
      await tester.scrollUntilVisible(
        find.text('حفظ الإغلاق'),
        300,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pump();
      await tester.tap(find.text('حفظ الإغلاق'));
      await tester.pump(const Duration(milliseconds: 1000));
      await tester.pump();
      expect(find.text('اتحفظ إغلاق اليوم'), findsOneWidget);
      expect(find.text('اليوم متسجل إغلاقه'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('الدفتر: ملخص ومشتريات قابلة للتوسيع ومبيعات وموردون',
        (tester) async {
      await _pumpScreen(tester, const MoneyLedgerView());
      expect(find.text('ملخص نوفمبر 2026 الموحّد'), findsOneWidget);
      expect(find.text('إجمالي مستحقات الموردين'), findsOneWidget);
      expect(find.text('مطبعة النور'), findsOneWidget);
      expect(find.text('جزئية'), findsOneWidget);
      await tester.tap(find.text('مطبعة النور'));
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.textContaining('ملزمة فيزياء'), findsOneWidget);
      expect(find.text('سجل الدفعات'), findsOneWidget);
      expect(find.text('تسجيل دفعة'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('المبيعات'), -300);
      await tester.tap(find.text('المبيعات'));
      await tester.pump();
      expect(find.text('مشتري تجريبي'), findsOneWidget);
      await tester.tap(find.text('الموردون'));
      await tester.pump();
      expect(find.text('مطبعة النور'), findsOneWidget);
      expect(find.text('01012345678'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('الدفتر فارغ: حالات مصممة لكل تبويب', (tester) async {
      tester.view.physicalSize = const Size(375, 5000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _harness(
          const MoneyLedgerView(),
          moneyRepository: _EmptyMoneyRepository(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.text('مفيش مشتريات مسجلة'), findsOneWidget);
      await tester.tap(find.text('المبيعات'));
      await tester.pump();
      expect(find.text('مفيش مبيعات مسجلة'), findsOneWidget);
      await tester.tap(find.text('الموردون'));
      await tester.pump();
      expect(find.text('مفيش موردين مسجلين'), findsOneWidget);
    });
  });
}
