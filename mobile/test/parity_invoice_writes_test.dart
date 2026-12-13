// اختبارات مطابقة كتابات الفواتير مع الويب (2026-12-10): حالات
// ملغاة/زيادة، منطق القائمة، إدخالات الدفع/الخصم، رسالة الإيصال،
// والريبو على FakeSupabaseService (عدم تكرار/عكس بتاريخ الأصلية/
// خصم/إلغاء/إعادة إصدار بعد إلغاء/سجل نشاط).
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/activity/data/activity_writer.dart';
import 'package:mister/features/activity/domain/models/activity.dart';
import 'package:mister/features/finance/data/invoices_repository_impl.dart';
import 'package:mister/features/finance/domain/billing.dart';
import 'package:mister/features/finance/domain/invoice_list_logic.dart';
import 'package:mister/features/finance/domain/models/invoice.dart';
import 'package:mister/features/finance/domain/models/payment.dart';
import 'package:mister/features/finance/domain/pay_state.dart';
import 'package:mister/features/finance/domain/payment_input.dart';
import 'package:mister/features/finance/domain/receipt_message.dart';

import 'data_layer_test.dart' show FakeSupabaseService;

InvoiceListItem item({
  String id = 'inv-1',
  String studentId = 'st-1',
  String name = 'طالب',
  String period = '2026-11-01',
  double total = 500,
  double paid = 0,
  double? balance,
  String status = 'issued',
}) =>
    InvoiceListItem(
      invoiceId: id,
      teacherId: 't-1',
      studentId: studentId,
      groupId: 'g-1',
      periodMonth: period,
      total: total,
      paid: paid,
      balance: balance ?? (total - paid),
      isPaid: (balance ?? (total - paid)) <= 0,
      status: status,
      createdAt: DateTime.utc(2026, 11, 1),
      studentName: name,
      studentCode: 'T-001',
      groupName: 'مجموعة',
    );

class RecordingWriter implements ActivityWriter {
  final List<ActivityEvent> events = [];

  @override
  Future<void> logActivity(String teacherId, ActivityEvent event) async {
    events.add(event);
  }
}

Map<String, dynamic> balanceRow({
  String id = 'inv-1',
  double total = 500,
  double paid = 0,
  String status = 'issued',
}) =>
    {
      'invoice_id': id,
      'teacher_id': 't-1',
      'student_id': 'st-1',
      'group_id': 'g-1',
      'period_month': '2026-11-01',
      'total': total,
      'paid': paid,
      'balance': total - paid,
      'is_paid': total - paid <= 0,
      'status': status,
      'voided_at': null,
      'void_reason': null,
      'created_at': '2026-11-01T00:00:00Z',
    };

void main() {
  group('payStateOf / overpaidOf — مرآة الويب', () {
    test('الملغاة ليست مسددة رغم رصيد صفر', () {
      final voided = item(total: 0, paid: 0, status: 'voided');
      expect(payStateOf(voided), InvoicePayState.voided);
      expect(overpaidOf(voided), 0);
    });

    test('زيادة مدفوعة بالقرش', () {
      final over = item(total: 400, paid: 450.555);
      expect(payStateOf(over), InvoicePayState.paid);
      expect(overpaidOf(over), 50.56);
    });

    test('جزئي ومستحق', () {
      expect(payStateOf(item(paid: 100)), InvoicePayState.partial);
      expect(payStateOf(item()), InvoicePayState.due);
    });
  });

  group('منطق القائمة', () {
    final items = [
      item(id: 'a', name: 'أحمد', period: '2026-12-01'),
      item(id: 'b', name: 'منى', period: '2026-11-01', paid: 500),
      item(
          id: 'c',
          name: 'سارة',
          period: '2026-11-01',
          total: 0,
          status: 'voided',),
      item(id: 'd', name: 'عمر', period: '2026-10-01', paid: 100),
    ];

    test('فلتر الشهر الافتراضي: الجاري إن وُجد وإلا الكل', () {
      final months = invoiceMonthOptions(items);
      expect(months, ['2026-12-01', '2026-11-01', '2026-10-01']);
      expect(resolveInvoiceMonthFilter(null, months, '2026-12-01'),
          '2026-12-01',);
      expect(resolveInvoiceMonthFilter(null, months, '2027-01-01'),
          invoiceMonthAll,);
      expect(resolveInvoiceMonthFilter('2026-11-01', months, '2026-12-01'),
          '2026-11-01',);
    });

    test('فلتر المسددة يستثني الملغاة', () {
      final paid = filterInvoiceList(items,
          month: invoiceMonthAll,
          status: InvoiceStatusFilter.paid,
          query: '',
          periodLabelOf: (p) => p,);
      expect(paid.map((i) => i.invoiceId), ['b']);
      final voided = filterInvoiceList(items,
          month: invoiceMonthAll,
          status: InvoiceStatusFilter.voided,
          query: '',
          periodLabelOf: (p) => p,);
      expect(voided.map((i) => i.invoiceId), ['c']);
    });

    test('بحث بالاسم والشهر', () {
      final byName = filterInvoiceList(items,
          month: invoiceMonthAll,
          status: InvoiceStatusFilter.all,
          query: 'منى',
          periodLabelOf: (p) => p,);
      expect(byName.single.invoiceId, 'b');
      final byMonth = filterInvoiceList(items,
          month: invoiceMonthAll,
          status: InvoiceStatusFilter.all,
          query: '2026-10',
          periodLabelOf: (p) => p,);
      expect(byMonth.single.invoiceId, 'd');
    });

    test('تحديد الكل يضيف القابل للدفع فقط ويحتفظ بالقائم', () {
      final selected = addVisiblePayableToSelection({'x'}, items);
      expect(selected, {'x', 'a', 'd'});
      final totals = selectionTotals(items, selected);
      expect(totals.count, 2);
      expect(totals.total, 900);
    });

    test('تجميع المتأخرات منفصل عن مستحق الشهر الجاري', () {
      final summary = summarizeUnpaidByStudent(items, '2026-12');
      expect(summary.overdue.total, 400);
      expect(summary.overdue.rows.single.name, 'عمر');
      expect(summary.currentDue.total, 500);
    });

    test('دفع جماعي: تخطي صفر وفشل لا يوقف الباقي', () async {
      final summary = await runBulkPayments(
        ['a', 'b', 'c'],
        fetchBalance: (id) async => id == 'a' ? 100 : (id == 'b' ? 0 : 50),
        pay: (id, amount) async {
          if (id == 'c') {
            throw const AppError(
                kind: AppErrorKind.validation, arbKey: 'some_key',);
          }
          return 'R-$id';
        },
        reasonKeyOf: (e) => (e as AppError).arbKey,
      );
      expect(summary.paidCount, 1);
      expect(summary.paidTotal, 100);
      expect(summary.skippedCount, 1);
      expect(summary.failedCount, 1);
      expect(summary.results.last.reason, 'some_key');
    });
  });

  group('إدخالات', () {
    test('خصم الإصدار: أرقام عربية وفراغ وغير رقمي', () {
      expect(parseDiscountInput('').value, 0);
      expect(parseDiscountInput('٥٠').value, 50);
      expect(parseDiscountInput('abc').errorKey, isNotNull);
      expect(discountInputError(-1), isNotNull);
      expect(discountInputError(600, 500), isNotNull);
      expect(discountInputError(500, 500), isNull);
    });

    test('دفعة: مبلغ وتاريخ مستقبلي', () {
      expect(paymentInputError(0, '2026-11-01', '2026-11-28'), isNotNull);
      expect(
          paymentInputError(0.001, '2026-11-01', '2026-11-28'), isNotNull,);
      expect(
          paymentInputError(10, '2026-12-01', '2026-11-28'), isNotNull,);
      expect(paymentInputError(10, '2026-11-28', '2026-11-28'), isNull);
    });

    test('رسالة إيصال ورابط واتساب', () {
      final msg = buildReceiptMessage(
        'أهلاً {guardian} {name} {period} {paid}/{total} متبقي {balance}',
        guardian: 'ولي الأمر',
        name: 'أحمد',
        periodMonth: '2026-11-01',
        paid: 500,
        total: 500,
        balance: 0,
        formatMoney: (v) => '${v.toStringAsFixed(0)} ج',
      );
      expect(msg, 'أهلاً ولي الأمر أحمد 2026-11 500 ج/500 ج متبقي 0 ج');
      final url = receiptWaUrl(
          guardianPhone: '01012345678', phone: null, message: msg,);
      expect(url, startsWith('https://wa.me/201012345678?text='));
      expect(receiptWaUrl(guardianPhone: null, phone: null, message: msg),
          isNull,);
    });
  });

  group('الريبو على FakeSupabaseService', () {
    test('دفعة بمفتاح عدم تكرار: إعادة الإرسال تعيد القائمة', () async {
      final service = FakeSupabaseService();
      service.tables['invoice_balances'] = [balanceRow()];
      service.tables['payments'] = [];
      final writer = RecordingWriter();
      final repo = InvoicesRepositoryImpl(service, activityWriter: writer);
      const input = PaymentInput(
        amount: 200,
        method: PaymentMethod.cash,
        paidOn: '2026-11-10',
        idempotencyKey: 'key-1',
      );
      final first = await repo.createPayment('t-1', 'inv-1', input);
      expect(first.idempotencyKey, 'key-1');
      // الصف القائم بنفس المفتاح يُعاد بلا إدراج ثانٍ (إعادة إرسال).
      service.tables['payments'] = [
        {...first.toJson(), 'created_at': '2026-11-10T00:00:00Z'},
      ];
      final second = await repo.createPayment('t-1', 'inv-1', input);
      expect(second.id, first.id);
      expect(
          service.inserts.where((i) => i.table == 'payments').length, 1,);
      expect(writer.events.single.type, ActivityEventType.paymentCreated);
    });

    test('حارس الدفع الزائد قبل حجز الإيصال', () async {
      final service = FakeSupabaseService();
      service.tables['invoice_balances'] = [balanceRow(paid: 450)];
      final repo = InvoicesRepositoryImpl(service);
      await expectLater(
        repo.createPayment(
          't-1',
          'inv-1',
          const PaymentInput(
              amount: 100, method: PaymentMethod.cash, paidOn: '2026-11-10',),
        ),
        throwsA(isA<AppError>().having((e) => e.arbKey, 'arbKey',
            'invoices_api_error_payment_exceeds_balance',),),
      );
      expect(service.rpcCalls, isEmpty);
    });

    test('العكس بتاريخ الدفعة الأصلية لا اليوم (MR-D18)', () async {
      final service = FakeSupabaseService();
      service.tables['payments'] = [
        {
          'id': 'pay-1',
          'teacher_id': 't-1',
          'invoice_id': 'inv-1',
          'amount': 200,
          'method': 'cash',
          'paid_on': '2026-10-05',
          'receipt_no': '2026-0001',
          'reverses_payment_id': null,
          'idempotency_key': null,
          'voided': false,
          'created_at': '2026-10-05T00:00:00Z',
        },
      ];
      final writer = RecordingWriter();
      final repo = InvoicesRepositoryImpl(service, activityWriter: writer);
      final original = Payment.fromJson(service.tables['payments']!.first);
      final reversal = await repo.voidPayment('t-1', original);
      expect(reversal.paidOn, '2026-10-05');
      expect(reversal.amount, -200);
      final rpc = service.rpcCalls.single;
      expect(rpc.name, 'next_receipt_no');
      expect(rpc.params['p_date'], '2026-10-05');
      expect(writer.events.single.type, ActivityEventType.paymentVoided);
    });

    test('خصم يدوي: حراس المبلغ والسبب والسقف', () async {
      final service = FakeSupabaseService();
      service.tables['invoice_balances'] = [balanceRow()];
      final repo = InvoicesRepositoryImpl(service);
      await expectLater(
        repo.addDiscount('t-1', 'inv-1', amount: 0, reason: 'x'),
        throwsA(isA<AppError>()),
      );
      await expectLater(
        repo.addDiscount('t-1', 'inv-1', amount: 10, reason: '  '),
        throwsA(isA<AppError>()),
      );
      await expectLater(
        repo.addDiscount('t-1', 'inv-1', amount: 600, reason: 'أخوة'),
        throwsA(isA<AppError>().having((e) => e.arbKey, 'arbKey',
            'invoices_api_error_discount_too_large',),),
      );
      await repo.addDiscount('t-1', 'inv-1', amount: 50, reason: 'أخوة');
      final line = service.inserts.single.values;
      expect(line['line_type'], 'discount');
      expect(line['amount'], -50);
      expect(line['reason'], 'أخوة');
    });

    test('إلغاء فاتورة عبر RPC + حدث نشاط', () async {
      final service = FakeSupabaseService();
      final writer = RecordingWriter();
      final repo = InvoicesRepositoryImpl(service, activityWriter: writer);
      await expectLater(
        repo.voidInvoice('t-1', 'inv-1', ' '),
        throwsA(isA<AppError>()),
      );
      await repo.voidInvoice('t-1', 'inv-1', 'أُصدرت بالخطأ');
      expect(service.rpcCalls.single.name, 'void_invoice');
      expect(service.rpcCalls.single.params['p_reason'], 'أُصدرت بالخطأ');
      expect(writer.events.single.type, ActivityEventType.invoiceVoided);
    });

    test('إصدار بخصم عام + ملغاة لا تحجب إعادة الإصدار', () async {
      final service = FakeSupabaseService();
      service.tables['groups'] = [
        {
          'id': 'g-1',
          'teacher_id': 't-1',
          'name': 'مجموعة',
          'billing_type': 'monthly_fixed',
          'price': 500,
          'days': [6],
          'start_time': '16:00:00',
          'duration_minutes': 60,
          'room': null,
          'capacity': null,
          'assistant_name': null,
          'links': <String>[],
          'archived_at': null,
          'created_at': '2026-11-01T00:00:00Z',
          'updated_at': '2026-11-01T00:00:00Z',
        },
      ];
      service.tables['enrollments'] = [
        {
          'teacher_id': 't-1',
          'student_id': 'st-1',
          'group_id': 'g-1',
          'price_override': null,
          'prepaid_sessions': null,
          'students': {'paused': false},
        },
      ];
      service.tables['invoices'] = [
        {
          'teacher_id': 't-1',
          'student_id': 'st-1',
          'group_id': 'g-1',
          'period_month': '2026-11-01',
          'status': 'voided',
        },
      ];
      final writer = RecordingWriter();
      final repo = InvoicesRepositoryImpl(service, activityWriter: writer);
      final result = await repo.generateMonth('t-1', '2026-11-01',
          discount: 50, discountNote: 'أخوة',);
      expect(result.created, 1);
      expect(result.skipped, 0);
      expect(result.total, 1);
      final lines =
          service.inserts.where((i) => i.table == 'invoice_lines').toList();
      expect(lines.length, 2);
      final discountLine =
          lines.singleWhere((l) => l.values['line_type'] == 'discount');
      expect(discountLine.values['amount'], -50);
      expect(discountLine.values['reason'], 'أخوة');
      expect(writer.events, isNotEmpty);
    });

    test('خصم يتجاوز أساس فاتورة يرفض الإصدار كله قبل الكتابة', () async {
      final service = FakeSupabaseService();
      service.tables['groups'] = [
        {
          'id': 'g-1',
          'teacher_id': 't-1',
          'name': 'مجموعة',
          'billing_type': 'monthly_fixed',
          'price': 100,
          'days': [6],
          'start_time': '16:00:00',
          'duration_minutes': 60,
          'room': null,
          'capacity': null,
          'assistant_name': null,
          'links': <String>[],
          'archived_at': null,
          'created_at': '2026-11-01T00:00:00Z',
          'updated_at': '2026-11-01T00:00:00Z',
        },
      ];
      service.tables['enrollments'] = [
        {
          'teacher_id': 't-1',
          'student_id': 'st-1',
          'group_id': 'g-1',
          'price_override': null,
          'prepaid_sessions': null,
          'students': {'paused': false},
        },
      ];
      service.tables['invoices'] = [];
      final repo = InvoicesRepositoryImpl(service);
      await expectLater(
        repo.generateMonth('t-1', '2026-11-01', discount: 150),
        throwsA(isA<AppError>()),
      );
      expect(service.inserts.where((i) => i.table == 'invoices'), isEmpty);
    });
  });
}
