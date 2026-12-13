import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/l10n/app_localizations.dart';

/// تنسيقات عرض موحدة — الأرقام لاتينية (0-9) بقرار موثّق في الويب
/// (`src/i18n/format.ts`: ‏ar-EG-u-nu-latn) فلا تُبدَّل هنا.

/// "16:00:00" → "4:00 م" (12 ساعة + علامة ص/م، أرقام لاتينية).
String formatTimeOfDay(String hhmmss) {
  final parts = hhmmss.split(':');
  var hour = int.parse(parts[0]);
  final minute = parts.length > 1 ? parts[1] : '00';
  final suffix = hour >= 12 ? 'م' : 'ص';
  hour = hour % 12;
  if (hour == 0) hour = 12;
  return '$hour:$minute $suffix';
}

/// اسم اليوم الكامل من مفاتيح `format_day_*` — كما في `DAY_NAMES`
/// في الويب (`src/lib/format.ts`)؛ يختلف عن `weekdayName` (الصيغة
/// القصيرة `schedule_weekday_*` لشبكة الجدول).
String weekdayFullName(AppLocalizations l10n, int jsDay) => switch (jsDay) {
      0 => l10n.format_day_sunday,
      1 => l10n.format_day_monday,
      2 => l10n.format_day_tuesday,
      3 => l10n.format_day_wednesday,
      4 => l10n.format_day_thursday,
      5 => l10n.format_day_friday,
      _ => l10n.format_day_saturday,
    };

/// اسم الشهر من مفاتيح `format_month_*`.
String monthName(AppLocalizations l10n, int month) => switch (month) {
      1 => l10n.format_month_january,
      2 => l10n.format_month_february,
      3 => l10n.format_month_march,
      4 => l10n.format_month_april,
      5 => l10n.format_month_may,
      6 => l10n.format_month_june,
      7 => l10n.format_month_july,
      8 => l10n.format_month_august,
      9 => l10n.format_month_september,
      10 => l10n.format_month_october,
      11 => l10n.format_month_november,
      _ => l10n.format_month_december,
    };

/// تسمية تاريخ كاملة: «السبت 15 نوفمبر 2026» — `formatDateLabel` في
/// الويب حرفيًا (`features/schedule/api.ts`): اسم اليوم + اليوم +
/// اسم الشهر + السنة، بأرقام لاتينية دائمًا. تُبنى يدويًا من مفاتيح
/// ARB (لا `DateFormat`) حتى لا تعتمد على بيانات locale ولا تتعفّن
/// الأرقام — وتُختبَر وحدويًا بلا ويدجت.
String formatFullDate(AppLocalizations l10n, DateTime date) {
  return '${weekdayFullName(l10n, date.weekday % 7)} ${date.day} '
      '${monthName(l10n, date.month)} ${date.year}';
}

/// تسمية فترة شهرية: «نوفمبر 2026» من 'YYYY-MM-DD' — `periodLabel`
/// في الويب حرفيًا (اسم الشهر + السنة، أرقام لاتينية).
String periodLabel(AppLocalizations l10n, String periodMonth) {
  final parts = periodMonth.split('-');
  final year = parts.isNotEmpty ? parts[0] : '';
  final month = parts.length > 1 ? int.tryParse(parts[1]) ?? 1 : 1;
  return '${monthName(l10n, month)} $year';
}

/// مبلغ بلا كسور إن كان صحيحًا (400.0 → "400"، و400.5 → "400.5").
String formatAmount(double value) {
  if (value == value.truncateToDouble()) return value.toInt().toString();
  return value.toString();
}

/// اسم اليوم بترقيم الويب (0 = الأحد … 6 = السبت) من مفاتيح القاموس.
String weekdayName(AppLocalizations l10n, int jsDay) {
  return switch (jsDay) {
    0 => l10n.schedule_weekday_sun,
    1 => l10n.schedule_weekday_mon,
    2 => l10n.schedule_weekday_tue,
    3 => l10n.schedule_weekday_wed,
    4 => l10n.schedule_weekday_thu,
    5 => l10n.schedule_weekday_fri,
    _ => l10n.schedule_weekday_sat,
  };
}

/// تسمية نظام دفع المجموعة من مفاتيح `format_billing_*`.
String billingTypeLabel(AppLocalizations l10n, BillingType type) {
  return switch (type) {
    BillingType.monthlyFixed => l10n.format_billing_monthly_fixed,
    BillingType.perSessionPrepaid => l10n.format_billing_per_session_prepaid,
    BillingType.perSessionAttended => l10n.format_billing_per_session_attended,
    BillingType.weeklyPackage => l10n.format_billing_weekly_package,
  };
}

/// مبلغ بعملة — مرآة `formatMoney` في الويب: أرقام لاتينية مجمعة
/// بفواصل آلاف + قالب `format_money_amount` («{amount} ج»).
String formatMoney(AppLocalizations l10n, double value) {
  final n = value.isFinite ? value : 0.0;
  final whole = n == n.truncateToDouble();
  final raw = whole ? n.toInt().abs().toString() : n.abs().toString();
  final parts = raw.split('.');
  final digits = parts.first;
  final grouped = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) grouped.write(',');
    grouped.write(digits[i]);
  }
  final amount =
      '${n < 0 ? '-' : ''}$grouped${parts.length > 1 ? '.${parts[1]}' : ''}';
  return l10n.format_money_amount(amount);
}

/// تسمية مختصرة «15 نوفمبر» من 'YYYY-MM-DD' — مرآة `formatDayMonth`.
String formatDayMonth(AppLocalizations l10n, String dateStr) {
  final parts = dateStr.split('-');
  if (parts.length < 3) return dateStr;
  final day = int.tryParse(parts[2]) ?? 0;
  final month = int.tryParse(parts[1]) ?? 1;
  return '$day ${monthName(l10n, month)}';
}
