// موديلات إثباتات الدفع — عقود F2-T1 v2.0 (§8-1). منقولة حرفيًا من
// src/features/payment-proofs/api.ts (PROOF_COLS) و migration
// 0005_payment_proofs.sql (enum payment_proof_status).
// الصفوف اليتيمة من رفع منقطع (uploaded_at = null) لا تصل للمدرس أبدًا.
enum PaymentProofStatus { pending, approved, rejected }

PaymentProofStatus paymentProofStatusFromDb(String value) =>
    switch (value) {
      'pending' => PaymentProofStatus.pending,
      'approved' => PaymentProofStatus.approved,
      'rejected' => PaymentProofStatus.rejected,
      _ => throw ArgumentError('Unknown payment_proof_status: $value'),
    };

String paymentProofStatusToDb(PaymentProofStatus status) =>
    switch (status) {
      PaymentProofStatus.pending => 'pending',
      PaymentProofStatus.approved => 'approved',
      PaymentProofStatus.rejected => 'rejected',
    };

class PaymentProof {
  const PaymentProof({
    required this.id,
    required this.teacherId,
    this.guardianId,
    this.studentId,
    this.invoiceId,
    this.amount,
    this.method,
    required this.storagePath,
    required this.status,
    this.rejectionReason,
    this.reviewedBy,
    this.reviewedAt,
    this.paymentId,
    this.uploadedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  factory PaymentProof.fromJson(Map<String, dynamic> json) => PaymentProof(
        id: json['id'] as String,
        teacherId: json['teacher_id'] as String,
        guardianId: json['guardian_id'] as String?,
        studentId: json['student_id'] as String?,
        invoiceId: json['invoice_id'] as String?,
        amount: (json['amount'] as num?)?.toDouble(),
        method: json['method'] as String?,
        storagePath: json['storage_path'] as String,
        status: paymentProofStatusFromDb(json['status'] as String),
        rejectionReason: json['rejection_reason'] as String?,
        reviewedBy: json['reviewed_by'] as String?,
        reviewedAt: json['reviewed_at'] == null
            ? null
            : DateTime.parse(json['reviewed_at'] as String),
        paymentId: json['payment_id'] as String?,
        uploadedAt: json['uploaded_at'] == null
            ? null
            : DateTime.parse(json['uploaded_at'] as String),
        createdAt: DateTime.parse(json['created_at'] as String),
        updatedAt: DateTime.parse(json['updated_at'] as String),
      );

  final String id;
  final String teacherId;
  final String? guardianId;
  final String? studentId;
  final String? invoiceId;

  /// المبلغ المدّعى — الاعتماد النهائي قد يعدّله المدرس.
  final double? amount;

  /// الطريقة المدّعاة — الاعتماد النهائي قد يعدّلها.
  final String? method;
  final String storagePath;
  final PaymentProofStatus status;
  final String? rejectionReason;
  final String? reviewedBy;
  final DateTime? reviewedAt;

  /// الدفعة الناتجة عند الاعتماد.
  final String? paymentId;
  final DateTime? uploadedAt;
  final DateTime createdAt;
  final DateTime updatedAt;
}

/// إثبات معلّق في طابور المراجعة: بيانات الطالب مدمجة (join students).
class PendingProofItem extends PaymentProof {
  const PendingProofItem({
    required super.id,
    required super.teacherId,
    required super.guardianId,
    required super.studentId,
    required super.invoiceId,
    required super.amount,
    required super.method,
    required super.storagePath,
    required super.status,
    required super.rejectionReason,
    required super.reviewedBy,
    required super.reviewedAt,
    required super.paymentId,
    required super.uploadedAt,
    required super.createdAt,
    required super.updatedAt,
    required this.studentName,
    required this.studentCode,
  });

  factory PendingProofItem.fromJson(Map<String, dynamic> json) =>
      PendingProofItem(
        id: json['id'] as String,
        teacherId: json['teacher_id'] as String,
        guardianId: json['guardian_id'] as String?,
        studentId: json['student_id'] as String?,
        invoiceId: json['invoice_id'] as String?,
        amount: (json['amount'] as num?)?.toDouble(),
        method: json['method'] as String?,
        storagePath: json['storage_path'] as String,
        status: paymentProofStatusFromDb(json['status'] as String),
        rejectionReason: json['rejection_reason'] as String?,
        reviewedBy: json['reviewed_by'] as String?,
        reviewedAt: json['reviewed_at'] == null
            ? null
            : DateTime.parse(json['reviewed_at'] as String),
        paymentId: json['payment_id'] as String?,
        uploadedAt: json['uploaded_at'] == null
            ? null
            : DateTime.parse(json['uploaded_at'] as String),
        createdAt: DateTime.parse(json['created_at'] as String),
        updatedAt: DateTime.parse(json['updated_at'] as String),
        studentName: json['student_name'] as String,
        studentCode: json['student_code'] as String,
      );

  final String studentName;
  final String studentCode;
}

/// مدخلات اعتماد الإثبات — القرار الأخير للمدرس دائمًا (تبدأ من المدّعى).
class ApproveProofInput {
  const ApproveProofInput({
    required this.invoiceId,
    required this.amount,
    required this.method,
    this.paidOn,
  });

  final String invoiceId;
  final double amount;
  final String method;

  /// تاريخ الدفع المعتمد — افتراضيًا اليوم.
  final String? paidOn;
}
