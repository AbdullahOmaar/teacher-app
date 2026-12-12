// موديلات الفلوس — عقود F2-T1 v2.0 (§8-1). منقولة حرفيًا من
// src/features/money/api.ts (PROFIT_COLS / EXPENSE_COLS /
// RECURRING_COLS) و cashboxApi.ts (CLOSING_COLS) و ledgerApi.ts.
// الأرصدة والملخصات مشتقة من الـviews — لا حساب في العميل.
class Expense {
  const Expense({
    required this.id,
    required this.teacherId,
    required this.expenseDate,
    required this.category,
    required this.amount,
    this.note,
    required this.createdAt,
  });

  factory Expense.fromJson(Map<String, dynamic> json) => Expense(
        id: json['id'] as String,
        teacherId: json['teacher_id'] as String,
        expenseDate: json['expense_date'] as String,
        category: json['category'] as String,
        amount: (json['amount'] as num).toDouble(),
        note: json['note'] as String?,
        createdAt: DateTime.parse(json['created_at'] as String),
      );

  final String id;
  final String teacherId;

  /// تاريخ المصروف 'YYYY-MM-DD'.
  final String expenseDate;
  final String category;
  final double amount;
  final String? note;
  final DateTime createdAt;
}

class ExpenseInput {
  const ExpenseInput({
    required this.expenseDate,
    required this.category,
    required this.amount,
    this.note,
  });

  final String expenseDate;
  final String category;
  final double amount;
  final String? note;

  Map<String, dynamic> toJson(String teacherId) => {
        'teacher_id': teacherId,
        'expense_date': expenseDate,
        'category': category,
        'amount': amount,
        'note': note,
      };
}

class RecurringExpense {
  const RecurringExpense({
    required this.id,
    required this.teacherId,
    required this.category,
    required this.amount,
    this.note,
    required this.createdAt,
    required this.updatedAt,
  });

  factory RecurringExpense.fromJson(Map<String, dynamic> json) =>
      RecurringExpense(
        id: json['id'] as String,
        teacherId: json['teacher_id'] as String,
        category: json['category'] as String,
        amount: (json['amount'] as num).toDouble(),
        note: json['note'] as String?,
        createdAt: DateTime.parse(json['created_at'] as String),
        updatedAt: DateTime.parse(json['updated_at'] as String),
      );

  final String id;
  final String teacherId;
  final String category;
  final double amount;
  final String? note;
  final DateTime createdAt;
  final DateTime updatedAt;
}

class MonthlyProfit {
  const MonthlyProfit({
    required this.teacherId,
    required this.month,
    required this.collected,
    required this.expenses,
    required this.centerShareAmount,
    required this.netProfit,
  });

  factory MonthlyProfit.fromJson(Map<String, dynamic> json) =>
      MonthlyProfit(
        teacherId: json['teacher_id'] as String,
        month: json['month'] as String,
        collected: (json['collected'] as num).toDouble(),
        expenses: (json['expenses'] as num).toDouble(),
        centerShareAmount: (json['center_share_amount'] as num).toDouble(),
        netProfit: (json['net_profit'] as num).toDouble(),
      );

  final String teacherId;

  /// الشهر 'YYYY-MM-01'.
  final String month;
  final double collected;
  final double expenses;
  final double centerShareAmount;
  final double netProfit;
}

/// ملخص يوم من الخزنة (cashboxApi.fetchDaySummary) — محسوب حيًا من
/// payments + expenses لذلك اليوم؛ الأرقام أرقام، لا نصوص منسقة.
/// صافي اليوم للعرض = إجمالي التحصيل − المصروفات.
class DaySummary {
  const DaySummary({
    required this.date,
    required this.cash,
    required this.electronic,
    required this.total,
    required this.paymentCount,
    required this.reversalCount,
    required this.byMethod,
    required this.expenses,
    required this.expensesCount,
    required this.net,
    this.closing,
  });

  final String date;

  /// متوقع نقدي: مجموع دفعات cash في اليوم (صافي العكسيات).
  final double cash;

  /// متوقع إلكتروني: مجموع دفعات الطرق الإلكترونية (صافي العكسيات).
  final double electronic;

  /// إجمالي تحصيل اليوم = نقدي + إلكتروني.
  final double total;

  /// عدد صفوف دفعات اليوم (يشمل صفوف العكس).
  final int paymentCount;

  /// عدد صفوف العكس داخل دفعات اليوم.
  final int reversalCount;

  /// تفصيل المتوقع بكل طريقة دفع على حدة (مفاتيح: cash /
  /// vodafone_cash / instapay / bank_transfer).
  final Map<String, double> byMethod;
  final double expenses;
  final int expensesCount;
  final double net;
  final DailyClosing? closing;
}

/// سجل إغلاق يومي — صف واحد لكل (مدرس، يوم) بقيد فريد؛ الحفظ upsert
/// (migration 0004): أول حفظ ينشئ، وإعادة الفتح تحدّث نفس الصف.
class DailyClosing {
  const DailyClosing({
    required this.id,
    required this.teacherId,
    required this.closingDate,
    required this.expectedCash,
    required this.expectedElectronic,
    required this.expensesTotal,
    this.countedCash,
    this.countedElectronic,
    this.note,
    this.closedBy,
    required this.createdAt,
    required this.updatedAt,
  });

  factory DailyClosing.fromJson(Map<String, dynamic> json) => DailyClosing(
        id: json['id'] as String,
        teacherId: json['teacher_id'] as String,
        closingDate: json['closing_date'] as String,
        expectedCash: (json['expected_cash'] as num).toDouble(),
        expectedElectronic: (json['expected_electronic'] as num).toDouble(),
        expensesTotal: (json['expenses_total'] as num).toDouble(),
        countedCash: (json['counted_cash'] as num?)?.toDouble(),
        countedElectronic: (json['counted_electronic'] as num?)?.toDouble(),
        note: json['note'] as String?,
        closedBy: json['closed_by'] as String?,
        createdAt: DateTime.parse(json['created_at'] as String),
        updatedAt: DateTime.parse(json['updated_at'] as String),
      );

  final String id;
  final String teacherId;
  final String closingDate;
  final double expectedCash;
  final double expectedElectronic;
  final double expensesTotal;
  final double? countedCash;
  final double? countedElectronic;
  final String? note;
  final String? closedBy;
  final DateTime createdAt;
  final DateTime updatedAt;
}

class DailyClosingInput {
  const DailyClosingInput({
    required this.closingDate,
    required this.countedCash,
    required this.countedElectronic,
    this.note,
  });

  final String closingDate;
  final double countedCash;
  final double countedElectronic;
  final String? note;
}

/// مورّد (سجل المشتريات — ledgerApi).
class Supplier {
  const Supplier({
    required this.id,
    required this.teacherId,
    required this.name,
    this.phone,
    this.note,
    required this.createdAt,
  });

  factory Supplier.fromJson(Map<String, dynamic> json) => Supplier(
        id: json['id'] as String,
        teacherId: json['teacher_id'] as String,
        name: json['name'] as String,
        phone: json['phone'] as String?,
        note: json['note'] as String?,
        createdAt: DateTime.parse(json['created_at'] as String),
      );

  final String id;
  final String teacherId;
  final String name;
  final String? phone;
  final String? note;
  final DateTime createdAt;
}

/// صف قائمة المشتريات: رأس المشتراة + اسم المورّد + الرصيد من view
/// ‏purchase_balances — الإجماليات لا تُقرأ من الرأس أبدًا.
class PurchaseListItem {
  const PurchaseListItem({
    required this.id,
    required this.teacherId,
    this.supplierId,
    required this.purchaseDate,
    this.note,
    this.supplierName,
    required this.total,
    required this.paid,
    required this.balance,
    required this.createdAt,
  });

  factory PurchaseListItem.fromJson(Map<String, dynamic> json) =>
      PurchaseListItem(
        id: json['id'] as String,
        teacherId: json['teacher_id'] as String,
        supplierId: json['supplier_id'] as String?,
        purchaseDate: json['purchase_date'] as String,
        note: json['note'] as String?,
        supplierName: json['supplier_name'] as String?,
        total: (json['total'] as num?)?.toDouble() ?? 0,
        paid: (json['paid'] as num?)?.toDouble() ?? 0,
        balance: (json['balance'] as num?)?.toDouble() ?? 0,
        createdAt: DateTime.parse(json['created_at'] as String),
      );

  final String id;
  final String teacherId;
  final String? supplierId;
  final String purchaseDate;
  final String? note;
  final String? supplierName;
  final double total;
  final double paid;
  final double balance;
  final DateTime createdAt;
}

/// بند مشتراة (سطر في RPC ‏create_purchase).
class LedgerLine {
  const LedgerLine({
    required this.description,
    required this.quantity,
    required this.unitPrice,
  });

  final String description;
  final int quantity;
  final double unitPrice;

  Map<String, dynamic> toJson() => {
        'description': description,
        'quantity': quantity,
        'unit_price': unitPrice,
      };
}

/// مدخلات مشتراة جديدة — الإنشاء الذرّي (رأس + بنود) عبر RPC
/// ‏create_purchase فقط؛ لا إدراج مباشر في purchases.
class PurchaseInput {
  const PurchaseInput({
    this.supplierId,
    required this.purchaseDate,
    this.note,
    required this.lines,
  });

  final String? supplierId;
  final String purchaseDate;
  final String? note;
  final List<LedgerLine> lines;
}
