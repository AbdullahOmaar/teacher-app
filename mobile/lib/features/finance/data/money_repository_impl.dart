// تنفيذ MoneyRepository — أعمدة الويب حرفيًا
// (features/money/api.ts / cashboxApi.ts / ledgerApi.ts).
import 'package:mister/core/data/services.dart';
import 'package:mister/features/finance/data/money_repository.dart';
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
    final appliedCategories = {
      for (final e in existing) e.category,
    };
    var created = 0;
    var skipped = 0;
    for (final t in templates) {
      if (appliedCategories.contains(t.category)) {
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
  Future<List<Supplier>> suppliers(String teacherId) async {
    final rows = await _service.select('suppliers',
        columns: supplierCols, filters: {'teacher_id': teacherId},);
    return rows.map(Supplier.fromJson).toList();
  }

  @override
  Future<List<PurchaseListItem>> purchases(String teacherId) async {
    final rows = await _service.selectUnordered('purchases',
        columns: '$purchaseCols, suppliers(name)',
        filters: {'teacher_id': teacherId},);
    final balances = await _service.select('purchase_balances',
        columns: 'purchase_id, total, paid, balance',
        filters: {'teacher_id': teacherId},);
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
        ..['balance'] = balance?['balance'] ?? 0;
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

  String _monthEnd(String monthStart) {
    final parts = monthStart.split('-');
    final year = int.parse(parts[0]);
    final month = int.parse(parts[1]);
    final lastDay = DateTime(year, month + 1, 0).day;
    return '$year-${month.toString().padLeft(2, '0')}-${lastDay.toString().padLeft(2, '0')}';
  }
}
