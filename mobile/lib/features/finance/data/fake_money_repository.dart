// تنفيذ وهمي لـ MoneyRepository — لوضع تطوير الواجهة (USE_FAKE_DATA) فقط.
import 'package:mister/features/finance/data/money_repository.dart';
import 'package:mister/features/finance/domain/models/money.dart';

class FakeMoneyRepository implements MoneyRepository {
  FakeMoneyRepository() {
    _expenses = [
      Expense(
        id: 'exp-fake-1',
        teacherId: 't-1',
        expenseDate: '2026-11-03',
        category: 'supplies',
        amount: 150,
        note: 'أدوات',
        createdAt: DateTime.utc(2026, 11, 3),
      ),
    ];
    _suppliers = [
      Supplier(
        id: 'sup-fake-1',
        teacherId: 't-1',
        name: 'مورّد تجريبي',
        createdAt: DateTime.utc(2026, 11, 1),
      ),
    ];
  }

  late final List<Expense> _expenses;
  late final List<Supplier> _suppliers;

  Future<void> _delay() =>
      Future<void>.delayed(const Duration(milliseconds: 250));

  @override
  Future<List<MonthlyProfit>> monthlyProfit(String teacherId) async {
    await _delay();
    return [
      const MonthlyProfit(
        teacherId: 't-1',
        month: '2026-11-01',
        collected: 5000,
        expenses: 150,
        centerShareAmount: 500,
        netProfit: 4350,
      ),
    ];
  }

  @override
  Future<double> centerSharePercent(String teacherId) async {
    await _delay();
    return 10;
  }

  @override
  Future<List<Expense>> monthExpenses(
      String teacherId, String monthStart,) async {
    await _delay();
    return List.of(_expenses);
  }

  @override
  Future<Expense> createExpense(String teacherId, ExpenseInput input) async {
    await _delay();
    final expense = Expense(
      id: 'exp-fake-${DateTime.now().microsecondsSinceEpoch}',
      teacherId: teacherId,
      expenseDate: input.expenseDate,
      category: input.category,
      amount: input.amount,
      note: input.note,
      createdAt: DateTime.now(),
    );
    _expenses.add(expense);
    return expense;
  }

  @override
  Future<Expense> updateExpense(
      String teacherId, String expenseId, ExpenseInput input,) async {
    await _delay();
    final index = _expenses.indexWhere((e) => e.id == expenseId);
    final updated = Expense(
      id: expenseId,
      teacherId: teacherId,
      expenseDate: input.expenseDate,
      category: input.category,
      amount: input.amount,
      note: input.note,
      createdAt: _expenses[index].createdAt,
    );
    _expenses[index] = updated;
    return updated;
  }

  @override
  Future<void> deleteExpense(String teacherId, String expenseId) async {
    await _delay();
    _expenses.removeWhere((e) => e.id == expenseId);
  }

  @override
  Future<List<RecurringExpense>> recurring(String teacherId) async {
    await _delay();
    return const [];
  }

  @override
  Future<RecurringExpense> createRecurring(
      String teacherId, ExpenseInput input,) async {
    await _delay();
    return RecurringExpense(
      id: 'rec-fake-${DateTime.now().microsecondsSinceEpoch}',
      teacherId: teacherId,
      category: input.category,
      amount: input.amount,
      note: input.note,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
  }

  @override
  Future<RecurringExpense> updateRecurring(
      String teacherId, String id, ExpenseInput input,) async {
    await _delay();
    return RecurringExpense(
      id: id,
      teacherId: teacherId,
      category: input.category,
      amount: input.amount,
      note: input.note,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
  }

  @override
  Future<void> deleteRecurring(String teacherId, String id) async {
    await _delay();
  }

  @override
  Future<ApplyRecurringResult> applyRecurring(
      String teacherId, String monthStart,) async {
    await _delay();
    return const ApplyRecurringResult(created: 0, skipped: 0);
  }

  @override
  Future<DaySummary> daySummary(String teacherId, String date) async {
    await _delay();
    return const DaySummary(
      date: '2026-11-28',
      cash: 200,
      electronic: 300,
      total: 500,
      paymentCount: 2,
      reversalCount: 0,
      byMethod: {
        'cash': 200,
        'vodafone_cash': 300,
        'instapay': 0,
        'bank_transfer': 0,
      },
      expenses: 150,
      expensesCount: 1,
      net: 350,
    );
  }

  @override
  Future<DailyClosing?> closing(String teacherId, String date) async {
    await _delay();
    return null;
  }

  @override
  Future<DailyClosing> saveClosing(
      String teacherId, DailyClosingInput input,) async {
    await _delay();
    final now = DateTime.now();
    return DailyClosing(
      id: 'close-fake-${now.microsecondsSinceEpoch}',
      teacherId: teacherId,
      closingDate: input.closingDate,
      expectedCash: 200,
      expectedElectronic: 300,
      expensesTotal: 150,
      countedCash: input.countedCash,
      countedElectronic: input.countedElectronic,
      note: input.note,
      closedBy: teacherId,
      createdAt: now,
      updatedAt: now,
    );
  }

  @override
  Future<List<Supplier>> suppliers(String teacherId) async {
    await _delay();
    return List.of(_suppliers);
  }

  @override
  Future<List<PurchaseListItem>> purchases(String teacherId) async {
    await _delay();
    return const [];
  }

  @override
  Future<void> createPurchase(String teacherId, PurchaseInput input) async {
    await _delay();
  }

  @override
  Future<void> recordPurchasePayment(String teacherId, String purchaseId,
      {required double amount,
      required String method,
      required String paidOn,
      String? note,}) async {
    await _delay();
  }

  @override
  Future<void> deletePurchase(String teacherId, String purchaseId) async {
    await _delay();
  }
}
