// حسابات دفتر السنتر النقية — مرآة `src/features/money/ledgerCalc.ts`
// حرفيًا (مشتريات/مبيعات — مهاجرة 0051). الأرصدة المعروضة مطابقة
// لتعريف Views القاعدة (purchase_balances / sale_balances): الإجمالي
// مجموع البنود، والباقي = الإجمالي − المدفوع. التقريب لخانتين عند كل
// خطوة حتى لا تنحرف الكسور العائمة عن حساب numeric في القاعدة.
import 'package:mister/features/finance/domain/models/money.dart';

double round2(num n) => ((n + 2.220446049250313e-16) * 100).round() / 100;

double lineTotal(LedgerLine line) => round2(line.quantity * line.unitPrice);

double linesTotal(List<LedgerLine> lines) =>
    round2(lines.fold<double>(0, (sum, l) => sum + lineTotal(l)));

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

LedgerBalance balanceOf(num total, num paid) {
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

/// تحقق بنود الإدخال — مفتاح خطأ أو null عند السلامة (مرآة linesError).
/// MR-D88: سعر وحدة صفر مرفوض بـ«سعر الوحدة مطلوب».
String? linesError(List<LedgerLine> lines) {
  if (lines.isEmpty) return 'empty';
  for (final l in lines) {
    if (l.description.trim().isEmpty) return 'description';
    if (!(l.quantity > 0)) return 'quantity';
    if (l.unitPrice == 0) return 'priceRequired';
    if (!(l.unitPrice >= 0)) return 'price';
  }
  return null;
}

/// المحصّل من عملية بيع لا يتجاوز إجماليها ولا يقل عن صفر.
String? salePaymentError(num total, num amountPaid) {
  if (!(amountPaid >= 0)) return 'negative';
  if (round2(amountPaid) > round2(total)) return 'exceeds';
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

// فروق إغلاق الخزنة — مرآة diffOf/diffState في cashboxApi.ts:
// مشتقة دائمًا من (معدود − متوقع)، لا تُخزَّن أبدًا.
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

ClosingDiff diffOf(DailyClosing c) {
  final cash = (c.countedCash ?? 0) - c.expectedCash;
  final electronic = (c.countedElectronic ?? 0) - c.expectedElectronic;
  return ClosingDiff(cash: cash, electronic: electronic, total: cash + electronic);
}

enum DiffState { match, surplus, shortage }

/// مطابق عند صفر فعلي (بتسامح كسور النقود)، زيادة موجب، عجز سالب.
DiffState diffState(double diff) {
  if (diff.abs() < 0.005) return DiffState.match;
  return diff > 0 ? DiffState.surplus : DiffState.shortage;
}
