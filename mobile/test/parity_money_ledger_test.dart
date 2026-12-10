// اختبارات دفتر السنتر والخزنة (مطابقة 2026-12-10): إصلاح عمود
// remaining، dedupe المتكررة، مبيعات/موردون/مستحقات/تقرير موحّد،
// سجل إغلاقات وتدقيق رباعي — على FakeSupabaseService.
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/finance/data/fake_money_repository.dart';
import 'package:mister/features/finance/data/money_repository_impl.dart';
import 'package:mister/features/finance/domain/ledger_calc.dart';
import 'package:mister/features/finance/domain/models/money.dart';

import 'data_layer_test.dart' show FakeSupabaseService;

Map<String, dynamic> _closingRow(
  String date, {
  double expectedCash = 400,
  double countedCash = 400,
}) =>
    {
      'id': 'c-$date',
      'teacher_id': 't1',
      'closing_date': date,
      'expected_cash': expectedCash,
      'expected_electronic': 300,
      'expenses_total': 50,
      'counted_cash': countedCash,
      'counted_electronic': 300,
      'note': null,
      'closed_by': 't1',
      'created_at': '${date}T20:00:00Z',
      'updated_at': '${date}T20:00:00Z',
    };

void main() {
  group('ledgerCalc — مرآة ledgerCalc.ts', () {
    test('balanceOf: الحالات الأربع والتقريب', () {
      expect(balanceOf(1000, 1000).status, BalanceStatus.paid);
      expect(balanceOf(1000, 400).remaining, 600);
      expect(balanceOf(1000, 400).status, BalanceStatus.partial);
      expect(balanceOf(1000, 0).status, BalanceStatus.unpaid);
      expect(balanceOf(1000, 1100).status, BalanceStatus.overpaid);
      expect(balanceOf(0.1 + 0.2, 0).total, 0.3);
    });

    test('linesError/salePaymentError كما الويب (MR-D88)', () {
      expect(linesError(const []), 'empty');
      expect(
        linesError(const [
          LedgerLine(description: ' ', quantity: 1, unitPrice: 10),
        ]),
        'description',
      );
      expect(
        linesError(const [
          LedgerLine(description: 'كتاب', quantity: 0, unitPrice: 10),
        ]),
        'quantity',
      );
      expect(
        linesError(const [
          LedgerLine(description: 'كتاب', quantity: 1, unitPrice: 0),
        ]),
        'priceRequired',
      );
      expect(salePaymentError(250, 251), 'exceeds');
      expect(salePaymentError(250, -1), 'negative');
      expect(salePaymentError(250, 250), isNull);
    });

    test('أعمار المستحقات وفروق الإغلاق', () {
      final aging = summarizePayables(
        [
          (purchaseDate: '2026-11-20', remaining: 600),
          (purchaseDate: '2026-09-01', remaining: 100),
          (purchaseDate: '2026-11-01', remaining: 0),
        ],
        '2026-11-28',
      );
      expect(aging[AgingBucket.d0_30], 600);
      expect(aging[AgingBucket.d61_90], 100);
      expect(diffState(0), DiffState.match);
      expect(diffState(0.004), DiffState.match);
      expect(diffState(5), DiffState.surplus);
      expect(diffState(-5), DiffState.shortage);
    });
  });

  group('MoneyRepository — الدفتر', () {
    test('purchases: الباقي من remaining لا balance', () async {
      final service = FakeSupabaseService();
      service.tables['purchases'] = [
        {
          'id': 'p1',
          'teacher_id': 't1',
          'supplier_id': 's1',
          'purchase_date': '2026-11-20',
          'note': null,
          'created_at': '2026-11-20T10:00:00Z',
          'updated_at': '2026-11-20T10:00:00Z',
          'suppliers': {'name': 'مورّد'},
        },
      ];
      service.tables['purchase_balances'] = [
        {
          'purchase_id': 'p1',
          'teacher_id': 't1',
          'supplier_id': 's1',
          'purchase_date': '2026-11-20',
          'total': 1000,
          'paid': 400,
          'remaining': 600,
        },
      ];
      final items = await MoneyRepositoryImpl(service).purchases('t1');
      expect(items.single.remaining, 600);
      expect(items.single.supplierName, 'مورّد');
    });

    test('applyRecurring: قالب ثانٍ بنفس الفئة يُطبَّق (فئة+مبلغ+ملحوظة)',
        () async {
      final service = FakeSupabaseService();
      service.tables['recurring_expenses'] = [
        {
          'id': 'r1',
          'teacher_id': 't1',
          'category': 'supplies',
          'amount': 100,
          'note': 'أدوات',
          'created_at': '2026-10-01T00:00:00Z',
          'updated_at': '2026-10-01T00:00:00Z',
        },
        {
          'id': 'r2',
          'teacher_id': 't1',
          'category': 'supplies',
          'amount': 200,
          'note': 'ملازم',
          'created_at': '2026-10-01T00:00:00Z',
          'updated_at': '2026-10-01T00:00:00Z',
        },
      ];
      service.tables['expenses'] = [
        {
          'id': 'e1',
          'teacher_id': 't1',
          'expense_date': '2026-11-01',
          'category': 'supplies',
          'amount': 100,
          'note': 'أدوات',
          'created_at': '2026-11-01T00:00:00Z',
        },
      ];
      final result =
          await MoneyRepositoryImpl(service).applyRecurring('t1', '2026-11-01');
      expect(result.created, 1);
      expect(result.skipped, 1);
    });

    test('sales/payables/finance: أعمدة الـviews وترتيبها', () async {
      final service = FakeSupabaseService();
      service.tables['sales'] = [
        {
          'id': 'sale1',
          'teacher_id': 't1',
          'student_id': null,
          'buyer_name': 'مشتري',
          'sale_date': '2026-11-25',
          'amount_paid': 100,
          'note': null,
          'created_at': '2026-11-25T10:00:00Z',
          'updated_at': '2026-11-25T10:00:00Z',
          'students': null,
        },
      ];
      service.tables['sale_balances'] = [
        {
          'sale_id': 'sale1',
          'teacher_id': 't1',
          'student_id': null,
          'sale_date': '2026-11-25',
          'total': 250,
          'paid': 100,
          'remaining': 150,
        },
      ];
      service.tables['supplier_payables'] = [
        {
          'teacher_id': 't1',
          'supplier_id': 's1',
          'purchases_count': 2,
          'total': 1000,
          'paid': 400,
          'remaining': 600,
        },
      ];
      service.tables['monthly_centre_finance'] = [
        {
          'teacher_id': 't1',
          'month': '2026-11-01',
          'tuition_collected': 5000,
          'sales_total': 250,
          'sales_collected': 100,
          'purchases_total': 1000,
          'purchases_paid': 400,
          'expenses': 150,
          'net_cash': 4550,
        },
      ];
      final repo = MoneyRepositoryImpl(service);
      expect((await repo.sales('t1')).single.remaining, 150);
      expect((await repo.supplierPayables('t1')).single.remaining, 600);
      expect((await repo.monthlyCentreFinance('t1')).single.netCash, 4550);
    });

    test('createSale: RPC create_sale بمعاملات الويب', () async {
      final service = FakeSupabaseService();
      await MoneyRepositoryImpl(service).createSale(
        't1',
        const SaleInput(
          buyerName: 'مشتري',
          saleDate: '2026-11-25',
          amountPaid: 100,
          lines: [
            LedgerLine(description: ' كتاب ', quantity: 1, unitPrice: 250),
          ],
        ),
      );
      final call = service.rpcCalls.single;
      expect(call.name, 'create_sale');
      expect(call.params['p_amount_paid'], 100);
      final lines = call.params['p_lines'] as List<Map<String, dynamic>>;
      expect(lines.single['description'], 'كتاب');
    });

    test('closings: الأحدث أولًا بحد؛ dailyAudit: النقاط الأربع', () async {
      final service = FakeSupabaseService();
      service.tables['daily_closings'] = [
        _closingRow('2026-11-26', countedCash: 350),
        _closingRow('2026-11-27'),
      ];
      service.tables['payment_proofs'] = [
        {'id': 'pr1', 'teacher_id': 't1', 'status': 'pending'},
        {'id': 'pr2', 'teacher_id': 't1', 'status': 'approved'},
      ];
      service.tables['push_delivery_log'] = [
        {
          'id': 'n1',
          'teacher_id': 't1',
          'status': 'failed',
          'created_at': '2026-11-27T10:00:00Z',
        },
        {
          'id': 'n2',
          'teacher_id': 't1',
          'status': 'failed',
          'created_at': '2020-01-01T10:00:00Z',
        },
      ];
      final repo = MoneyRepositoryImpl(service);
      final closings = await repo.closings('t1');
      expect(closings.map((c) => c.closingDate), ['2026-11-27', '2026-11-26']);
      final audit = await repo.dailyAudit('t1', '2026-11-27');
      expect(audit.closingExists, isTrue);
      expect(audit.cashboxDiffers, isFalse);
      expect(audit.pendingProofs, 1);
      expect(audit.failedNotifications, 1);
      expect(
        audit.issues,
        [DailyAuditIssue.pendingProofs, DailyAuditIssue.failedNotifications],
      );
      final open = await repo.dailyAudit('t1', '2026-11-28');
      expect(open.issues.first, DailyAuditIssue.dayOpen);
    });

    test('saveClosing: معدود سالب خطأ مترجم لا خام', () async {
      final repo = MoneyRepositoryImpl(FakeSupabaseService());
      expect(
        () => repo.saveClosing(
          't1',
          const DailyClosingInput(
            closingDate: '2026-11-28',
            countedCash: -1,
            countedElectronic: 0,
          ),
        ),
        throwsA(isA<AppError>().having(
          (e) => e.arbKey,
          'arbKey',
          'money_counted_cash_negative_error',
        ),),
      );
    });
  });

  test('Fake: تدقيق وإغلاقات ومستحقات ببذور متسقة', () async {
    final fake = FakeMoneyRepository();
    expect((await fake.closings('t-1')).length, 2);
    final audit = await fake.dailyAudit('t-1', '2026-11-28');
    expect(audit.issues.first, DailyAuditIssue.dayOpen);
    expect((await fake.supplierPayables('t-1')).single.remaining, 600);
    expect((await fake.purchases('t-1')).single.remaining, 600);
  });
}
