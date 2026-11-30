// اختبارات طبقة بيانات المالية — عقود F2-T1 v2.0 (§8-1).
// الحارس (3A-910)، رقم الإيصال من RPC، العكس، ملحمة الاعتماد،
// ورياضيات ملخص اليوم — كلها على FakeSupabaseService.
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/finance/data/invoices_repository_impl.dart';
import 'package:mister/features/finance/data/money_repository_impl.dart';
import 'package:mister/features/finance/data/payment_proofs_repository_impl.dart';
import 'package:mister/features/finance/domain/models/payment.dart';
import 'package:mister/features/finance/domain/models/payment_proof.dart';

import 'data_layer_test.dart' show FakeSupabaseService;

void main() {
  group('InvoicesRepository — الدفعات', () {
    test('createPayment: يرفض مبلغًا أكبر من الرصيد الحي قبل حجز الإيصال',
        () async {
      final service = FakeSupabaseService();
      service.tables['invoice_balances'] = [
        {
          'invoice_id': 'inv-1',
          'teacher_id': 't1',
          'student_id': 's1',
          'group_id': 'g1',
          'period_month': '2026-11-01',
          'total': 500,
          'paid': 200,
          'balance': 300,
          'is_paid': false,
        },
      ];
      final repo = InvoicesRepositoryImpl(service);
      expect(
        () => repo.createPayment(
          't1',
          'inv-1',
          const PaymentInput(
            amount: 301,
            method: PaymentMethod.cash,
            paidOn: '2026-11-28',
          ),
        ),
        throwsA(isA<AppError>().having(
          (e) => e.arbKey,
          'arbKey',
          'invoices_api_error_payment_exceeds_balance',
        ),),
      );
      // لم يُحجز رقم إيصال: لا نداء next_receipt_no إطلاقًا.
      expect(
        service.rpcCalls.where((c) => c.name == 'next_receipt_no'),
        isEmpty,
      );
    });

    test('createPayment: يحجز الإيصال من RPC ثم يدرج الدفعة', () async {
      final service = FakeSupabaseService();
      service.tables['invoice_balances'] = [
        {
          'invoice_id': 'inv-1',
          'teacher_id': 't1',
          'student_id': 's1',
          'group_id': 'g1',
          'period_month': '2026-11-01',
          'total': 500,
          'paid': 200,
          'balance': 300,
          'is_paid': false,
        },
      ];
      final repo = InvoicesRepositoryImpl(service);
      final payment = await repo.createPayment(
        't1',
        'inv-1',
        const PaymentInput(
          amount: 200,
          method: PaymentMethod.instapay,
          paidOn: '2026-11-28',
        ),
      );
      expect(payment.receiptNo, '2026-0001');
      expect(payment.method, PaymentMethod.instapay);
      expect(
        service.rpcCalls.single.name,
        'next_receipt_no',
      );
      expect(
        service.inserts.single.table,
        'payments',
      );
    });

    test('voidPayment: دفعة سالبة + تعليم الأصلية voided', () async {
      final service = FakeSupabaseService();
      final repo = InvoicesRepositoryImpl(service);
      final original = Payment(
        id: 'pay-1',
        teacherId: 't1',
        invoiceId: 'inv-1',
        amount: 200,
        method: PaymentMethod.cash,
        paidOn: '2026-11-20',
        receiptNo: '2026-0001',
        voided: false,
        createdAt: DateTime.utc(2026, 11, 20),
      );
      final reversal = await repo.voidPayment('t1', original);
      expect(reversal.amount, -200);
      expect(reversal.reversesPaymentId, 'pay-1');
      expect(reversal.method, PaymentMethod.cash);
      final markVoided = service.inserts
          .where((i) => i.table == 'payments')
          .map((i) => i.values)
          .toList();
      expect(markVoided.length, 1);
    });
  });

  group('PaymentProofsRepository — الاعتماد', () {
    test('pending: يستبعد الصفوف اليتيمة (uploaded_at = null)', () async {
      final service = FakeSupabaseService();
      service.tables['payment_proofs'] = [
        {
          'id': 'p-1',
          'teacher_id': 't1',
          'guardian_id': 'gu-1',
          'student_id': 's1',
          'invoice_id': 'inv-1',
          'amount': 300,
          'method': 'vodafone_cash',
          'storage_path': 'proofs/p-1.jpg',
          'status': 'pending',
          'rejection_reason': null,
          'reviewed_by': null,
          'reviewed_at': null,
          'payment_id': null,
          'uploaded_at': '2026-11-10T10:00:00Z',
          'created_at': '2026-11-10T10:00:00Z',
          'updated_at': '2026-11-10T10:00:00Z',
          'students': {'name': 'طالب', 'public_code': 'T-1'},
        },
        {
          'id': 'p-2',
          'teacher_id': 't1',
          'guardian_id': 'gu-1',
          'student_id': 's1',
          'invoice_id': 'inv-1',
          'amount': 300,
          'method': 'cash',
          'storage_path': 'proofs/p-2.jpg',
          'status': 'pending',
          'rejection_reason': null,
          'reviewed_by': null,
          'reviewed_at': null,
          'payment_id': null,
          'uploaded_at': null,
          'created_at': '2026-11-10T11:00:00Z',
          'updated_at': '2026-11-10T11:00:00Z',
          'students': {'name': 'طالب', 'public_code': 'T-1'},
        },
      ];
      final invoices = InvoicesRepositoryImpl(service);
      final repo = PaymentProofsRepositoryImpl(service, invoices);
      final items = await repo.pending('t1');
      expect(items.map((i) => i.id), ['p-1']);
      expect(items.single.studentName, 'طالب');
    });

    test('approve: مبلغ ≤ 0 يرفض قبل أي حجز', () async {
      final service = FakeSupabaseService();
      final invoices = InvoicesRepositoryImpl(service);
      final repo = PaymentProofsRepositoryImpl(service, invoices);
      final proof = PaymentProof(
        id: 'p-1',
        teacherId: 't1',
        storagePath: 'proofs/p-1.jpg',
        status: PaymentProofStatus.pending,
        createdAt: DateTime.utc(2026, 11, 10),
        updatedAt: DateTime.utc(2026, 11, 10),
      );
      expect(
        () => repo.approve(
          't1',
          'rev-1',
          proof,
          const ApproveProofInput(
            invoiceId: 'inv-1',
            amount: 0,
            method: 'cash',
          ),
        ),
        throwsA(isA<AppError>().having(
          (e) => e.arbKey,
          'arbKey',
          'payment_proofs_api_amount_error',
        ),),
      );
    });
  });

  group('MoneyRepository — ملخص اليوم', () {
    test('daySummary: نقدي/إلكتروني/عكسيات/صافي كما في الويب', () async {
      final service = FakeSupabaseService();
      service.tables['payments'] = [
        {
          'teacher_id': 't1',
          'amount': 200,
          'method': 'cash',
          'paid_on': '2026-11-28',
        },
        {
          'teacher_id': 't1',
          'amount': 300,
          'method': 'vodafone_cash',
          'paid_on': '2026-11-28',
        },
        {
          'teacher_id': 't1',
          'amount': -200,
          'method': 'cash',
          'paid_on': '2026-11-28',
        },
      ];
      service.tables['expenses'] = [
        {
          'teacher_id': 't1',
          'amount': 150,
          'expense_date': '2026-11-28',
        },
      ];
      final repo = MoneyRepositoryImpl(service);
      final summary = await repo.daySummary('t1', '2026-11-28');
      expect(summary.cash, 0);
      expect(summary.electronic, 300);
      expect(summary.total, 300);
      expect(summary.paymentCount, 3);
      expect(summary.reversalCount, 1);
      expect(summary.byMethod['vodafone_cash'], 300);
      expect(summary.expenses, 150);
      expect(summary.net, 150);
    });
  });
}
