// واجهة الفلوس — عقود F2-T1 v2.0 (§8-1) موسّعة بمطابقة الويب
// (شاشات المال الأربع): تنفذها MoneyRepositoryImpl (Supabase) و
// FakeMoneyRepository. الملخصات من الـviews والحساب الحي —
// لا حساب رصيد في العميل. المالية للمالك فقط (RLS + بوابة واجهة).
import 'package:mister/features/finance/domain/models/money.dart';
import 'package:mister/features/finance/domain/money_calc.dart';

class ApplyRecurringResult {
  const ApplyRecurringResult({
    required this.created,
    required this.skipped,
    this.total = 0,
  });

  final int created;
  final int skipped;
  final int total;
}

abstract class MoneyRepository {
  Future<List<MonthlyProfit>> monthlyProfit(String teacherId);
  Future<double> centerSharePercent(String teacherId);

  Future<List<Expense>> monthExpenses(String teacherId, String monthStart);
  Future<Expense> createExpense(String teacherId, ExpenseInput input);
  Future<Expense> updateExpense(
    String teacherId,
    String expenseId,
    ExpenseInput input,
  );
  Future<void> deleteExpense(String teacherId, String expenseId);

  Future<List<RecurringExpense>> recurring(String teacherId);
  Future<RecurringExpense> createRecurring(
    String teacherId,
    ExpenseInput input,
  );
  Future<RecurringExpense> updateRecurring(
    String teacherId,
    String id,
    ExpenseInput input,
  );
  Future<void> deleteRecurring(String teacherId, String id);

  /// تطبيق المصروفات المتكررة على شهر: ينشئ مصروفًا لكل قالب غير
  /// مطبَّق بعد على الشهر (مفتاح الازدواج: شهر+فئة+مبلغ+ملحوظة —
  /// مرآة الويب)؛ يعيد المنشأة والمتخطاة.
  Future<ApplyRecurringResult> applyRecurring(
    String teacherId,
    String monthStart,
  );

  /// ملخص يوم محسوب حيًا من payments + expenses (cashboxApi).
  Future<DaySummary> daySummary(String teacherId, String date);
  Future<DailyClosing?> closing(String teacherId, String date);

  /// سجل الإغلاقات المحفوظة — الأحدث أولًا (حد 60 كما الويب).
  Future<List<DailyClosing>> closings(String teacherId);

  /// حفظ إغلاق يوم: upsert على (teacher, date) — أول حفظ ينشئ،
  /// وإعادة الفتح تحدّث نفس الصف + حدث نشاط cashbox_closed.
  Future<DailyClosing> saveClosing(String teacherId, DailyClosingInput input);

  /// تدقيق اليوم: فحص قرائي من أربع نقاط (dailyAudit.ts).
  Future<DailyAuditData> dailyAudit(String teacherId, String date);

  Future<List<Supplier>> suppliers(String teacherId);
  Future<void> createSupplier(
    String teacherId, {
    required String name,
    String? phone,
    String? note,
  });
  Future<void> updateSupplier(
    String supplierId, {
    required String name,
    String? phone,
    String? note,
  });
  Future<void> deleteSupplier(String supplierId);

  Future<List<PurchaseListItem>> purchases(String teacherId);
  Future<PurchaseDetail> purchaseDetail(String purchaseId);

  /// مشتراة جديدة: إنشاء ذرّي (رأس + بنود) عبر RPC ‏create_purchase.
  Future<void> createPurchase(String teacherId, PurchaseInput input);

  /// دفعة مورّد: تُدخل ولا تُعدَّل/تُحذف — التصحيح بقيد سالب.
  Future<void> recordPurchasePayment(
    String teacherId,
    String purchaseId, {
    required double amount,
    required String method,
    required String paidOn,
    String? note,
  });
  Future<void> deletePurchase(String teacherId, String purchaseId);

  Future<List<SaleListItem>> sales(String teacherId);
  Future<List<LedgerLineRow>> saleLines(String saleId);

  /// عملية بيع جديدة: إنشاء ذرّي عبر RPC ‏create_sale.
  Future<void> createSale(String teacherId, SaleInput input);

  /// تحصيل دفعة لاحقة من بيع آجل: تحديث amount_paid بالإجمالي الجديد.
  Future<void> updateSaleCollected(String saleId, double amountPaid);
  Future<void> deleteSale(String saleId);

  Future<List<SupplierPayable>> supplierPayables(String teacherId);
  Future<List<MonthlyCentreFinance>> monthlyCentreFinance(String teacherId);
}
