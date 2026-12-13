/// حسابات الرئيسية النقية — مرآة `src/features/home/api.ts` في الويب
/// حرفيًا (دلتا KPI، نافذة مقارنة الشهر السابق، تقسيم المتأخرات،
/// وقت الحصة النسبي، خطوة القنوات). لا نصوص هنا: الدوال تعيد قيمًا
/// مهيكلة والواجهة تركّب النص من مفاتيح ARB نفسها في الويب.
library;

/// 'YYYY-MM-DD' بالتوقيت المحلي — `toDateStr` في الويب.
String homeDateStr(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// أول يوم في شهر التاريخ — `monthStartStr` في الويب (يطابق
/// invoices.period_month).
String homeMonthStartStr(String dateStr) => '${dateStr.substring(0, 7)}-01';

/// نافذة «نفس الأيام» من الشهر السابق — `prevMonthSameDaysWindow`
/// في الويب: من أول الشهر السابق حتى نفس رقم اليوم، مقصوصة عند
/// نهاية الشهر الأقصر.
({String start, String end}) prevMonthSameDaysWindow(String today) {
  final day = int.parse(today.substring(8, 10));
  final year = int.parse(today.substring(0, 4));
  final month = int.parse(today.substring(5, 7));
  final start = DateTime(year, month - 1, 1);
  final prevEndAll = DateTime(year, month, 0);
  var candidate = start.add(Duration(days: day - 1));
  if (candidate.isAfter(prevEndAll)) candidate = prevEndAll;
  return (start: homeDateStr(start), end: homeDateStr(candidate));
}

/// نسبة الحضور % بمنزلة عشرية — `attendanceRatePct` في الويب؛
/// null عند غياب أي حضور مسجل (لا نخترع صفرًا).
double? attendanceRatePct(int attended, int marked) =>
    marked > 0 ? (attended / marked * 1000).round() / 10 : null;

enum KpiDeltaDirection { up, down, flat }

/// دلتا مؤشر — `KpiDelta` في الويب.
class KpiDelta {
  const KpiDelta({
    required this.abs,
    required this.pct,
    required this.direction,
  });

  /// الفرق المطلق (حالي − سابق) بوحدة المؤشر، مقربًا لمنزلة عشرية.
  final double abs;

  /// النسبة % — null عند قاعدة صفرية (يُعرض المطلق فقط).
  final int? pct;
  final KpiDeltaDirection direction;
}

/// `kpiDelta` في الويب حرفيًا: التقريب لمنزلة واحدة يقتل بقايا
/// الفاصلة العائمة (87.5 − 84.2 = 3.2999…).
KpiDelta kpiDelta(num current, num previous) {
  final rounded = ((current - previous) * 10).round() / 10;
  final abs = rounded == 0 ? 0.0 : rounded;
  return KpiDelta(
    abs: abs,
    pct: previous != 0 ? (abs / previous.abs() * 100).round() : null,
    direction: abs > 0
        ? KpiDeltaDirection.up
        : abs < 0
            ? KpiDeltaDirection.down
            : KpiDeltaDirection.flat,
  );
}

/// صف رصيد فاتورة كما يحتاجه تقسيم المتأخرات والهدف — من view
/// ‏invoice_balances (أعمدة الويب حرفيًا في الحمولة).
class HomeInvoiceBalance {
  const HomeInvoiceBalance({
    required this.periodMonth,
    required this.total,
    required this.balance,
  });

  final String periodMonth;
  final double total;
  final double balance;
}

/// تقسيم المتأخرات — `ArrearsSplit`/`splitArrears` في الويب
/// (invoices/apiHelpers.ts): غير المسدد = رصيد موجب؛ مستحق هذا
/// الشهر مقابل متأخر (فترة أقدم).
class ArrearsSplit {
  const ArrearsSplit({
    required this.unpaidCount,
    required this.arrearsTotal,
    required this.dueThisMonthCount,
    required this.dueThisMonthTotal,
    required this.overdueCount,
    required this.overdueTotal,
  });

  final int unpaidCount;
  final double arrearsTotal;
  final int dueThisMonthCount;
  final double dueThisMonthTotal;
  final int overdueCount;
  final double overdueTotal;
}

ArrearsSplit splitArrears(List<HomeInvoiceBalance> rows, String monthStart) {
  var unpaidCount = 0;
  var arrearsTotal = 0.0;
  var dueThisMonthCount = 0;
  var dueThisMonthTotal = 0.0;
  var overdueCount = 0;
  var overdueTotal = 0.0;
  for (final r in rows) {
    if (r.balance <= 0) continue;
    unpaidCount += 1;
    arrearsTotal += r.balance;
    if (r.periodMonth == monthStart) {
      dueThisMonthCount += 1;
      dueThisMonthTotal += r.balance;
    } else if (r.periodMonth.compareTo(monthStart) < 0) {
      overdueCount += 1;
      overdueTotal += r.balance;
    }
  }
  return ArrearsSplit(
    unpaidCount: unpaidCount,
    arrearsTotal: arrearsTotal,
    dueThisMonthCount: dueThisMonthCount,
    dueThisMonthTotal: dueThisMonthTotal,
    overdueCount: overdueCount,
    overdueTotal: overdueTotal,
  );
}

/// قنوات المدرس الاختيارية — `TeacherChannels` في الويب (خطوة
/// «فعّل قنواتك» في بطاقة «ابدأ هنا»).
class TeacherChannels {
  const TeacherChannels({
    required this.whatsappAvailable,
    required this.assistantKeyAvailable,
    required this.whatsappConfigured,
    required this.assistantKeySet,
  });

  final bool whatsappAvailable;
  final bool assistantKeyAvailable;
  final bool whatsappConfigured;
  final bool assistantKeySet;
}

/// الخطوة تظهر فقط عند وجود قناة متاحة — `channelsStepVisible`.
bool channelsStepVisible(TeacherChannels c) =>
    c.whatsappAvailable || c.assistantKeyAvailable;

/// الخطوة تكتمل بتهيئة أي قناة متاحة — `channelsStepDone`.
bool channelsStepDone(TeacherChannels c) =>
    (c.whatsappAvailable && c.whatsappConfigured) ||
    (c.assistantKeyAvailable && c.assistantKeySet);

/// بداية حصة من تاريخها ووقتها — `sessionStart` في الويب.
DateTime sessionStartAt(DateTime sessionDate, String startTime) {
  final parts = startTime.split(':');
  return DateTime(
    sessionDate.year,
    sessionDate.month,
    sessionDate.day,
    int.parse(parts[0]),
    parts.length > 1 ? int.parse(parts[1]) : 0,
    parts.length > 2 ? int.parse(parts[2]) : 0,
  );
}

/// نهاية حصة — `sessionEnd` في الويب.
DateTime sessionEndAt(
  DateTime sessionDate,
  String startTime,
  int durationMinutes,
) =>
    sessionStartAt(sessionDate, startTime)
        .add(Duration(minutes: durationMinutes));

/// مدة مهيكلة لتركيب نص `fmtDuration` في الويب من ARB:
/// دقائق فقط، أو ساعات (1/2/جمع) مع دقائق اختيارية.
sealed class DurationLabel {
  const DurationLabel();
}

class DurationMinutes extends DurationLabel {
  const DurationMinutes(this.mins);
  final int mins;
}

class DurationHours extends DurationLabel {
  const DurationHours(this.hours, this.minutes);
  final int hours;
  final int minutes;
}

/// `fmtDuration` في الويب (بلا نص): أقل مدة دقيقة واحدة.
DurationLabel durationLabel(Duration span) {
  final mins = span.inMilliseconds / 60000;
  final rounded = mins.round() < 1 ? 1 : mins.round();
  if (rounded < 60) return DurationMinutes(rounded);
  return DurationHours(rounded ~/ 60, rounded % 60);
}

/// الوقت النسبي لحصة اليوم — `relLabel` في الويب (مهيكلًا).
sealed class RelativeSessionLabel {
  const RelativeSessionLabel();
}

class RelAfter extends RelativeSessionLabel {
  const RelAfter(this.duration);
  final DurationLabel duration;
}

class RelStartedAgo extends RelativeSessionLabel {
  const RelStartedAgo(this.duration);
  final DurationLabel duration;
}

class RelFinished extends RelativeSessionLabel {
  const RelFinished();
}

RelativeSessionLabel relativeSessionLabel({
  required DateTime sessionDate,
  required String startTime,
  required int durationMinutes,
  required DateTime now,
}) {
  final start = sessionStartAt(sessionDate, startTime);
  final end = start.add(Duration(minutes: durationMinutes));
  if (now.isBefore(start)) {
    return RelAfter(durationLabel(start.difference(now)));
  }
  if (!now.isAfter(end)) {
    return RelStartedAgo(durationLabel(now.difference(start)));
  }
  return const RelFinished();
}

/// نسبة هدف تحصيل الشهر — اشتقاق الويب: محصّل الشهر ÷ إجمالي
/// فواتير الشهر الصادرة، مقصوصة عند 100؛ null بلا فواتير شهر.
int? collectionGoalPct(double collectedMonth, double monthIssuedTotal) {
  if (monthIssuedTotal <= 0) return null;
  final pct = (collectedMonth / monthIssuedTotal * 100).round();
  return pct > 100 ? 100 : pct;
}
