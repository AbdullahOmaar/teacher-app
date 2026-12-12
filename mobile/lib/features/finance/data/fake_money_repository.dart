// تنفيذ وهمي لـ MoneyRepository — لوضع تطوير الواجهة (USE_FAKE_DATA)
// واللقطات الذهبية. بذور ثابتة على مرساة FakeDatabase (سبت
// 2026-11-28) وعمليات حالة كاملة حتى تعمل تدفقات الشاشات الأربع.
import 'package:mister/core/data/fake_database.dart';
import 'package:mister/features/finance/data/money_repository.dart';
import 'package:mister/features/finance/domain/models/money.dart';
import 'package:mister/features/finance/domain/money_calc.dart';

class FakeMoneyRepository implements MoneyRepository {
  FakeMoneyRepository() {
    _expenses = [
      Expense(
        id: 'exp-fake-1',
        teacherId: FakeDatabase.teacherId,
        expenseDate: '2026-11-03',
        category: 'أدوات',
        amount: 150,
        note: 'أقلام وسبورات',
        createdAt: DateTime.utc(2026, 11, 3),
      ),
      Expense(
        id: 'exp-fake-2',
        teacherId: FakeDatabase.teacherId,
        expenseDate: '2026-11-01',
        category: 'إيجار قاعات',
        amount: 2000,
        createdAt: DateTime.utc(2026, 11, 1),
      ),
    ];
    _recurring = [
      RecurringExpense(
        id: 'rec-fake-1',
        teacherId: FakeDatabase.teacherId,
        category: 'إيجار قاعات',
        amount: 2000,
        note: 'إيجار القاعة الشهري',
        createdAt: DateTime.utc(2026, 10, 1),
        updatedAt: DateTime.utc(2026, 10, 1),
      ),
    ];
    _closings = [
      DailyClosing(
        id: 'close-fake-1',
        teacherId: FakeDatabase.teacherId,
        closingDate: '2026-11-27',
        expectedCash: 400,
        expectedElectronic: 300,
        expensesTotal: 0,
        countedCash: 400,
        countedElectronic: 300,
        closedBy: FakeDatabase.teacherId,
        createdAt: DateTime.utc(2026, 11, 27, 21),
        updatedAt: DateTime.utc(2026, 11, 27, 21),
      ),
    ];
    _suppliers = [
      Supplier(
        id: 'sup-fake-1',
        teacherId: FakeDatabase.teacherId,
        name: 'مطبعة النور',
        phone: '01012345678',
        createdAt: DateTime.utc(2026, 11, 1),
      ),
    ];
    _purchases = [
      PurchaseListItem(
        id: 'pur-fake-1',
        teacherId: FakeDatabase.teacherId,
        supplierId: 'sup-fake-1',
        purchaseDate: '2026-11-10',
        supplierName: 'مطبعة النور',
        total: 1000,
        paid: 400,
        remaining: 600,
        createdAt: DateTime.utc(2026, 11, 10),
      ),
    ];
    _sales = [
      SaleListItem(
        id: 'sale-fake-1',
        teacherId: FakeDatabase.teacherId,
        buyerName: 'مشتري تجريبي',
        saleDate: '2026-11-12',
        amountPaid: 100,
        total: 250,
        paid: 100,
        remaining: 150,
        createdAt: DateTime.utc(2026, 11, 12),
      ),
    ];
  }

  late final List<Expense> _expenses;
  late final List<RecurringExpense> _recurring;
  late final List<DailyClosing> _closings;
  late final List<Supplier> _suppliers;
  late final List<PurchaseListItem> _purchases;
  late final List<SaleListItem> _sales;
  int _seq = 100;

  Future<void> _delay() =>
      Future<void>.delayed(const Duration(milliseconds: 250));

  String _nextId(String prefix) => '$prefix-fake-${_seq++}';

  @override
  Future<List<MonthlyProfit>> monthlyProfit(String teacherId) async {
    await _delay();
    return [
      MonthlyProfit(
        teacherId: teacherId,
        month: '2026-11-01',
        collected: 5000,
        expenses: 2150,
        centerShareAmount: 500,
        netProfit: 2350,
      ),
      MonthlyProfit(
        teacherId: teacherId,
        month: '2026-10-01',
        collected: 4200,
        expenses: 2000,
        centerShareAmount: 420,
        netProfit: 1780,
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
    String teacherId,
    String monthStart,
  ) async {
    await _delay();
    final start = monthStartOf(monthStart);
    final items =
        _expenses.where((e) => monthStartOf(e.expenseDate) == start).toList()
          ..sort((a, b) {
            final byDate = b.expenseDate.compareTo(a.expenseDate);
            if (byDate != 0) return byDate;
            return b.createdAt.compareTo(a.createdAt);
          });
    return items;
  }

  @override
  Future<Expense> createExpense(String teacherId, ExpenseInput input) async {
    await _delay();
    final expense = Expense(
      id: _nextId('exp'),
      teacherId: teacherId,
      expenseDate: input.expenseDate,
      category: input.category,
      amount: input.amount,
      note: input.note,
      createdAt: FakeDatabase.nowFn(),
    );
    _expenses.add(expense);
    return expense;
  }

  @override
  Future<Expense> updateExpense(
    String teacherId,
    String expenseId,
    ExpenseInput input,
  ) async {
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
    return List.of(_recurring);
  }

  @override
  Future<RecurringExpense> createRecurring(
    String teacherId,
    ExpenseInput input,
  ) async {
    await _delay();
    final now = FakeDatabase.nowFn();
    final item = RecurringExpense(
      id: _nextId('rec'),
      teacherId: teacherId,
      category: input.category,
      amount: input.amount,
      note: input.note,
      createdAt: now,
      updatedAt: now,
    );
    _recurring.add(item);
    return item;
  }

  @override
  Future<RecurringExpense> updateRecurring(
    String teacherId,
    String id,
    ExpenseInput input,
  ) async {
    await _delay();
    final index = _recurring.indexWhere((r) => r.id == id);
    final updated = RecurringExpense(
      id: id,
      teacherId: teacherId,
      category: input.category,
      amount: input.amount,
      note: input.note,
      createdAt: _recurring[index].createdAt,
      updatedAt: FakeDatabase.nowFn(),
    );
    _recurring[index] = updated;
    return updated;
  }

  @override
  Future<void> deleteRecurring(String teacherId, String id) async {
    await _delay();
    _recurring.removeWhere((r) => r.id == id);
  }

  @override
  Future<ApplyRecurringResult> applyRecurring(
    String teacherId,
    String monthStart,
  ) async {
    final start = monthStartOf(monthStart);
    final existing = await monthExpenses(teacherId, start);
    String key(String category, double amount, String? note) =>
        '$category|$amount|${(note ?? '').trim()}';
    final seen = {for (final e in existing) key(e.category, e.amount, e.note)};
    var created = 0;
    var skipped = 0;
    for (final t in _recurring) {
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
      total: _recurring.length,
    );
  }

  @override
  Future<DaySummary> daySummary(String teacherId, String date) async {
    await _delay();
    return DaySummary(
      date: date,
      cash: 200,
      electronic: 300,
      total: 500,
      paymentCount: 2,
      reversalCount: 0,
      byMethod: const {
        'cash': 200,
        'vodafone_cash': 300,
        'instapay': 0,
        'bank_transfer': 0,
      },
      expenses: 150,
      expensesCount: 1,
      net: 350,
      closing: await closing(teacherId, date),
    );
  }

  @override
  Future<DailyClosing?> closing(String teacherId, String date) async {
    await _delay();
    for (final c in _closings) {
      if (c.closingDate == date) return c;
    }
    return null;
  }

  @override
  Future<List<DailyClosing>> closings(String teacherId) async {
    await _delay();
    return List.of(_closings)
      ..sort((a, b) => b.closingDate.compareTo(a.closingDate));
  }

  @override
  Future<DailyClosing> saveClosing(
    String teacherId,
    DailyClosingInput input,
  ) async {
    await _delay();
    final now = FakeDatabase.nowFn();
    final index = _closings.indexWhere(
      (c) => c.closingDate == input.closingDate,
    );
    final saved = DailyClosing(
      id: index >= 0 ? _closings[index].id : _nextId('close'),
      teacherId: teacherId,
      closingDate: input.closingDate,
      expectedCash: 200,
      expectedElectronic: 300,
      expensesTotal: 150,
      countedCash: input.countedCash,
      countedElectronic: input.countedElectronic,
      note: input.note,
      closedBy: teacherId,
      createdAt: index >= 0 ? _closings[index].createdAt : now,
      updatedAt: now,
    );
    if (index >= 0) {
      _closings[index] = saved;
    } else {
      _closings.add(saved);
    }
    return saved;
  }

  @override
  Future<DailyAuditData> dailyAudit(String teacherId, String date) async {
    await _delay();
    final closingRow = await closing(teacherId, date);
    return DailyAuditData(
      date: date,
      closingExists: closingRow != null,
      cashboxDiffers: false,
      pendingProofs: 1,
      failedNotifications: 0,
    );
  }

  @override
  Future<List<Supplier>> suppliers(String teacherId) async {
    await _delay();
    return List.of(_suppliers)..sort((a, b) => a.name.compareTo(b.name));
  }

  @override
  Future<void> createSupplier(
    String teacherId, {
    required String name,
    String? phone,
    String? note,
  }) async {
    await _delay();
    _suppliers.add(
      Supplier(
        id: _nextId('sup'),
        teacherId: teacherId,
        name: name.trim(),
        phone: phone,
        note: note,
        createdAt: FakeDatabase.nowFn(),
      ),
    );
  }

  @override
  Future<void> updateSupplier(
    String supplierId, {
    required String name,
    String? phone,
    String? note,
  }) async {
    await _delay();
    final index = _suppliers.indexWhere((s) => s.id == supplierId);
    final old = _suppliers[index];
    _suppliers[index] = Supplier(
      id: old.id,
      teacherId: old.teacherId,
      name: name.trim(),
      phone: phone,
      note: note,
      createdAt: old.createdAt,
      updatedAt: FakeDatabase.nowFn(),
    );
  }

  @override
  Future<void> deleteSupplier(String supplierId) async {
    await _delay();
    _suppliers.removeWhere((s) => s.id == supplierId);
  }

  @override
  Future<List<PurchaseListItem>> purchases(String teacherId) async {
    await _delay();
    return List.of(_purchases);
  }

  @override
  Future<PurchaseDetail> purchaseDetail(String purchaseId) async {
    await _delay();
    final purchase = _purchases.firstWhere((p) => p.id == purchaseId);
    return PurchaseDetail(
      purchase: purchase,
      lines: const [
        LedgerLineRow(
          id: 'line-fake-1',
          description: 'ملزمة فيزياء',
          quantity: 50,
          unitPrice: 20,
        ),
      ],
      payments: const [
        PurchasePayment(
          id: 'pay-fake-1',
          amount: 400,
          method: 'cash',
          paidOn: '2026-11-15',
        ),
      ],
      total: purchase.total,
      paid: purchase.paid,
      remaining: purchase.remaining,
    );
  }

  @override
  Future<void> createPurchase(String teacherId, PurchaseInput input) async {
    await _delay();
    final total = linesTotal(input.lines);
    _purchases.insert(
      0,
      PurchaseListItem(
        id: _nextId('pur'),
        teacherId: teacherId,
        supplierId: input.supplierId,
        purchaseDate: input.purchaseDate,
        note: input.note,
        total: total,
        paid: 0,
        remaining: total,
        createdAt: FakeDatabase.nowFn(),
      ),
    );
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
    await _delay();
    final index = _purchases.indexWhere((p) => p.id == purchaseId);
    final old = _purchases[index];
    final paid = round2(old.paid + amount);
    _purchases[index] = PurchaseListItem(
      id: old.id,
      teacherId: old.teacherId,
      supplierId: old.supplierId,
      purchaseDate: old.purchaseDate,
      note: old.note,
      supplierName: old.supplierName,
      total: old.total,
      paid: paid,
      remaining: round2(old.total - paid),
      createdAt: old.createdAt,
    );
  }

  @override
  Future<void> deletePurchase(String teacherId, String purchaseId) async {
    await _delay();
    _purchases.removeWhere((p) => p.id == purchaseId);
  }

  @override
  Future<List<SaleListItem>> sales(String teacherId) async {
    await _delay();
    return List.of(_sales);
  }

  @override
  Future<List<LedgerLineRow>> saleLines(String saleId) async {
    await _delay();
    return const [
      LedgerLineRow(
        id: 'sline-fake-1',
        description: 'كتاب تدريبات',
        quantity: 1,
        unitPrice: 250,
      ),
    ];
  }

  @override
  Future<void> createSale(String teacherId, SaleInput input) async {
    await _delay();
    final total = linesTotal(input.lines);
    _sales.insert(
      0,
      SaleListItem(
        id: _nextId('sale'),
        teacherId: teacherId,
        studentId: input.studentId,
        buyerName: input.buyerName,
        saleDate: input.saleDate,
        amountPaid: input.amountPaid,
        note: input.note,
        total: total,
        paid: input.amountPaid,
        remaining: round2(total - input.amountPaid),
        createdAt: FakeDatabase.nowFn(),
      ),
    );
  }

  @override
  Future<void> updateSaleCollected(String saleId, double amountPaid) async {
    await _delay();
    final index = _sales.indexWhere((s) => s.id == saleId);
    final old = _sales[index];
    _sales[index] = SaleListItem(
      id: old.id,
      teacherId: old.teacherId,
      studentId: old.studentId,
      buyerName: old.buyerName,
      saleDate: old.saleDate,
      amountPaid: amountPaid,
      note: old.note,
      studentName: old.studentName,
      total: old.total,
      paid: amountPaid,
      remaining: round2(old.total - amountPaid),
      createdAt: old.createdAt,
    );
  }

  @override
  Future<void> deleteSale(String saleId) async {
    await _delay();
    _sales.removeWhere((s) => s.id == saleId);
  }

  @override
  Future<List<SupplierPayable>> supplierPayables(String teacherId) async {
    await _delay();
    return const [
      SupplierPayable(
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
    String teacherId,
  ) async {
    await _delay();
    return const [
      MonthlyCentreFinance(
        month: '2026-11-01',
        tuitionCollected: 5000,
        salesTotal: 250,
        salesCollected: 100,
        purchasesTotal: 1000,
        purchasesPaid: 400,
        expenses: 2150,
        netCash: 2550,
      ),
    ];
  }
}
