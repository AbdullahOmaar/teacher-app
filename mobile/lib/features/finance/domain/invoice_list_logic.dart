// منطق قائمة الفواتير النقي — مرآة apiHelpers.ts في الويب حرفيًا:
// فلتر شهر/حالة/بحث، دفع جماعي، وتجميع غير المسدد لكل طالب.
import 'package:mister/features/finance/domain/models/invoice.dart';

/// قيمة فلتر الشهر «كل الشهور» — لا قيد على الفترة.
const String invoiceMonthAll = 'all';

enum InvoiceStatusFilter { all, due, partial, paid, voided }

/// الشهور المميزة في البيانات — الأحدث أولاً.
List<String> invoiceMonthOptions(List<InvoiceListItem> invoices) {
  final months = {for (final i in invoices) i.periodMonth}.toList()
    ..sort((a, b) => b.compareTo(a));
  return months;
}

/// القيمة الفعّالة لفلتر الشهر: اختيار صريح يُحترم ما دام موجودًا؛
/// وبلا اختيار فالشهر الحالي إن وُجد في البيانات وإلا «كل الشهور».
String resolveInvoiceMonthFilter(
  String? choice,
  List<String> months,
  String currentMonth,
) {
  if (choice == invoiceMonthAll) return invoiceMonthAll;
  if (choice != null && months.contains(choice)) return choice;
  return months.contains(currentMonth) ? currentMonth : invoiceMonthAll;
}

/// فلترة المعروض: شهر ∩ حالة ∩ بحث (اسم طالب/شهر YYYY-MM/اسم شهر).
/// [periodLabelOf] تسمية الفترة بلغة الواجهة لبحث اسم الشهر.
List<InvoiceListItem> filterInvoiceList(
  List<InvoiceListItem> invoices, {
  required String month,
  required InvoiceStatusFilter status,
  required String query,
  required String Function(String periodMonth) periodLabelOf,
}) {
  final q = query.trim().toLowerCase();
  return invoices.where((inv) {
    if (month != invoiceMonthAll && inv.periodMonth != month) return false;
    if (status == InvoiceStatusFilter.due && !(inv.balance > 0)) return false;
    if (status == InvoiceStatusFilter.partial &&
        !(inv.paid > 0 && inv.balance > 0)) {
      return false;
    }
    // المسددة تستثني الملغاة — رصيدها صفر في الـview لكنها ليست مسددة.
    if (status == InvoiceStatusFilter.paid &&
        !(inv.balance <= 0 && !inv.isVoided)) {
      return false;
    }
    if (status == InvoiceStatusFilter.voided && !inv.isVoided) return false;
    if (q.isEmpty) return true;
    return inv.studentName.toLowerCase().contains(q) ||
        inv.periodMonth.substring(0, 7).contains(q) ||
        periodLabelOf(inv.periodMonth).contains(q);
  }).toList();
}

/// القابلة للدفع/التحديد: رصيد متبقٍّ موجب.
List<InvoiceListItem> payableInvoices(List<InvoiceListItem> invoices) =>
    invoices.where((inv) => inv.balance > 0).toList();

/// «تحديد الكل»: يضيف القابل للدفع من المرئي إلى التحديد القائم.
Set<String> addVisiblePayableToSelection(
  Set<String> current,
  List<InvoiceListItem> visible,
) =>
    {...current, for (final inv in payableInvoices(visible)) inv.invoiceId};

/// عدّاد شريط التحديد وإجمالي المتبقي — الحساب بالقرش.
({int count, double total}) selectionTotals(
  List<InvoiceListItem> invoices,
  Set<String> selectedIds,
) {
  var count = 0;
  var piasters = 0;
  for (final inv in invoices) {
    if (!selectedIds.contains(inv.invoiceId)) continue;
    count += 1;
    piasters += (inv.balance * 100).round();
  }
  return (count: count, total: piasters / 100);
}

enum BulkPayItemStatus { paid, skipped, failed }

class BulkPayItemResult {
  const BulkPayItemResult({
    required this.invoiceId,
    required this.status,
    required this.amount,
    this.receiptNo,
    this.reason,
  });

  final String invoiceId;
  final BulkPayItemStatus status;
  final double amount;
  final String? receiptNo;

  /// مفتاح ARB لسبب الفشل (لا نص خام أبدًا).
  final String? reason;
}

class BulkPaySummary {
  const BulkPaySummary({
    required this.results,
    required this.paidCount,
    required this.paidTotal,
    required this.skippedCount,
    required this.failedCount,
  });

  final List<BulkPayItemResult> results;
  final int paidCount;
  final double paidTotal;
  final int skippedCount;
  final int failedCount;
}

/// تنفيذ الدفع الجماعي متسلسلًا عبر مسار الدفع الفردي نفسه: رصيد كل
/// فاتورة يُعاد قراءته لحظة تنفيذها، صفر/غائب = تخطٍّ مُبلَّغ، وفشل
/// أي فاتورة لا يوقف الباقي — لا ذرّية مدّعاة أبدًا.
Future<BulkPaySummary> runBulkPayments(
  List<String> invoiceIds, {
  required Future<double?> Function(String invoiceId) fetchBalance,
  required Future<String?> Function(String invoiceId, double amount) pay,
  required String Function(Object error) reasonKeyOf,
}) async {
  final results = <BulkPayItemResult>[];
  var paidPiasters = 0;
  for (final invoiceId in invoiceIds) {
    double? balance;
    try {
      balance = await fetchBalance(invoiceId);
    } catch (e) {
      results.add(BulkPayItemResult(
        invoiceId: invoiceId,
        status: BulkPayItemStatus.failed,
        amount: 0,
        reason: reasonKeyOf(e),
      ),);
      continue;
    }
    if (balance == null || !(balance > 0)) {
      results.add(BulkPayItemResult(
        invoiceId: invoiceId,
        status: BulkPayItemStatus.skipped,
        amount: 0,
      ),);
      continue;
    }
    final amount = (balance * 100).round() / 100;
    try {
      final receiptNo = await pay(invoiceId, amount);
      paidPiasters += (amount * 100).round();
      results.add(BulkPayItemResult(
        invoiceId: invoiceId,
        status: BulkPayItemStatus.paid,
        amount: amount,
        receiptNo: receiptNo,
      ),);
    } catch (e) {
      results.add(BulkPayItemResult(
        invoiceId: invoiceId,
        status: BulkPayItemStatus.failed,
        amount: 0,
        reason: reasonKeyOf(e),
      ),);
    }
  }
  return BulkPaySummary(
    results: results,
    paidCount:
        results.where((r) => r.status == BulkPayItemStatus.paid).length,
    paidTotal: paidPiasters / 100,
    skippedCount:
        results.where((r) => r.status == BulkPayItemStatus.skipped).length,
    failedCount:
        results.where((r) => r.status == BulkPayItemStatus.failed).length,
  );
}

/// «غير مسدد» — التعريف الوحيد المعتمد: رصيد متبقٍّ أكبر من صفر.
bool isUnpaid(InvoiceBalance invoice) => invoice.balance > 0;

class UnpaidStudentRow {
  const UnpaidStudentRow({
    required this.studentId,
    required this.name,
    required this.total,
  });

  final String studentId;
  final String name;
  final double total;
}

class UnpaidStudentSummary {
  const UnpaidStudentSummary({
    required this.rows,
    required this.total,
    required this.count,
  });

  final List<UnpaidStudentRow> rows;
  final double total;
  final int count;
}

/// تجميع غير المسدد لكل طالب منقسمًا عند الشهر الحالي: «متأخر» فترة
/// أقدم، و«مستحق حالي» فترة الشهر الحالي أو أحدث — مرآة الويب حرفيًا.
({UnpaidStudentSummary overdue, UnpaidStudentSummary currentDue})
    summarizeUnpaidByStudent(
  List<InvoiceListItem> invoices,
  String currentMonth,
) {
  UnpaidStudentSummary aggregate(List<InvoiceListItem> list) {
    final byStudent = <String, ({String name, double total})>{};
    for (final inv in list) {
      final cur = byStudent[inv.studentId];
      byStudent[inv.studentId] = (
        name: cur?.name ?? inv.studentName,
        total: (cur?.total ?? 0) + inv.balance,
      );
    }
    final rows = [
      for (final e in byStudent.entries)
        UnpaidStudentRow(studentId: e.key, name: e.value.name, total: e.value.total),
    ]..sort((a, b) => b.total.compareTo(a.total));
    return UnpaidStudentSummary(
      rows: rows,
      total: rows.fold(0.0, (s, r) => s + r.total),
      count: rows.length,
    );
  }

  final unpaid = invoices.where(isUnpaid).toList();
  return (
    overdue:
        aggregate(unpaid.where((i) => i.periodMonth.compareTo(currentMonth) < 0).toList()),
    currentDue:
        aggregate(unpaid.where((i) => i.periodMonth.compareTo(currentMonth) >= 0).toList()),
  );
}
