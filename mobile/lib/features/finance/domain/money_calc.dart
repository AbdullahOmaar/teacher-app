// حسابات المال النقية — مرآة حرفية لملفات الويب:
// `features/money/api.ts` (summaryOf/lastSixMonths) و
// `amountValidation.ts` و`cashboxApi.ts` (diffOf/diffState) و
// `ledgerCalc.ts` و`dailyAudit.ts` (summarizeDailyAudit).
// كلها دوال صافية بلا شبكة — تُختبر وحدويًا وتُعاد في الواجهة كما هي.
import 'package:mister/core/phone/egyptian_phone.dart';
import 'package:mister/features/finance/domain/models/money.dart';

/// فئات المصروفات المخزّنة — قيد CHECK في المخطط حرفيًا
/// (0001_init: expenses/recurring_expenses.category): القيمة
/// المخزّنة عربية دائمًا، والعرض مترجم بمفاتيح `money_expense_cat_*`.
const List<String> expenseCategories = [
  'إيجار قاعات',
  'طباعة وتصوير',
  'رواتب مساعدين',
  'أدوات',
  'أخرى',
];

/// ملخص شهر واحد من صفوف view ‏monthly_profit — غياب الصف يعني
/// شهرًا بلا حركة مالية (أصفار صادقة). مرآة `summaryOf`.
MonthlyProfit summaryOf(List<MonthlyProfit> rows, String monthStart) {
  for (final row in rows) {
    if (row.month == monthStart) return row;
  }
  return MonthlyProfit(
    teacherId: rows.isEmpty ? '' : rows.first.teacherId,
    month: monthStart,
    collected: 0,
    expenses: 0,
    centerShareAmount: 0,
    netProfit: 0,
  );
}

/// آخر 6 شهور تقويمية منتهية بشهر المرساة (شاملًا)، من الأقدم
/// للأحدث — مرآة `lastSixMonths`.
List<MonthlyProfit> lastSixMonths(
  List<MonthlyProfit> rows,
  String anchorMonthStart,
) {
  final parts = anchorMonthStart.split('-');
  final year = int.parse(parts[0]);
  final month = int.parse(parts[1]);
  final out = <MonthlyProfit>[];
  for (var back = 5; back >= 0; back--) {
    final d = DateTime(year, month - back, 1);
    final start = '${d.year}-${d.month.toString().padLeft(2, '0')}-01';
    out.add(summaryOf(rows, start));
  }
  return out;
}

/// أول يوم في شهر تاريخ 'YYYY-MM-DD' — مرآة `monthStartStr`.
String monthStartOf(String dateStr) => '${dateStr.substring(0, 7)}-01';

/// تاريخ 'YYYY-MM-DD' من DateTime محلي — مرآة `toDateStr`.
String dateStrOf(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// إزاحة أيام على تاريخ 'YYYY-MM-DD' — مرآة `addDaysStr`.
String addDaysStr(String dateStr, int n) {
  final parts = dateStr.split('-').map(int.parse).toList();
  return dateStrOf(DateTime(parts[0], parts[1], parts[2] + n));
}

// ---------------------------------------------------------------------------
// تحقق المبالغ المشترك (MR-D86/D87/D89 — amountValidation.ts حرفيًا):
// كل مبلغ يمر من هنا قبل أي حفظ، وكل حالة غير صالحة لها سبب مصمم —
// لا رفض صامت ولا حفظ لقيمة متحوّلة بصمت. الأرقام العربية تُطبَّع
// أولًا، والتحليل الصارم يرفض «12ab» بدل قصّها إلى 12.
// ---------------------------------------------------------------------------

/// سقف أعمدة المال في المخطط — numeric(12,2).
const double maxMoneyAmount = 9999999999.99;

enum AmountErrorKind { required, invalid, notPositive, negative, tooLarge }

/// يفحص نص مبلغ خام ويعيد نوع الخطأ أو null عند السلامة.
/// [allowZero] لمبالغ «المعدود» في الإغلاق اليومي (الصفر عدّ حقيقي).
AmountErrorKind? amountError(String raw, {bool allowZero = false}) {
  final s = toLatinDigits(raw).trim();
  if (s.isEmpty) return AmountErrorKind.required;
  final n = double.tryParse(s);
  if (n == null || !n.isFinite) return AmountErrorKind.invalid;
  if (allowZero) {
    if (n < 0) return AmountErrorKind.negative;
  } else if (n <= 0) {
    return AmountErrorKind.notPositive;
  }
  if (n > maxMoneyAmount) return AmountErrorKind.tooLarge;
  return null;
}

/// القيمة الرقمية لمبلغ خام أو null — تُستخدم بعد ثبوت السلامة.
double? parseAmount(String raw) {
  final s = toLatinDigits(raw).trim();
  if (s.isEmpty) return null;
  final n = double.tryParse(s);
  return (n != null && n.isFinite) ? n : null;
}

// ---------------------------------------------------------------------------
// فروق الإغلاق — مشتقة دائمًا من (معدود − متوقع)، لا تُخزّن أبدًا
// (cashboxApi.diffOf/diffState حرفيًا).
// ---------------------------------------------------------------------------

class ClosingDiff {
  const ClosingDiff({
    required this.cash,
    required this.electronic,
    required this.total,
  });

  final double cash;
  final double electronic;
  final double total;
}

ClosingDiff diffOf({
  required double countedCash,
  required double countedElectronic,
  required double expectedCash,
  required double expectedElectronic,
}) {
  final cash = countedCash - expectedCash;
  final electronic = countedElectronic - expectedElectronic;
  return ClosingDiff(
    cash: cash,
    electronic: electronic,
    total: cash + electronic,
  );
}

enum DiffState { match, surplus, shortage }

/// حالة فرق: مطابق عند صفر فعلي (بتسامح كسور النقود).
DiffState diffState(double diff) {
  if (diff.abs() < 0.005) return DiffState.match;
  return diff > 0 ? DiffState.surplus : DiffState.shortage;
}

// ---------------------------------------------------------------------------
// حسابات دفتر السنتر النقية (ledgerCalc.ts حرفيًا): الإجمالي = مجموع
// البنود، والباقي = الإجمالي − المدفوع، تقريب لخانتين عند كل خطوة.
// ---------------------------------------------------------------------------

double round2(double n) => (n * 100).round() / 100;

double lineTotal(LedgerLine line) => round2(line.quantity * line.unitPrice);

double linesTotal(List<LedgerLine> lines) =>
    round2(lines.fold(0.0, (sum, l) => sum + lineTotal(l)));

enum BalanceStatus { paid, partial, unpaid, overpaid }

class LedgerBalance {
  const LedgerBalance({
    required this.total,
    required this.paid,
    required this.remaining,
    required this.status,
  });

  final double total;
  final double paid;
  final double remaining;
  final BalanceStatus status;
}

LedgerBalance balanceOf(double total, double paid) {
  final t = round2(total);
  final p = round2(paid);
  final remaining = round2(t - p);
  final status = remaining < 0
      ? BalanceStatus.overpaid
      : remaining == 0
      ? BalanceStatus.paid
      : p > 0
      ? BalanceStatus.partial
      : BalanceStatus.unpaid;
  return LedgerBalance(total: t, paid: p, remaining: remaining, status: status);
}

enum LinesErrorKind { empty, description, quantity, price, priceRequired }

/// تحقق بنود الإدخال — MR-D88: سعر وحدة صفر مرفوض بـ«سعر الوحدة
/// مطلوب» (كان يتسجل بإجمالي صفر ويظهر «مسدّدة»).
LinesErrorKind? linesError(List<LedgerLine> lines) {
  if (lines.isEmpty) return LinesErrorKind.empty;
  for (final l in lines) {
    if (l.description.trim().isEmpty) return LinesErrorKind.description;
    if (!(l.quantity > 0)) return LinesErrorKind.quantity;
    if (l.unitPrice == 0) return LinesErrorKind.priceRequired;
    if (!(l.unitPrice >= 0)) return LinesErrorKind.price;
  }
  return null;
}

enum SalePaymentErrorKind { negative, exceeds }

/// المحصّل من عملية بيع لا يتجاوز إجماليها ولا يقل عن صفر.
SalePaymentErrorKind? salePaymentError(double total, double amountPaid) {
  if (!(amountPaid >= 0)) return SalePaymentErrorKind.negative;
  if (round2(amountPaid) > round2(total)) return SalePaymentErrorKind.exceeds;
  return null;
}

// أعمار المستحقات: حتى 30 / 31–60 / 61–90 / أكثر من 90 يومًا.
enum AgingBucket { d0_30, d31_60, d61_90, over90 }

int daysBetween(String fromDate, String toDate) {
  final a = DateTime.tryParse('${fromDate}T00:00:00Z');
  final b = DateTime.tryParse('${toDate}T00:00:00Z');
  if (a == null || b == null) return 0;
  return (b.difference(a).inMilliseconds / 86400000).round();
}

AgingBucket agingBucket(String purchaseDate, String today) {
  final d = daysBetween(purchaseDate, today);
  if (d <= 30) return AgingBucket.d0_30;
  if (d <= 60) return AgingBucket.d31_60;
  if (d <= 90) return AgingBucket.d61_90;
  return AgingBucket.over90;
}

/// تلخيص الباقي المستحق حسب فئة العمر — المسددة بالكامل لا تدخل.
Map<AgingBucket, double> summarizePayables(
  List<({String purchaseDate, double remaining})> entries,
  String today,
) {
  final out = {for (final b in AgingBucket.values) b: 0.0};
  for (final e in entries) {
    if (!(e.remaining > 0)) continue;
    final bucket = agingBucket(e.purchaseDate, today);
    out[bucket] = round2(out[bucket]! + e.remaining);
  }
  return out;
}

// ---------------------------------------------------------------------------
// تدقيق اليوم (dailyAudit.ts حرفيًا): أربع نقاط، تقرير من سطر واحد.
// الفحص قراءة فقط — لا إغلاق ولا اعتماد ولا إعادة إرسال.
// ---------------------------------------------------------------------------

enum DailyAuditIssue {
  dayOpen,
  cashboxDiff,
  pendingProofs,
  failedNotifications,
}

class DailyAuditData {
  const DailyAuditData({
    required this.date,
    required this.closingExists,
    required this.cashboxDiffers,
    required this.pendingProofs,
    required this.failedNotifications,
  });

  final String date;
  final bool closingExists;
  final bool cashboxDiffers;
  final int pendingProofs;
  final int failedNotifications;
}

/// القضايا المفتوحة بترتيب عرض ثابت — دالة نقية.
List<DailyAuditIssue> summarizeDailyAudit(DailyAuditData input) {
  final issues = <DailyAuditIssue>[];
  if (!input.closingExists) {
    issues.add(DailyAuditIssue.dayOpen);
  } else if (input.cashboxDiffers) {
    issues.add(DailyAuditIssue.cashboxDiff);
  }
  if (input.pendingProofs > 0) issues.add(DailyAuditIssue.pendingProofs);
  if (input.failedNotifications > 0) {
    issues.add(DailyAuditIssue.failedNotifications);
  }
  return issues;
}
