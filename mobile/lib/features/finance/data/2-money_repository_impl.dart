// تنفيذ MoneyRepository — أعمدة الويب حرفيًا
// (features/money/api.ts / cashboxApi.ts / ledgerApi.ts /
// dailyAudit.ts). الترتيب كما الويب يُفرض في العميل حيث لا يدعمه
// غلاف الخدمة (select يرتّب created_at تصاعديًا فقط).
import 'dart:async';

import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/activity/data/activity_writer.dart';
import 'package:mister/features/activity/domain/models/activity.dart';
import 'package:mister/features/finance/data/money_repository.dart';
import 'package:mister/features/finance/domain/models/money.dart';
import 'package:mister/features/finance/domain/money_calc.dart';

class MoneyRepositoryImpl implements MoneyRepository {
  MoneyRepositoryImpl(this._service, [this._activityWriter]);

  final SupabaseService _service;
  final ActivityWriter? _activityWriter;

  static const String profitCols =
      'teacher_id, month, collected, expenses, center_share_amount, net_profit';
  static const String expenseCols =
      'id, teacher_id, expense_date, category, amount, note, created_at';
  static const String recurringCols =
      'id, teacher_id, category, amount, note, created_at, updated_at';
  static const String closingCols =
      'id, teacher_id, closing_date, expected_cash, expected_electronic, expenses_total, counted_cash, counted_electronic, note, closed_by, created_at, updated_at';
  static const String supplierCols =
      'id, teacher_id, name, phone, note, created_at, updated_at';
  static const String purchaseCols =
      'id, teacher_id, supplier_id, purchase_date, note, created_at, updated_at';
  static const String saleCols =
      'id, teacher_id, student_id, buyer_name, sale_date, amount_paid, note, created_at, updated_at';
  static const String purchaseBalanceCols =
      'purchase_id, teacher_id, supplier_id, purchase_date, total, paid, remaining';
  static const String saleBalanceCols =
      'sale_id, teacher_id, student_id, sale_date, total, paid, remaining';
  static const String purchaseLineCols =
      'id, teacher_id, purchase_id, description, quantity, unit_price, created_at';
  static const String purchasePaymentCols =
      'id, teacher_id, purchase_id, amount, method, paid_on, note, created_at';
  static const String saleLineCols =
      'id, teacher_id, sale_id, description, quantity, unit_price, created_at';
  static const String supplierPayableCols =
      'teacher_id, supplier_id, purchases_count, total, paid, remaining';
  static const String monthlyFinanceCols =
      'teacher_id, month, tuition_collected, sales_total, sales_collected, purchases_total, purchases_paid, expenses, net_cash';

  @override
  Future<List<MonthlyProfit>> monthlyProfit(String teacherId) async {
    final rows = await _service.selectUnordered(
      'monthly_profit',
      columns: profitCols,
      filters: {'teacher_id': teacherId},
    );
    final items = rows.map(MonthlyProfit.fromJson).toList()
      ..sort((a, b) => b.month.compareTo(a.month));
    return items;
  }

  @override
  Future<double> centerSharePercent(String teacherId) async {
    final rows = await _service.select(
      'teacher_settings',
      columns: 'center_share_percent',
      filters: {'teacher_id': teacherId},
    );
    if (rows.isEmpty) return 0;
    return (rows.first['center_share_percent'] as num?)?.toDouble() ?? 0;
  }

  @override
  Future<List<Expense>> monthExpenses(
    String teacherId,
    String monthStart,
  ) async {
    // لا selectRange هنا: غلاف الخدمة يرتّب session_date (عمود
    // حصص) — مصروفات الشهر تُصفّى وتُرتّب في العميل كما الويب
    // (expense_date تنازليًا ثم created_at تنازليًا).
    final start = monthStartOf(monthStart);
    final end = _monthEnd(start);
    final rows = await _service.select(
      'expenses',
      columns: expenseCols,
      filters: {'teacher_id': teacherId},
    );
    final items = rows
        .map(Expense.fromJson)
        .where(
          (e) =>
              e.expenseDate.compareTo(start) >= 0 &&
              e.expenseDate.compareTo(end) <= 0,
        )
        .toList()
      ..sort((a, b) {
        final byDate = b.expenseDate.compareTo(a.expenseDate);
        if (byDate != 0) return byDate;
        return b.createdAt.compareTo(a.createdAt);
      });
    return items;
  }

  @override
  Future<Expense> createExpense(String teacherId, ExpenseInput input) async {
    if (!(input.amount > 0)) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'money_expense_amount_error',
      );
    }
    final row = await _service.insertRow('expenses', input.toJson(teacherId));
    return Expense.fromJson(row);
  }

  @override
  Future<Expense> updateExpense(
    String teacherId,
    String expenseId,
    ExpenseInput input,
  ) async {
    if (!(input.amount > 0)) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'money_expense_amount_error',
      );
    }
    final row = await _service.updateRow(
      'expenses',
      input.toJson(teacherId),
      filters: {'teacher_id': teacherId, 'id': expenseId},
    );
    return Expense.fromJson(row);
  }

  @override
  Future<void> deleteExpense(String teacherId, String expenseId) {
    return _service.deleteRow(
      'expenses',
      filters: {'teacher_id': teacherId, 'id': expenseId},
    );
  }

  @override
  Future<List<RecurringExpense>> recurring(String teacherId) async {
    final rows = await _service.select(
      'recurring_expenses',
      columns: recurringCols,
      filters: {'teacher_id': teacherId},
    );
    // select يرتّب created_at تصاعديًا — وهو ترتيب الويب نفسه.
    return rows.map(RecurringExpense.fromJson).toList();
  }

  @override
  Future<RecurringExpense> createRecurring(
    String teacherId,
    ExpenseInput input,
  ) async {
    if (!(input.amount > 0)) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'money_recurring_amount_error',
      );
    }
    final row = await _service.insertRow('recurring_expenses', {
      'teacher_id': teacherId,
      'category': input.category,
      'amount': input.amount,
      'note': input.note,
    });
    return RecurringExpense.fromJson(row);
  }

  @override
  Future<RecurringExpense> updateRecurring(
    String teacherId,
    String id,
    ExpenseInput input,
  ) async {
    if (!(input.amount > 0)) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'money_recurring_amount_error',
      );
    }
    final row = await _service.updateRow(
      'recurring_expenses',
      {'category': input.category, 'amount': input.amount, 'note': input.note},
      filters: {'teacher_id': teacherId, 'id': id},
    );
    return RecurringExpense.fromJson(row);
  }

  @override
  Future<void> deleteRecurring(String teacherId, String id) {
    return _service.deleteRow(
      'recurring_expenses',
      filters: {'teacher_id': teacherId, 'id': id},
    );
  }

  @override
  Future<ApplyRecurringResult> applyRecurring(
    String teacherId,
    String monthStart,
  ) async {
    // مفتاح الازدواج كما الويب حرفيًا: (الشهر + الفئة + المبلغ +
    // الملحوظة بعد قصّ الفراغات) — قالب سبق تطبيقه في نفس الشهر،
    // أو مصروف يدوي مطابق تمامًا، يُتخطى ولا يُكرَّر أبدًا.
    final start = monthStartOf(monthStart);
    final templates = await recurring(teacherId);
    final existing = await monthExpenses(teacherId, start);
    String key(String category, double amount, String? note) =>
        '$category|$amount|${(note ?? '').trim()}';
    final seen = {for (final e in existing) key(e.category, e.amount, e.note)};
    var created = 0;
    var skipped = 0;
    for (final t in templates) {
      final k = key(t.category, t.amount, t.note);
      if (seen.contains(k)) {
        skipped += 1;
        continue;
      }
      await createExpense(
        teacherId,
        ExpenseInput(
          expenseDate: start,
          category: t.category,
          amount: t.amount,
          note: t.note,
        ),
      );
      seen.add(k);
      created += 1;
    }
    return ApplyRecurringResult(
      created: created,
      skipped: skipped,
      total: templates.length,
    );
  }

  @override
  Future<DaySummary> daySummary(String teacherId, String date) async {
    final pays = await _service.select(
      'payments',
      columns: 'amount, method',
      filters: {'teacher_id': teacherId, 'paid_on': date},
    );
    final byMethod = <String, double>{
      'cash': 0,
      'vodafone_cash': 0,
      'instapay': 0,
      'bank_transfer': 0,
    };
    var paymentCount = 0;
    var reversalCount = 0;
    for (final row in pays) {
      final amount = (row['amount'] as num?)?.toDouble() ?? 0;
      final method = row['method'] as String;
      byMethod[method] = (byMethod[method] ?? 0) + amount;
      paymentCount += 1;
      if (amount < 0) reversalCount += 1;
    }
    final cash = byMethod['cash'] ?? 0;
    final electronic = (byMethod['vodafone_cash'] ?? 0) +
        (byMethod['instapay'] ?? 0) +
        (byMethod['bank_transfer'] ?? 0);
    final total = cash + electronic;
    final exps = await _service.select(
      'expenses',
      columns: 'amount',
      filters: {'teacher_id': teacherId, 'expense_date': date},
    );
    var expenses = 0.0;
    for (final row in exps) {
      expenses += (row['amount'] as num?)?.toDouble() ?? 0;
    }
    final closingRow = await closing(teacherId, date);
    return DaySummary(
      date: date,
      cash: cash,
      electronic: electronic,
      total: total,
      paymentCount: paymentCount,
      reversalCount: reversalCount,
      byMethod: byMethod,
      expenses: expenses,
      expensesCount: exps.length,
      net: total - expenses,
      closing: closingRow,
    );
  }

  @override
  Future<DailyClosing?> closing(String teacherId, String date) async {
    final rows = await _service.select(
      'daily_closings',
      columns: closingCols,
      filters: {'teacher_id': teacherId, 'closing_date': date},
    );
    if (rows.isEmpty) return null;
    return DailyClosing.fromJson(rows.first);
  }

  @override
  Future<List<DailyClosing>> closings(String teacherId) async {
    final rows = await _service.selectDesc(
      'daily_closings',
      columns: closingCols,
      filters: {'teacher_id': teacherId},
      orderColumn: 'closing_date',
      limit: 60,
    );
    return rows.map(DailyClosing.fromJson).toList();
  }

  @override
  Future<DailyClosing> saveClosing(
    String teacherId,
    DailyClosingInput input,
  ) async {
    if (!(input.countedCash >= 0)) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'money_counted_cash_negative_error',
      );
    }
    if (!(input.countedElectronic >= 0)) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'money_counted_electronic_negative_error',
      );
    }
    final summary = await daySummary(teacherId, input.closingDate);
    await _service.upsertRow(
      'daily_closings',
      {
        'teacher_id': teacherId,
        'closing_date': input.closingDate,
        'expected_cash': summary.cash,
        'expected_electronic': summary.electronic,
        'expenses_total': summary.expenses,
        'counted_cash': input.countedCash,
        'counted_electronic': input.countedElectronic,
        'note': input.note,
        'closed_by': teacherId,
      },
      onConflict: 'teacher_id,closing_date',
    );
    final saved = await closing(teacherId, input.closingDate);
    final result = saved!;
    // سجل النشاط كما الويب: حدث واحد للإغلاق/إعادة الإغلاق بلقطة
    // المعدود والمتوقع والفرق الكلي — نار-وانسى (fail-safe).
    final writer = _activityWriter;
    if (writer != null) {
      final countedTotal =
          (result.countedCash ?? 0) + (result.countedElectronic ?? 0);
      final expectedTotal = result.expectedCash + result.expectedElectronic;
      unawaited(
        writer.logActivity(
          teacherId,
          ActivityEvent(
            type: ActivityEventType.cashboxClosed,
            entityType: 'daily_closing',
            entityId: result.id,
            entityLabel: result.closingDate,
            details: {
              'closing_date': result.closingDate,
              'counted_total': countedTotal,
              'expected_total': expectedTotal,
              'diff_total': countedTotal - expectedTotal,
            },
          ),
        ),
      );
    }
    return result;
  }

  @override
  Future<DailyAuditData> dailyAudit(String teacherId, String date) async {
    final closingRow = await closing(teacherId, date);
    final cashboxDiffers = closingRow == null
        ? false
        : diffState(
              diffOf(
                countedCash: closingRow.countedCash ?? 0,
                countedElectronic: closingRow.countedElectronic ?? 0,
                expectedCash: closingRow.expectedCash,
                expectedElectronic: closingRow.expectedElectronic,
              ).total,
            ) !=
            DiffState.match;
    final pendingProofs = await _service.countExact(
      'payment_proofs',
      filters: {'teacher_id': teacherId, 'status': 'pending'},
    );
    // بداية اليوم المحلي — created_at خادمية بالتوقيت العالمي كما
    // الويب؛ العدّ بلا نطاق في غلاف الخدمة فتُصفّى الصفوف هنا.
    final parts = date.split('-').map(int.parse).toList();
    final dayStart = DateTime(parts[0], parts[1], parts[2]);
    final failedRows = await _service.select(
      'push_delivery_log',
      columns: 'id, created_at',
      filters: {'teacher_id': teacherId, 'status': 'failed'},
    );
    final failedNotifications = failedRows.where((row) {
      final created = DateTime.tryParse(row['created_at'] as String? ?? '');
      return created != null && !created.isBefore(dayStart);
    }).length;
    return DailyAuditData(
      date: date,
      closingExists: closingRow != null,
      cashboxDiffers: cashboxDiffers,
      pendingProofs: pendingProofs,
      failedNotifications: failedNotifications,
    );
  }

  @override
  Future<List<Supplier>> suppliers(String teacherId) async {
    final rows = await _service.select(
      'suppliers',
      columns: supplierCols,
      filters: {'teacher_id': teacherId},
    );
    final items = rows.map(Supplier.fromJson).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return items;
  }

  @override
  Future<void> createSupplier(
    String teacherId, {
    required String name,
    String? phone,
    String? note,
  }) async {
    await _service.insertRow('suppliers', {
      'teacher_id': teacherId,
      'name': name.trim(),
      'phone': phone,
      'note': note,
    });
  }

  @override
  Future<void> updateSupplier(
    String supplierId, {
    required String name,
    String? phone,
    String? note,
  }) async {
    await _service.updateRow(
      'suppliers',
      {'name': name.trim(), 'phone': phone, 'note': note},
      filters: {'id': supplierId},
    );
  }

  @override
  Future<void> deleteSupplier(String supplierId) async {
    try {
      await _service.deleteRow('suppliers', filters: {'id': supplierId});
    } on AppError catch (e) {
      // مورد له عمليات شراء: قيد FK — رسالة الويب المخصصة.
      if (e.postgresCode == '23503') {
        throw const AppError(
          kind: AppErrorKind.conflict,
          arbKey: 'money_ledger_supplier_delete_error',
        );
      }
      rethrow;
    }
  }

  @override
  Future<List<PurchaseListItem>> purchases(String teacherId) async {
    final rows = await _service.selectUnordered(
      'purchases',
      columns: '$purchaseCols, suppliers(name)',
      filters: {'teacher_id': teacherId},
    );
    final balances = await _service.selectUnordered(
      'purchase_balances',
      columns: purchaseBalanceCols,
      filters: {'teacher_id': teacherId},
    );
    final byId = <String, Map<String, dynamic>>{
      for (final b in balances) b['purchase_id'] as String: b,
    };
    final items = rows.map((row) {
      final suppliers = row['suppliers'];
      final balance = byId[row['id'] as String];
      final merged = Map<String, dynamic>.from(row)
        ..['supplier_name'] =
            suppliers is Map ? suppliers['name'] as String? : null
        ..['total'] = balance?['total'] ?? 0
        ..['paid'] = balance?['paid'] ?? 0
        ..['remaining'] = balance?['remaining'] ?? 0;
      return PurchaseListItem.fromJson(merged);
    }).toList();
    items.sort((a, b) {
      final byDate = b.purchaseDate.compareTo(a.purchaseDate);
      if (byDate != 0) return byDate;
      return b.createdAt.compareTo(a.createdAt);
    });
    return items;
  }

  @override
  Future<PurchaseDetail> purchaseDetail(String purchaseId) async {
    final purchaseRows = await _service.selectUnordered(
      'purchases',
      columns: '$purchaseCols, suppliers(name)',
      filters: {'id': purchaseId},
    );
    final lineRows = await _service.select(
      'purchase_lines',
      columns: purchaseLineCols,
      filters: {'purchase_id': purchaseId},
    );
    final paymentRows = await _service.select(
      'purchase_payments',
      columns: purchasePaymentCols,
      filters: {'purchase_id': purchaseId},
    );
    final balanceRows = await _service.selectUnordered(
      'purchase_balances',
      columns: purchaseBalanceCols,
      filters: {'purchase_id': purchaseId},
    );
    final row = purchaseRows.first;
    final suppliers = row['suppliers'];
    final balance = balanceRows.isEmpty ? null : balanceRows.first;
    final merged = Map<String, dynamic>.from(row)
      ..['supplier_name'] =
          suppliers is Map ? suppliers['name'] as String? : null
      ..['total'] = balance?['total'] ?? 0
      ..['paid'] = balance?['paid'] ?? 0
      ..['remaining'] = balance?['remaining'] ?? 0;
    final payments = paymentRows.map(PurchasePayment.fromJson).toList()
      ..sort((a, b) => b.paidOn.compareTo(a.paidOn));
    return PurchaseDetail(
      purchase: PurchaseListItem.fromJson(merged),
      lines: lineRows.map(LedgerLineRow.fromJson).toList(),
      payments: payments,
      total: (balance?['total'] as num?)?.toDouble() ?? 0,
      paid: (balance?['paid'] as num?)?.toDouble() ?? 0,
      remaining: (balance?['remaining'] as num?)?.toDouble() ?? 0,
    );
  }

  @override
  Future<void> createPurchase(String teacherId, PurchaseInput input) async {
    await _service.rpc('create_purchase', {
      'p_teacher_id': teacherId,
      'p_supplier_id': input.supplierId,
      'p_purchase_date': input.purchaseDate,
      'p_note': input.note,
      'p_lines': input.lines
          .map(
            (l) => {
              'description': l.description.trim(),
              'quantity': l.quantity,
              'unit_price': l.unitPrice,
            },
          )
          .toList(),
    });
  }

  @override
  Future<void> recordPurchasePayment(
    String teacherId,
    String purchaseId, {
    required double amount,
    required String method,
    required String paidOn,
    String? note,
  }) async {
    await _service.insertRow('purchase_payments', {
      'teacher_id': teacherId,
      'purchase_id': purchaseId,
      'amount': amount,
      'method': method,
      'paid_on': paidOn,
      'note': note,
    });
  }

  @override
  Future<void> deletePurchase(String teacherId, String purchaseId) {
    return _service.deleteRow(
      'purchases',
      filters: {'teacher_id': teacherId, 'id': purchaseId},
    );
  }

  @override
  Future<List<SaleListItem>> sales(String teacherId) async {
    final rows = await _service.selectUnordered(
      'sales',
      columns: '$saleCols, students(name)',
      filters: {'teacher_id': teacherId},
    );
    final balances = await _service.selectUnordered(
      'sale_balances',
      columns: saleBalanceCols,
      filters: {'teacher_id': teacherId},
    );
    final byId = <String, Map<String, dynamic>>{
      for (final b in balances) b['sale_id'] as String: b,
    };
    final items = rows.map((row) {
      final students = row['students'];
      final balance = byId[row['id'] as String];
      final merged = Map<String, dynamic>.from(row)
        ..['student_name'] =
            students is Map ? students['name'] as String? : null
        ..['total'] = balance?['total'] ?? 0
        ..['paid'] = balance?['paid'] ?? 0
        ..['remaining'] = balance?['remaining'] ?? 0;
      return SaleListItem.fromJson(merged);
    }).toList();
    items.sort((a, b) {
      final byDate = b.saleDate.compareTo(a.saleDate);
      if (byDate != 0) return byDate;
      return b.createdAt.compareTo(a.createdAt);
    });
    return items;
  }

  @override
  Future<List<LedgerLineRow>> saleLines(String saleId) async {
    final rows = await _service.select(
      'sale_lines',
      columns: saleLineCols,
      filters: {'sale_id': saleId},
    );
    return rows.map(LedgerLineRow.fromJson).toList();
  }

  @override
  Future<void> createSale(String teacherId, SaleInput input) async {
    await _service.rpc('create_sale', {
      'p_teacher_id': teacherId,
      'p_student_id': input.studentId,
      'p_buyer_name': input.buyerName,
      'p_sale_date': input.saleDate,
      'p_amount_paid': input.amountPaid,
      'p_note': input.note,
      'p_lines': input.lines
          .map(
            (l) => {
              'description': l.description.trim(),
              'quantity': l.quantity,
              'unit_price': l.unitPrice,
            },
          )
          .toList(),
    });
  }

  @override
  Future<void> updateSaleCollected(String saleId, double amountPaid) async {
    await _service.updateRow(
      'sales',
      {'amount_paid': amountPaid},
      filters: {'id': saleId},
    );
  }

  @override
  Future<void> deleteSale(String saleId) {
    return _service.deleteRow('sales', filters: {'id': saleId});
  }

  @override
  Future<List<SupplierPayable>> supplierPayables(String teacherId) async {
    final rows = await _service.selectUnordered(
      'supplier_payables',
      columns: supplierPayableCols,
      filters: {'teacher_id': teacherId},
    );
    final items = rows.map(SupplierPayable.fromJson).toList()
      ..sort((a, b) => b.remaining.compareTo(a.remaining));
    return items;
  }

  @override
  Future<List<MonthlyCentreFinance>> monthlyCentreFinance(
    String teacherId,
  ) async {
    final rows = await _service.selectUnordered(
      'monthly_centre_finance',
      columns: monthlyFinanceCols,
      filters: {'teacher_id': teacherId},
    );
    final items = rows.map(MonthlyCentreFinance.fromJson).toList()
      ..sort((a, b) => b.month.compareTo(a.month));
    return items;
  }

  String _monthEnd(String monthStart) {
    final parts = monthStart.split('-');
    final year = int.parse(parts[0]);
    final month = int.parse(parts[1]);
    final lastDay = DateTime(year, month + 1, 0).day;
    return '$year-${month.toString().padLeft(2, '0')}-${lastDay.toString().padLeft(2, '0')}';
  }
}
