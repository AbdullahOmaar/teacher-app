// المنطق النقي لتوليد الفواتير — عقود F2-T1 v2.0 (§8-1)، منقول حرفيًا
// من src/features/invoices/apiGenerate.ts (baseChargeFor /
// clampedDiscount / calendarSessionsInMonth). دالة نقية: تُختبر بلا
// قاعدة بيانات؛ المدخلات المحسوبة من الجداول تُمرَّر جاهزة.
// الوصف يُرجَع كمفتاح ARB + وسيطات (لا نص مترجم هنا) — الواجهة تترجمه.
import 'package:mister/features/groups/domain/models/group.dart';

class BaseChargeInput {
  const BaseChargeInput({
    required this.billingType,
    required this.price,
    required this.ym,
    required this.prepaidQty,
    required this.attendedCount,
  });

  final BillingType billingType;

  /// السعر الفعّال: السعر الخاص في التسجيل وإلا سعر المجموعة.
  final double price;

  /// صيغة الفترة 'YYYY-MM' — تدخل في نصوص البنود.
  final String ym;

  /// كمية «مدفوعة مسبقاً» بعد حلّها (تسجيل ← حصص الشهر ← بديل تقويمي).
  final int prepaidQty;

  /// عدد مرات الحضور الفعلي (p/l/m) — لنظام per_session_attended.
  final int attendedCount;
}

class BaseCharge {
  const BaseCharge({
    required this.amount,
    required this.descKey,
    required this.descArgs,
  });

  final double amount;
  final String descKey;
  final Map<String, Object> descArgs;
}

/// البند الأساسي لفاتورة (طالب × مجموعة × شهر) بحسب نظام فوترة المجموعة —
/// جدول الأنظمة §2.3 في المرجع.
BaseCharge baseChargeFor(BaseChargeInput input) {
  switch (input.billingType) {
    case BillingType.monthlyFixed:
      return BaseCharge(
        amount: input.price,
        descKey: 'invoices_api_charge_monthly',
        descArgs: {'ym': input.ym},
      );
    case BillingType.weeklyPackage:
      return BaseCharge(
        amount: 4 * input.price,
        descKey: 'invoices_api_charge_weekly',
        descArgs: {'ym': input.ym},
      );
    case BillingType.perSessionPrepaid:
      return BaseCharge(
        amount: input.prepaidQty * input.price,
        descKey: 'invoices_api_charge_prepaid',
        descArgs: {'qty': input.prepaidQty},
      );
    case BillingType.perSessionAttended:
      return BaseCharge(
        amount: input.attendedCount * input.price,
        descKey: 'invoices_api_charge_attended',
        descArgs: {'count': input.attendedCount},
      );
  }
}

/// مبلغ الخصم الفعلي: لا يتجاوز قيمة البند الأساسي أبدًا ولا ينزل تحت صفر.
double clampedDiscount(double discount, double baseAmount) {
  final clampedBase = baseAmount < 0 ? 0.0 : baseAmount;
  return discount < clampedBase ? discount : clampedBase;
}

/// عدد أيام الشهر المطابقة لأيام جدول المجموعة (بديل عند غياب صفوف الحصص).
/// أيام الأسبوع: 0 = الأحد … 6 = السبت (مطابق Date.getDay في الويب).
int calendarSessionsInMonth(List<int> days, String periodMonth) {
  final parts = periodMonth.split('-');
  final year = int.parse(parts[0]);
  final month = int.parse(parts[1]);
  final daysInMonth = DateTime(year, month + 1, 0).day;
  var count = 0;
  for (var d = 1; d <= daysInMonth; d++) {
    // DateTime.weekday: 1 = الاثنين … 7 = الأحد؛ نحوّل لصيغة getDay.
    final weekday = DateTime(year, month, d).weekday % 7;
    if (days.contains(weekday)) count += 1;
  }
  return count;
}

/// خطأ خصم الإصدار (MR-D43): سالب مرفوض صراحة، وأكبر من البند
/// الأساسي مرفوض قبل أي كتابة — لا قصّ صامت أبدًا. يعيد مفتاح ARB.
String? discountInputError(double discount, [double? baseAmount]) {
  if (discount < 0) return 'invoices_api_error_discount_negative';
  if (baseAmount != null && discount > baseAmount) {
    return 'invoices_api_error_discount_exceeds_total';
  }
  return null;
}

/// قراءة حقل الخصم (MR-D110): الفراغ = بلا خصم، والأرقام العربية
/// تُطبَّع، وغير الرقمي خطأ صريح بمفتاح ARB لا صفر صامت.
({double value, String? errorKey}) parseDiscountInput(String raw) {
  final text = normalizeArabicDigits(raw).trim();
  if (text.isEmpty) return (value: 0, errorKey: null);
  final value = double.tryParse(text);
  if (value == null || !value.isFinite) {
    return (value: 0, errorKey: 'invoices_api_error_discount_invalid');
  }
  return (value: value, errorKey: null);
}

/// تطبيع الأرقام العربية (٠-٩ و۰-۹) والفاصلة العشرية العربية.
String normalizeArabicDigits(String raw) {
  const arabicIndic = '٠١٢٣٤٥٦٧٨٩';
  const eastern = '۰۱۲۳۴۵۶۷۸۹';
  final buf = StringBuffer();
  for (final ch in raw.split('')) {
    final i = arabicIndic.indexOf(ch);
    final j = eastern.indexOf(ch);
    if (i >= 0) {
      buf.write(i);
    } else if (j >= 0) {
      buf.write(j);
    } else if (ch == '٫' || ch == ',') {
      buf.write('.');
    } else {
      buf.write(ch);
    }
  }
  return buf.toString();
}
