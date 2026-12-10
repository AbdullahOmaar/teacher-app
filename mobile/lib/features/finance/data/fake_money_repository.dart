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
    _closings = [
      DailyClosing(
        id: 'close-fake-1',
        teacherId: 't-1',
        closingDate: '2026-11-27',
        expectedCash: 400,
        expectedElectronic: 300,
        expensesTotal: 50,
        countedCash: 400,
        countedElectronic: 300,
        closedBy: 't-1',
        createdAt: DateTime.utc(2026, 11, 27, 20),
        updatedAt: DateTime.utc(2026, 11, 27, 20),
      ),
      DailyClosing(
        id: 'close-fake-2',
        teacherId: 't-1',
        closingDate: '2026-11-26',
        expectedCash: 500,
        expectedElectronic: 200,
        expensesTotal: 0,
        countedCash: 450,
        countedElectronic: 200,
        note: 'عجز نقدي قيد المراجعة',
        closedBy: 't-1',
        createdAt: DateTime.utc(2026, 11, 26, 20),
        updatedAt: DateTime.utc(2026, 11, 26, 20),
      ),
    ];
    _sales = [
      SaleListItem(
        id: 'sale-fake-1',
        teacherId: 't-1',
        buyerName: 'مشتري تجريبي',
        saleDate: '2026-11-25',
        amountPaid: 100,
        total: 250,
        paid: 100,
        remaining: 150,
        createdAt: DateTime.utc(2026, 11, 25),
      ),
    ];
  }

  late final List<Expense> _expenses;
  late final List<Supplier> _suppliers;
  late final List<DailyClosing> _closings;
  late final List<SaleListItem> _sales;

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
    return [
      PurchaseListItem(
        id: 'pur-fake-1',
        teacherId: teacherId,
        supplierId: 'sup-fake-1',
        purchaseDate: '2026-11-20',
        supplierName: 'مورّد تجريبي',
        total: 1000,
        paid: 400,
        balance: 600,
        createdAt: DateTime.utc(2026, 11, 20),
      ),
    ];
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

  @override
  Future<List<DailyClosing>> closings(String teacherId,
      {int limit = 60,}) async {
    await _delay();
    final list = List.of(_closings)
      ..sort((a, b) => b.closingDate.compareTo(a.closingDate));
    return list.take(limit).toList();
  }

  @override
  Future<DailyAuditData> dailyAudit(String teacherId, String date) async {
    await _delay();
    final closing =
        _closings.where((c) => c.closingDate == date).firstOrNull;
    return DailyAuditData(
      date: date,
      closingExists: closing != null,
      cashboxDiffers: closing != null &&
          ((closing.countedCash ?? 0) +
                  (closing.countedElectronic ?? 0) -
                  closing.expectedCash -
                  closing.expectedElectronic)
              .abs() >=
              0.005,
      pendingProofs: 1,
      failedNotifications: 0,
    );
  }

  @override
  Future<void> createSupplier(String teacherId, SupplierInput input) async {
    await _delay();
    _suppliers.add(Supplier(
      id: 'sup-fake-${DateTime.now().microsecondsSinceEpoch}',
      teacherId: teacherId,
      name: input.name.trim(),
      phone: input.phone,
      note: input.note,
      createdAt: DateTime.now(),
    ),);
  }

  @override
  Future<void> updateSupplier(
      String teacherId, String id, SupplierInput input,) async {
    await _delay();
    final i = _suppliers.indexWhere((s) => s.id == id);
    if (i < 0) return;
    _suppliers[i] = Supplier(
      id: id,
      teacherId: teacherId,
      name: input.name.trim(),
      phone: input.phone,
      note: input.note,
      createdAt: _suppliers[i].createdAt,
    );
  }

  @override
  Future<void> deleteSupplier(String teacherId, String id) async {
    await _delay();
    _suppliers.removeWhere((s) => s.id == id);
  }

  @override
  Future<PurchaseDetail> purchaseDetail(
      String teacherId, String purchaseId,) async {
    await _delay();
    final purchase = (await purchases(teacherId))
        .where((p) => p.id == purchaseId)
        .first;
    return PurchaseDetail(
      purchase: purchase,
      lines: [
        LedgerLineRow(
          id: 'line-fake-1',
          teacherId: teacherId,
          parentId: purchaseId,
          description: 'ملازم',
          quantity: 10,
          unitPrice: 100,
          createdAt: DateTime.utc(2026, 11, 20),
        ),
      ],
      payments: [
        PurchasePayment(
          id: 'pay-fake-1',
          teacherId: teacherId,
          purchaseId: purchaseId,
          amount: 400,
          method: 'cash',
          paidOn: '2026-11-21',
          createdAt: DateTime.utc(2026, 11, 21),
        ),
      ],
    );
  }

  @override
  Future<List<SaleListItem>> sales(String teacherId) async {
    await _delay();
    return List.of(_sales);
  }

  @override
  Future<List<LedgerLineRow>> saleLines(String teacherId, String saleId) async {
    await _delay();
    return [
      LedgerLineRow(
        id: 'sline-fake-1',
        teacherId: teacherId,
        parentId: saleId,
        description: 'كتاب',
        quantity: 1,
        unitPrice: 250,
        createdAt: DateTime.utc(2026, 11, 25),
      ),
    ];
  }

  @override
  Future<void> createSale(String teacherId, SaleInput input) async {
    await _delay();
    final total =
        input.lines.fold<double>(0, (s, l) => s + l.quantity * l.unitPrice);
    _sales.insert(
      0,
      SaleListItem(
        id: 'sale-fake-${DateTime.now().microsecondsSinceEpoch}',
        teacherId: teacherId,
        studentId: input.studentId,
        buyerName: input.buyerName,
        saleDate: input.saleDate,
        amountPaid: input.amountPaid,
        note: input.note,
        total: total,
        paid: input.amountPaid,
        remaining: total - input.amountPaid,
        createdAt: DateTime.now(),
      ),
    );
  }

  @override
  Future<void> updateSaleCollected(
      String teacherId, String saleId, double amountPaid,) async {
    await _delay();
    final i = _sales.indexWhere((s) => s.id == saleId);
    if (i < 0) return;
    final s = _sales[i];
    _sales[i] = SaleListItem(
      id: s.id,
      teacherId: s.teacherId,
      studentId: s.studentId,
      buyerName: s.buyerName,
      saleDate: s.saleDate,
      amountPaid: amountPaid,
      note: s.note,
      studentName: s.studentName,
      total: s.total,
      paid: amountPaid,
      remaining: s.total - amountPaid,
      createdAt: s.createdAt,
    );
  }

  @override
  Future<void> deleteSale(String teacherId, String saleId) async {
    await _delay();
    _sales.removeWhere((s) => s.id == saleId);
  }

  @override
  Future<List<SupplierPayable>> supplierPayables(String teacherId) async {
    await _delay();
    return [
      SupplierPayable(
        teacherId: teacherId,
        supplierId: 'sup-fake-1',
        purchasesCount: 1,
        total: 1000,
        paid: 400,
        remaining: 600,
      ),
    ];
  }

  @override
  Future<List<MonthlyCentreFinance>> monthlyCentreFinance(
      String teacherId,) async {
    await _delay();
    return [
      MonthlyCentreFinance(
        teacherId: teacherId,
        month: '2026-11-01',
        tuitionCollected: 5000,
        salesTotal: 250,
        salesCollected: 100,
        purchasesTotal: 1000,
        purchasesPaid: 400,
        expenses: 150,
        netCash: 4550,
      ),
    ];
  }
}
