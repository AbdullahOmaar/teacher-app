// تنفيذ MoneyRepository — أعمدة الويب حرفيًا
// (features/money/api.ts / cashboxApi.ts / ledgerApi.ts).
import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/finance/data/money_repository.dart';
import 'package:mister/features/finance/domain/ledger_calc.dart';
import 'package:mister/features/finance/domain/models/money.dart';

class MoneyRepositoryImpl implements MoneyRepository {
  MoneyRepositoryImpl(this._service);

  final SupabaseService _service;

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
  // أعمدة الـviews حرفيًا من ledgerApi.ts — الباقي `remaining` لا
  // `balance` (طلبه كان يرفضه PostgREST إنتاجيًا).
  static const String purchaseBalanceCols =
      'purchase_id, teacher_id, supplier_id, purchase_date, total, paid, remaining';
  static const String saleCols =
      'id, teacher_id, student_id, buyer_name, sale_date, amount_paid, note, created_at, updated_at';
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
    final rows = await _service.select('monthly_profit',
        columns: profitCols, filters: {'teacher_id': teacherId},);
    return rows.map(MonthlyProfit.fromJson).toList();
  }

  @override
  Future<double> centerSharePercent(String teacherId) async {
    final rows = await _service.select('teacher_settings',
        columns: 'center_share_percent',
        filters: {'teacher_id': teacherId},);
    if (rows.isEmpty) return 0;
    return (rows.first['center_share_percent'] as num?)?.toDouble() ?? 0;
  }

  @override
  Future<List<Expense>> monthExpenses(
      String teacherId, String monthStart,) async {
    final monthEnd = _monthEnd(monthStart);
    final rows = await _service.selectRange('expenses',
        columns: expenseCols,
        filters: {'teacher_id': teacherId},
        rangeColumn: 'expense_date',
        from: monthStart,
        to: monthEnd,);
    return rows.map(Expense.fromJson).toList();
  }

  @override
  Future<Expense> createExpense(String teacherId, ExpenseInput input) async {
    final row =
        await _service.insertRow('expenses', input.toJson(teacherId));
    return Expense.fromJson(row);
  }

  @override
  Future<Expense> updateExpense(
      String teacherId, String expenseId, ExpenseInput input,) async {
    final row = await _service.updateRow('expenses', input.toJson(teacherId),
        filters: {'teacher_id': teacherId, 'id': expenseId},);
    return Expense.fromJson(row);
  }

  @override
  Future<void> deleteExpense(String teacherId, String expenseId) {
    return _service.deleteRow('expenses',
        filters: {'teacher_id': teacherId, 'id': expenseId},);
  }

  @override
  Future<List<RecurringExpense>> recurring(String teacherId) async {
    final rows = await _service.select('recurring_expenses',
        columns: recurringCols, filters: {'teacher_id': teacherId},);
    return rows.map(RecurringExpense.fromJson).toList();
  }

  @override
  Future<RecurringExpense> createRecurring(
      String teacherId, ExpenseInput input,) async {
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
      String teacherId, String id, ExpenseInput input,) async {
    final row = await _service.updateRow('recurring_expenses', {
      'category': input.category,
      'amount': input.amount,
      'note': input.note,
    }, filters: {'teacher_id': teacherId, 'id': id},);
    return RecurringExpense.fromJson(row);
  }

  @override
  Future<void> deleteRecurring(String teacherId, String id) {
    return _service.deleteRow('recurring_expenses',
        filters: {'teacher_id': teacherId, 'id': id},);
  }

  @override
  Future<ApplyRecurringResult> applyRecurring(
      String teacherId, String monthStart,) async {
    final templates = await recurring(teacherId);
    final existing = await monthExpenses(teacherId, monthStart);
    // مفتاح الازدواج كما الويب حرفيًا (api.ts): فئة + مبلغ + ملحوظة
    // مقصوصة — قالب ثانٍ بنفس الفئة بمبلغ/ملحوظة مختلفين يُطبَّق.
    String dedupeKey(String category, double amount, String? note) =>
        '$category|$amount|${(note ?? '').trim()}';
    final seen = {
      for (final e in existing) dedupeKey(e.category, e.amount, e.note),
    };
    var created = 0;
    var skipped = 0;
    for (final t in templates) {
      final key = dedupeKey(t.category, t.amount, t.note);
      if (seen.contains(key)) {
        skipped += 1;
        continue;
      }
      await createExpense(
        teacherId,
        ExpenseInput(
          expenseDate: monthStart,
          category: t.category,
          amount: t.amount,
          note: t.note,
        ),
      );
      seen.add(key);
      created += 1;
    }
    return ApplyRecurringResult(created: created, skipped: skipped);
  }

  @override
  Future<DaySummary> daySummary(String teacherId, String date) async {
    final pays = await _service.select('payments',
        columns: 'amount, method',
        filters: {'teacher_id': teacherId, 'paid_on': date},);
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
    final exps = await _service.select('expenses',
        columns: 'amount',
        filters: {'teacher_id': teacherId, 'expense_date': date},);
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
    final rows = await _service.select('daily_closings',
        columns: closingCols,
        filters: {'teacher_id': teacherId, 'closing_date': date},);
    if (rows.isEmpty) return null;
    return DailyClosing.fromJson(rows.first);
  }

  @override
  Future<DailyClosing> saveClosing(
      String teacherId, DailyClosingInput input,) async {
    // حراس المعدود كما upsertDailyClosing في الويب.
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
    await _service.upsertRow('daily_closings', {
      'teacher_id': teacherId,
      'closing_date': input.closingDate,
      'expected_cash': summary.cash,
      'expected_electronic': summary.electronic,
      'expenses_total': summary.expenses,
      'counted_cash': input.countedCash,
      'counted_electronic': input.countedElectronic,
      'note': input.note,
      'closed_by': teacherId,
    }, onConflict: 'teacher_id,closing_date',);
    final saved = await closing(teacherId, input.closingDate);
    return saved!;
  }

  @override
  @override
  Future<List<DailyClosing>> closings(String teacherId,
      {int limit = 60,}) async {
    final rows = await _service.selectDesc('daily_closings',
        columns: closingCols,
        filters: {'teacher_id': teacherId},
        orderColumn: 'closing_date',
        limit: limit,);
    return rows.map(DailyClosing.fromJson).toList();
  }

  @override
  Future<DailyAuditData> dailyAudit(String teacherId, String date) async {
    final closingRow = await closing(teacherId, date);
    final cashboxDiffers =
        closingRow != null && diffState(diffOf(closingRow).total) != DiffState.match;
    final pendingProofs = await _service.countExact('payment_proofs',
        filters: {'teacher_id': teacherId, 'status': 'pending'},);
    // بداية اليوم المحلي ISO — created_at خادمية بالتوقيت العالمي.
    final dayStartIso =
        DateTime.parse('${date}T00:00:00').toUtc().toIso8601String();
    final failed = await _service.selectRange('push_delivery_log',
        columns: 'id',
        filters: {'teacher_id': teacherId, 'status': 'failed'},
        rangeColumn: 'created_at',
        from: dayStartIso,
        to: '9999-12-31T23:59:59Z',);
    return DailyAuditData(
      date: date,
      closingExists: closingRow != null,
      cashboxDiffers: cashboxDiffers,
      pendingProofs: pendingProofs,
      failedNotifications: failed.length,
    );
  }

  @override
  Future<List<Supplier>> suppliers(String teacherId) async {
    final rows = await _service.select('suppliers',
        columns: supplierCols, filters: {'teacher_id': teacherId},);
    final list = rows.map(Supplier.fromJson).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return list;
  }

  @override
  Future<void> createSupplier(String teacherId, SupplierInput input) async {
    await _service.insertRow('suppliers', {
      'teacher_id': teacherId,
      'name': input.name.trim(),
      'phone': input.phone,
      'note': input.note,
    });
  }

  @override
  Future<void> updateSupplier(
      String teacherId, String id, SupplierInput input,) async {
    await _service.updateRow('suppliers', {
      'name': input.name.trim(),
      'phone': input.phone,
      'note': input.note,
    }, filters: {'teacher_id': teacherId, 'id': id},);
  }

  @override
  Future<void> deleteSupplier(String teacherId, String id) {
    return _service.deleteRow('suppliers',
        filters: {'teacher_id': teacherId, 'id': id},);
  }

  @override
  Future<List<PurchaseListItem>> purchases(String teacherId) async {
    final rows = await _service.selectUnordered('purchases',
        columns: '$purchaseCols, suppliers(name)',
        filters: {'teacher_id': teacherId},);
    final balances = await _service.select('purchase_balances',
        columns: purchaseBalanceCols, filters: {'teacher_id': teacherId},);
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
        ..['balance'] = balance?['remaining'] ?? 0;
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
  Future<void> createPurchase(String teacherId, PurchaseInput input) async {
    await _service.rpc('create_purchase', {
      'p_teacher_id': teacherId,
      'p_supplier_id': input.supplierId,
      'p_purchase_date': input.purchaseDate,
      'p_note': input.note,
      'p_lines': input.lines.map((l) => l.toJson()).toList(),
    });
  }

  @override
  Future<void> recordPurchasePayment(String teacherId, String purchaseId,
      {required double amount,
      required String method,
      required String paidOn,
      String? note,}) async {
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
    return _service.deleteRow('purchases',
        filters: {'teacher_id': teacherId, 'id': purchaseId},);
  }

  @override
  Future<PurchaseDetail> purchaseDetail(
      String teacherId, String purchaseId,) async {
    final items = await purchases(teacherId);
    final purchase = items.where((p) => p.id == purchaseId).firstOrNull;
    if (purchase == null) {
      throw const AppError(
        kind: AppErrorKind.unknown,
        arbKey: 'money_ledger_detail_error',
        display: DisplayStyle.inline,
      );
    }
    final lineRows = await _service.select('purchase_lines',
        columns: purchaseLineCols, filters: {'purchase_id': purchaseId},);
    final paymentRows = await _service.selectDesc('purchase_payments',
        columns: purchasePaymentCols,
        filters: {'purchase_id': purchaseId},
        orderColumn: 'paid_on',
        limit: 1000,);
    final lines = lineRows
        .map((r) => LedgerLineRow.fromJson(r, parentKey: 'purchase_id'))
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return PurchaseDetail(
      purchase: purchase,
      lines: lines,
      payments: paymentRows.map(PurchasePayment.fromJson).toList(),
    );
  }

  @override
  Future<List<SaleListItem>> sales(String teacherId) async {
    final rows = await _service.selectUnordered('sales',
        columns: '$saleCols, students(name)',
        filters: {'teacher_id': teacherId},);
    final balances = await _service.select('sale_balances',
        columns: saleBalanceCols, filters: {'teacher_id': teacherId},);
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
  Future<List<LedgerLineRow>> saleLines(String teacherId, String saleId) async {
    final rows = await _service.select('sale_lines',
        columns: saleLineCols, filters: {'sale_id': saleId},);
    return rows
        .map((r) => LedgerLineRow.fromJson(r, parentKey: 'sale_id'))
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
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
          .map((l) => {
                'description': l.description.trim(),
                'quantity': l.quantity,
                'unit_price': l.unitPrice,
              },)
          .toList(),
    });
  }

  @override
  Future<void> updateSaleCollected(
      String teacherId, String saleId, double amountPaid,) async {
    await _service.updateRow('sales', {'amount_paid': amountPaid},
        filters: {'teacher_id': teacherId, 'id': saleId},);
  }

  @override
  Future<void> deleteSale(String teacherId, String saleId) {
    return _service.deleteRow('sales',
        filters: {'teacher_id': teacherId, 'id': saleId},);
  }

  @override
  Future<List<SupplierPayable>> supplierPayables(String teacherId) async {
    final rows = await _service.selectDesc('supplier_payables',
        columns: supplierPayableCols,
        filters: {'teacher_id': teacherId},
        orderColumn: 'remaining',
        limit: 1000,);
    return rows.map(SupplierPayable.fromJson).toList();
  }

  @override
  Future<List<MonthlyCentreFinance>> monthlyCentreFinance(
      String teacherId,) async {
    final rows = await _service.selectDesc('monthly_centre_finance',
        columns: monthlyFinanceCols,
        filters: {'teacher_id': teacherId},
        orderColumn: 'month',
        limit: 1000,);
    return rows.map(MonthlyCentreFinance.fromJson).toList();
  }

  String _monthEnd(String monthStart) {
    final parts = monthStart.split('-');
    final year = int.parse(parts[0]);
    final month = int.parse(parts[1]);
    final lastDay = DateTime(year, month + 1, 0).day;
    return '$year-${month.toString().padLeft(2, '0')}-${lastDay.toString().padLeft(2, '0')}';
  }
}
