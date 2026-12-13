// موديلات الفواتير — عقود F2-T1 v2.0 (§8-1). منقولة حرفيًا من
// src/features/invoices/apiQueries.ts (INVOICE_COLS / LINE_COLS /
// BALANCE_COLS). الحالة والرصيد من view ‏invoice_balances — لا حساب
// حالة فاتورة في العميل أبدًا.
class Invoice {
  const Invoice({
    required this.id,
    required this.teacherId,
    required this.studentId,
    this.groupId,
    required this.periodMonth,
    required this.createdAt,
  });

  factory Invoice.fromJson(Map<String, dynamic> json) => Invoice(
        id: json['id'] as String,
        teacherId: json['teacher_id'] as String,
        studentId: json['student_id'] as String,
        groupId: json['group_id'] as String?,
        periodMonth: json['period_month'] as String,
        createdAt: DateTime.parse(json['created_at'] as String),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'teacher_id': teacherId,
        'student_id': studentId,
        'group_id': groupId,
        'period_month': periodMonth,
        'created_at': createdAt.toIso8601String(),
      };

  final String id;
  final String teacherId;
  final String studentId;
  final String? groupId;

  /// أول يوم في الشهر 'YYYY-MM-DD'.
  final String periodMonth;
  final DateTime createdAt;
}

class InvoiceBalance {
  const InvoiceBalance({
    required this.invoiceId,
    required this.teacherId,
    required this.studentId,
    this.groupId,
    required this.periodMonth,
    required this.total,
    required this.paid,
    required this.balance,
    required this.isPaid,
    this.status = 'issued',
    this.voidedAt,
    this.voidReason,
  });

  factory InvoiceBalance.fromJson(Map<String, dynamic> json) =>
      InvoiceBalance(
        invoiceId: json['invoice_id'] as String,
        teacherId: json['teacher_id'] as String,
        studentId: json['student_id'] as String,
        groupId: json['group_id'] as String?,
        periodMonth: json['period_month'] as String,
        total: (json['total'] as num).toDouble(),
        paid: (json['paid'] as num).toDouble(),
        balance: (json['balance'] as num).toDouble(),
        isPaid: json['is_paid'] as bool,
        // status من الـview (0086)؛ صف بلا العمود = صادرة — لا ملغاة صامتة.
        status: json['status'] is String ? json['status'] as String : 'issued',
        voidedAt: json['voided_at'] is String
            ? DateTime.tryParse(json['voided_at'] as String)
            : null,
        voidReason:
            json['void_reason'] is String ? json['void_reason'] as String : null,
      );

  final String invoiceId;
  final String teacherId;
  final String studentId;
  final String? groupId;
  final String periodMonth;
  final double total;
  final double paid;
  final double balance;
  final bool isPaid;

  /// 'issued' | 'voided' (0086) — الملغاة حالة مستقلة ولو صفّر الـview رصيدها.
  final String status;
  final DateTime? voidedAt;
  final String? voidReason;

  bool get isVoided => status == 'voided';
}

/// صف قائمة الفواتير: الرصيد + اسم الطالب وكوده واسم المجموعة.
class InvoiceListItem extends InvoiceBalance {
  const InvoiceListItem({
    required super.invoiceId,
    required super.teacherId,
    required super.studentId,
    required super.groupId,
    required super.periodMonth,
    required super.total,
    required super.paid,
    required super.balance,
    required super.isPaid,
    super.status,
    super.voidedAt,
    super.voidReason,
    required this.createdAt,
    required this.studentName,
    required this.studentCode,
    required this.groupName,
  });

  factory InvoiceListItem.fromJson(Map<String, dynamic> json) =>
      InvoiceListItem(
        invoiceId: json['invoice_id'] as String,
        teacherId: json['teacher_id'] as String,
        studentId: json['student_id'] as String,
        groupId: json['group_id'] as String?,
        periodMonth: json['period_month'] as String,
        total: (json['total'] as num).toDouble(),
        paid: (json['paid'] as num).toDouble(),
        balance: (json['balance'] as num).toDouble(),
        isPaid: json['is_paid'] as bool,
        status: json['status'] is String ? json['status'] as String : 'issued',
        voidedAt: json['voided_at'] is String
            ? DateTime.tryParse(json['voided_at'] as String)
            : null,
        voidReason:
            json['void_reason'] is String ? json['void_reason'] as String : null,
        createdAt: DateTime.parse(json['created_at'] as String),
        studentName: json['student_name'] as String,
        studentCode: json['student_code'] as String,
        groupName: json['group_name'] as String,
      );

  final DateTime createdAt;
  final String studentName;
  final String studentCode;
  final String groupName;
}

class InvoiceLine {
  const InvoiceLine({
    required this.id,
    required this.teacherId,
    required this.invoiceId,
    required this.lineType,
    this.description,
    required this.amount,
    this.reason,
    required this.createdAt,
  });

  factory InvoiceLine.fromJson(Map<String, dynamic> json) => InvoiceLine(
        id: json['id'] as String,
        teacherId: json['teacher_id'] as String,
        invoiceId: json['invoice_id'] as String,
        lineType: json['line_type'] as String,
        description: json['description'] as String?,
        amount: (json['amount'] as num).toDouble(),
        reason: json['reason'] as String?,
        createdAt: DateTime.parse(json['created_at'] as String),
      );

  final String id;
  final String teacherId;
  final String invoiceId;
  final String lineType;
  final String? description;
  final double amount;
  final String? reason;
  final DateTime createdAt;
}
