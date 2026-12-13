// موديلات الدفعات — عقود F2-T1 v2.0 (§8-1). منقولة حرفيًا من
// src/types/database.ts + src/features/invoices/apiShared.ts (PAY_COLS).
// الدفعات دفتر مستقل: لا حذف ولا تعديل للمبلغ أبدًا — التصحيح بدفعة
// عكسية سالبة فقط (المرجع §5.3).
enum PaymentMethod {
  cash,
  vodafoneCash,
  instapay,
  bankTransfer,
}

String paymentMethodToDb(PaymentMethod method) => switch (method) {
      PaymentMethod.cash => 'cash',
      PaymentMethod.vodafoneCash => 'vodafone_cash',
      PaymentMethod.instapay => 'instapay',
      PaymentMethod.bankTransfer => 'bank_transfer',
    };

PaymentMethod paymentMethodFromDb(String value) => switch (value) {
      'cash' => PaymentMethod.cash,
      'vodafone_cash' => PaymentMethod.vodafoneCash,
      'instapay' => PaymentMethod.instapay,
      'bank_transfer' => PaymentMethod.bankTransfer,
      _ => throw ArgumentError('Unknown payment_method: $value'),
    };

class Payment {
  const Payment({
    required this.id,
    required this.teacherId,
    required this.invoiceId,
    required this.amount,
    required this.method,
    required this.paidOn,
    this.receiptNo,
    this.reversesPaymentId,
    this.idempotencyKey,
    required this.voided,
    required this.createdAt,
  });

  factory Payment.fromJson(Map<String, dynamic> json) => Payment(
        id: json['id'] as String,
        teacherId: json['teacher_id'] as String,
        invoiceId: json['invoice_id'] as String,
        amount: (json['amount'] as num).toDouble(),
        method: paymentMethodFromDb(json['method'] as String),
        paidOn: json['paid_on'] as String,
        receiptNo: json['receipt_no'] as String?,
        reversesPaymentId: json['reverses_payment_id'] as String?,
        idempotencyKey: json['idempotency_key'] as String?,
        voided: json['voided'] as bool? ?? false,
        createdAt: DateTime.parse(json['created_at'] as String),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'teacher_id': teacherId,
        'invoice_id': invoiceId,
        'amount': amount,
        'method': paymentMethodToDb(method),
        'paid_on': paidOn,
        'receipt_no': receiptNo,
        'reverses_payment_id': reversesPaymentId,
        'idempotency_key': idempotencyKey,
        'voided': voided,
        'created_at': createdAt.toIso8601String(),
      };

  final String id;
  final String teacherId;
  final String invoiceId;
  final double amount;
  final PaymentMethod method;

  /// تاريخ الدفع 'YYYY-MM-DD'.
  final String paidOn;

  /// من RPC ‏next_receipt_no حصرًا — لا ترقيم يدوي أبدًا.
  final String? receiptNo;

  /// الدفعة الأصلية التي يعكسها هذا الصف (null = دفعة عادية).
  final String? reversesPaymentId;
  final String? idempotencyKey;
  final bool voided;
  final DateTime createdAt;
}

/// مدخلات دفعة جديدة — المبلغ والطريقة والتاريخ فقط؛ رقم الإيصال
/// يحجزه الريبو من RPC قبل الإدراج.
class PaymentInput {
  const PaymentInput({
    required this.amount,
    required this.method,
    required this.paidOn,
    this.idempotencyKey,
  });

  final double amount;
  final PaymentMethod method;
  final String paidOn;

  /// مفتاح عدم التكرار (MR-D12): إعادة الإرسال بنفس المفتاح تعيد
  /// الدفعة القائمة نفسها بلا إيصال جديد ولا إدراج مكرر.
  final String? idempotencyKey;
}
