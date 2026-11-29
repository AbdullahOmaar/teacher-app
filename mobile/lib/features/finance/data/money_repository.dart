// واجهة الفلوس — عقود F2-T1 v2.0 (§8-1). تنفذها MoneyRepositoryImpl
// (Supabase) و FakeMoneyRepository. الملخصات من الـviews والحساب
// الحي — لا حساب رصيد في العميل.
import 'package:mister/features/finance/domain/models/money.dart';

class ApplyRecurringResult {
  const ApplyRecurringResult({required this.created, required this.skipped});

  final int created;
  final int skipped;
}

abstract class MoneyRepository {
  Future<List<MonthlyProfit>> monthlyProfit(String teacherId);
  Future<double> centerSharePercent(String teacherId);

  Future<List<Expense>> monthExpenses(String teacherId, String monthStart);
  Future<Expense> createExpense(String teacherId, ExpenseInput input);
  Future<Expense> updateExpense(
      String teacherId, String expenseId, ExpenseInput input,);
  Future<void> deleteExpense(String teacherId, String expenseId);

  Future<List<RecurringExpense>> recurring(String teacherId);
  Future<RecurringExpense> createRecurring(
      String teacherId, ExpenseInput input,);
  Future<RecurringExpense> updateRecurring(
      String teacherId, String id, ExpenseInput input,);
  Future<void> deleteRecurring(String teacherId, String id);

  /// تطبيق المصروفات المتكررة على شهر: ينشئ مصروفًا لكل قالب غير
  /// مطبَّق بعد على الشهر؛ يعيد المنشأة والمتخطاة.
  Future<ApplyRecurringResult> applyRecurring(
      String teacherId, String monthStart,);

  /// ملخص يوم محسوب حيًا من payments + expenses (cashboxApi).
  Future<DaySummary> daySummary(String teacherId, String date);
  Future<DailyClosing?> closing(String teacherId, String date);

  /// حفظ إغلاق يوم: upsert على (teacher, date) — أول حفظ ينشئ،
  /// وإعادة الفتح تحدّث نفس الصف.
  Future<DailyClosing> saveClosing(
      String teacherId, DailyClosingInput input,);

  Future<List<Supplier>> suppliers(String teacherId);
  Future<List<PurchaseListItem>> purchases(String teacherId);

  /// مشتراة جديدة: إنشاء ذرّي (رأس + بنود) عبر RPC ‏create_purchase.
  Future<void> createPurchase(String teacherId, PurchaseInput input);

  /// دفعة مورّد: تُدخل ولا تُعدَّل/تُحذف — التصحيح بقيد سالب.
  Future<void> recordPurchasePayment(String teacherId, String purchaseId,
      {required double amount,
      required String method,
      required String paidOn,
      String? note,});
  Future<void> deletePurchase(String teacherId, String purchaseId);
}
