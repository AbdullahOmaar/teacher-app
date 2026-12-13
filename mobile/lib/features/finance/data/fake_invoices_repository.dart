// تنفيذ وهمي لـ InvoicesRepository — لوضع تطوير الواجهة
// (USE_FAKE_DATA) فقط. بيانات عيّنة ثابتة بلا شبكة.
import 'package:mister/features/finance/data/invoices_repository.dart';
import 'package:mister/features/finance/domain/models/invoice.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/finance/domain/models/payment.dart';
import 'package:mister/features/finance/domain/payment_input.dart';

class FakeInvoicesRepository implements InvoicesRepository {
  FakeInvoicesRepository() {
    _items = [
      InvoiceListItem(
        invoiceId: 'inv-fake-1',
        teacherId: 't-1',
        studentId: 'st-1',
        groupId: 'g-1',
        periodMonth: '2026-11-01',
        total: 500,
        paid: 200,
        balance: 300,
        isPaid: false,
        createdAt: DateTime.utc(2026, 11, 1),
        studentName: 'طالب تجريبي',
        studentCode: 'T-001',
        groupName: 'مجموعة تجريبية',
      ),
      InvoiceListItem(
        invoiceId: 'inv-fake-2',
        teacherId: 't-1',
        studentId: 'st-2',
        groupId: 'g-1',
        periodMonth: '2026-11-01',
        total: 500,
        paid: 500,
        balance: 0,
        isPaid: true,
        createdAt: DateTime.utc(2026, 11, 1),
        studentName: 'طالبة تجريبية',
        studentCode: 'T-002',
        groupName: 'مجموعة تجريبية',
      ),
      InvoiceListItem(
        invoiceId: 'inv-fake-3',
        teacherId: 't-1',
        studentId: 'st-3',
        groupId: 'g-1',
        periodMonth: '2026-11-01',
        total: 0,
        paid: 0,
        balance: 0,
        isPaid: true,
        status: 'voided',
        voidReason: 'أُصدرت بالخطأ',
        createdAt: DateTime.utc(2026, 11, 1),
        studentName: 'طالب ملغاة فاتورته',
        studentCode: 'T-003',
        groupName: 'مجموعة تجريبية',
      ),
      InvoiceListItem(
        invoiceId: 'inv-fake-4',
        teacherId: 't-1',
        studentId: 'st-4',
        groupId: 'g-1',
        periodMonth: '2026-10-01',
        total: 400,
        paid: 450,
        balance: -50,
        isPaid: true,
        createdAt: DateTime.utc(2026, 10, 1),
        studentName: 'طالب دفع زيادة',
        studentCode: 'T-004',
        groupName: 'مجموعة تجريبية',
      ),
    ];
    _payments = [
      Payment(
        id: 'pay-fake-1',
        teacherId: 't-1',
        invoiceId: 'inv-fake-1',
        amount: 200,
        method: PaymentMethod.cash,
        paidOn: '2026-11-05',
        receiptNo: '2026-0001',
        voided: false,
        createdAt: DateTime.utc(2026, 11, 5),
      ),
    ];
  }

  late List<InvoiceListItem> _items;
  late final List<Payment> _payments;

  Future<void> _delay() =>
      Future<void>.delayed(const Duration(milliseconds: 250));

  @override
  Future<List<InvoiceListItem>> list(String teacherId) async {
    await _delay();
    return List.of(_items);
  }

  @override
  Future<InvoiceBalance?> get(String teacherId, String invoiceId) async {
    await _delay();
    for (final item in _items) {
      if (item.invoiceId == invoiceId) return item;
    }
    return null;
  }

  @override
  Future<List<InvoiceListItem>> listForStudent(
      String teacherId, String studentId,) async {
    await _delay();
    return _items.where((i) => i.studentId == studentId).toList();
  }

  @override
  Future<List<InvoiceLine>> lines(String teacherId, String invoiceId) async {
    await _delay();
    final item = _items.where((i) => i.invoiceId == invoiceId).firstOrNull;
    if (item == null) return const [];
    return [
      InvoiceLine(
        id: 'line-fake-1',
        teacherId: teacherId,
        invoiceId: invoiceId,
        lineType: 'base',
        description: 'اشتراك 2026-11',
        amount: item.total,
        createdAt: DateTime.utc(2026, 11, 1),
      ),
    ];
  }

  @override
  Future<List<Payment>> payments(String teacherId, String invoiceId) async {
    await _delay();
    return _payments.where((p) => p.invoiceId == invoiceId).toList();
  }

  @override
  Future<List<Payment>> paymentsForStudent(
      String teacherId, String studentId,) async {
    await _delay();
    final ids = _items
        .where((i) => i.studentId == studentId)
        .map((i) => i.invoiceId)
        .toSet();
    return _payments.where((p) => ids.contains(p.invoiceId)).toList();
  }

  @override
  Future<({int created, int skipped, int total})> generateMonth(
      String teacherId, String periodMonth,
      {String? studentId, double discount = 0, String? discountNote,}) async {
    await _delay();
    if (discount < 0) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'invoices_api_error_discount_negative',
      );
    }
    return (created: 0, skipped: _items.length, total: _items.length);
  }

  @override
  Future<Payment> createPayment(
      String teacherId, String invoiceId, PaymentInput input,) async {
    await _delay();
    if (input.idempotencyKey != null) {
      for (final p in _payments) {
        if (p.idempotencyKey == input.idempotencyKey && !p.voided) return p;
      }
    }
    final now = DateTime.now();
    final today =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final inputError = paymentInputError(input.amount, input.paidOn, today);
    if (inputError != null) {
      throw AppError(kind: AppErrorKind.validation, arbKey: inputError);
    }
    final payment = Payment(
      id: 'pay-fake-${DateTime.now().microsecondsSinceEpoch}',
      teacherId: teacherId,
      invoiceId: invoiceId,
      amount: input.amount,
      method: input.method,
      paidOn: input.paidOn,
      receiptNo: '2026-0002',
      idempotencyKey: input.idempotencyKey,
      voided: false,
      createdAt: DateTime.now(),
    );
    _payments.add(payment);
    return payment;
  }

  @override
  Future<Payment> voidPayment(String teacherId, Payment payment) async {
    await _delay();
    final reversal = Payment(
      id: 'pay-fake-void-${DateTime.now().microsecondsSinceEpoch}',
      teacherId: teacherId,
      invoiceId: payment.invoiceId,
      amount: -payment.amount,
      method: payment.method,
      paidOn: payment.paidOn,
      receiptNo: '2026-0003',
      reversesPaymentId: payment.id,
      voided: false,
      createdAt: DateTime.now(),
    );
    _payments.add(reversal);
    return reversal;
  }

  @override
  Future<double> applyAttendanceAdjustment(
      String teacherId, InvoiceListItem invoice,
      {required String sessionId,
      required String sessionDate,
      required String newStatus,
      required String reason,}) async {
    await _delay();
    return 0;
  }

  @override
  Future<void> addDiscount(
      String teacherId, String invoiceId,
      {required double amount, required String reason,}) async {
    await _delay();
    if (!(amount > 0)) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'invoices_api_error_discount_negative',
      );
    }
    if (reason.trim().isEmpty) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'invoices_api_error_discount_reason',
      );
    }
    final item = _items.where((i) => i.invoiceId == invoiceId).firstOrNull;
    if (item != null && (amount * 100).round() > (item.total * 100).round()) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'invoices_api_error_discount_too_large',
      );
    }
  }

  @override
  Future<void> voidInvoice(
      String teacherId, String invoiceId, String reason,) async {
    await _delay();
    if (reason.trim().isEmpty) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'invoices_api_void_reason_required',
      );
    }
    _items = [
      for (final i in _items)
        if (i.invoiceId == invoiceId)
          InvoiceListItem(
            invoiceId: i.invoiceId,
            teacherId: i.teacherId,
            studentId: i.studentId,
            groupId: i.groupId,
            periodMonth: i.periodMonth,
            total: 0,
            paid: 0,
            balance: 0,
            isPaid: true,
            status: 'voided',
            voidReason: reason.trim(),
            createdAt: i.createdAt,
            studentName: i.studentName,
            studentCode: i.studentCode,
            groupName: i.groupName,
          )
        else
          i,
    ];
  }

  @override
  Future<List<InvoiceMonthSession>> monthAttendance(
      String teacherId, InvoiceListItem invoice,) async {
    await _delay();
    return [
      InvoiceMonthSession(
        sessionId: 'sess-fake-1',
        sessionDate: '${invoice.periodMonth.substring(0, 7)}-07',
        startTime: '16:00:00',
        status: 'a',
        homeworkDone: false,
        starred: false,
      ),
      InvoiceMonthSession(
        sessionId: 'sess-fake-2',
        sessionDate: '${invoice.periodMonth.substring(0, 7)}-14',
        startTime: '16:00:00',
        status: 'p',
        homeworkDone: true,
        starred: false,
      ),
    ];
  }

  @override
  Future<ReceiptContact> receiptContact(
      String teacherId, String studentId,) async {
    await _delay();
    return const ReceiptContact(
      guardianName: 'ولي أمر تجريبي',
      guardianPhone: '01012345678',
      phone: '01012345678',
    );
  }
}
