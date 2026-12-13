import 'package:mister/features/schedule/domain/models/session.dart';

/// قواعد الجدول النقية — مرآة مساعدات الويب (`features/schedule/api.ts`
/// + تحققات `sheets.tsx`) بلا أي اعتماد على الواجهة أو البيانات،
/// فتُختبَر وحدويًا. كل التواريخ أيام محلية (YYYY-MM-DD) كالمخطط.

/// تاريخ بلا وقت (منتصف الليل المحلي).
DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// بداية أسبوع التاريخ (الأحد — ترقيم الويب 0 = الأحد).
DateTime weekStartOf(DateTime d) {
  final date = dateOnly(d);
  return date.subtract(Duration(days: date.weekday % 7));
}

/// أيام أسبوع يبدأ في التاريخ المعطى (7 تواريخ).
List<DateTime> weekDatesOf(DateTime weekStart) =>
    List.generate(7, (i) => weekStart.add(Duration(days: i)));

/// أول يوم في شهر التاريخ.
DateTime monthStartOf(DateTime d) => DateTime(d.year, d.month);

/// آخر يوم في شهر التاريخ.
DateTime monthEndOf(DateTime d) => DateTime(d.year, d.month + 1, 0);

/// أول يوم في شهر آخر مزاحًا بعدد الشهور [n] عن شهر التاريخ المعطى.
DateTime addMonths(DateTime d, int n) => DateTime(d.year, d.month + n);

/// مدى شبكة التقويم الشهري: من أحد أسبوع أول الشهر إلى سبت أسبوع آخره.
({DateTime from, DateTime to}) monthGridRange(DateTime monthCursor) {
  final from = weekStartOf(monthStartOf(monthCursor));
  final to = weekStartOf(monthEndOf(monthCursor)).add(const Duration(days: 6));
  return (from: from, to: to);
}

/// كل التواريخ من [from] إلى [to] شاملاً الطرفين (لنطاقات الإجازات) —
/// فارغة إن كانت النهاية قبل البداية، كـ `datesBetween` في الويب.
List<DateTime> datesBetween(DateTime from, DateTime to) {
  final start = dateOnly(from);
  final end = dateOnly(to);
  if (end.isBefore(start)) return const [];
  final days = end.difference(start).inDays;
  return List.generate(days + 1, (i) => start.add(Duration(days: i)));
}

/// دقائق ميعاد البدء من منتصف الليل («16:30» → 990).
int startMinutesOf(String startTime) {
  final parts = startTime.split(':');
  final hour = parts.isNotEmpty ? int.tryParse(parts[0]) ?? 0 : 0;
  final minute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
  return hour * 60 + minute;
}

/// ميعاد الانتهاء «HH:MM» من ميعاد البدء + المدة بالدقائق.
String endTimeOf(String startTime, int durationMinutes) {
  final total = startMinutesOf(startTime) + durationMinutes;
  final hour = (total ~/ 60) % 24;
  final minute = total % 60;
  return '${hour.toString().padLeft(2, '0')}:'
      '${minute.toString().padLeft(2, '0')}';
}

/// «HH:MM:SS» أو «HH:MM» → «HH:MM» (نظير `shortTime` في الويب).
String shortTimeOf(String startTime) =>
    startTime.length >= 5 ? startTime.substring(0, 5) : startTime;

/// موضع فاصل «الآن» في حصص اليوم: قبل أول حصة لم تنتهِ بعد،
/// و-1 إن انتهت كلها (الفاصل بعد القائمة) — مرآة العرض اليومي.
int nowDividerIndex(List<Session> daySessions, int nowMinutes) {
  return daySessions.indexWhere(
    (s) => startMinutesOf(s.startTime) + s.durationMinutes > nowMinutes,
  );
}

/// أخطاء تحقق نقل الحصة بترتيب فحص الويب في `SessionDetailSheet`.
enum MoveValidationError {
  /// النقل لتاريخ فات (MR-D20) — اليوم أو بعده فقط.
  pastDate,

  /// حصة منتظمة تُنقل لنفس تاريخها الأصلي.
  sameDate,

  /// الموعد الجديد هو نفس الموعد الحالي تمامًا.
  sameSlot,
}

/// تحقق نقل حصة مرآة `doMove` في الويب: الماضي أولًا، ثم نفس التاريخ
/// للمنتظمة، ثم نفس الموعد. [newTime] بصيغة «HH:MM».
MoveValidationError? validateMove({
  required Session session,
  required DateTime newDate,
  required String newTime,
  required DateTime today,
}) {
  final target = dateOnly(newDate);
  if (target.isBefore(dateOnly(today))) {
    return MoveValidationError.pastDate;
  }
  final sameDate = target == dateOnly(session.sessionDate);
  if (session.kind == SessionKind.regular && sameDate) {
    return MoveValidationError.sameDate;
  }
  if (sameDate && newTime == shortTimeOf(session.startTime)) {
    return MoveValidationError.sameSlot;
  }
  return null;
}

/// أخطاء تحقق نطاق الإجازة بترتيب فحص الويب في `HolidaySheet`.
enum HolidayValidationError {
  /// النهاية قبل البداية.
  endBeforeStart,

  /// النطاق أكبر من الحد الأقصى.
  tooLong,
}

/// الحد الأقصى لأيام إجازة واحدة في المرة (`MAX_HOLIDAY_DAYS`).
const int maxHolidayDays = 62;

HolidayValidationError? validateHolidayRange(DateTime from, DateTime to) {
  if (dateOnly(to).isBefore(dateOnly(from))) {
    return HolidayValidationError.endBeforeStart;
  }
  if (datesBetween(from, to).length > maxHolidayDays) {
    return HolidayValidationError.tooLong;
  }
  return null;
}

/// إجازات قريبة للعرض في قسم الإدارة: من قبل 30 يومًا فصاعدًا
/// (مرآة `upcomingHolidays` في الويب) مرتبة بالتاريخ.
List<Holiday> upcomingHolidays(List<Holiday> holidays, DateTime today) {
  final floor = dateOnly(today).subtract(const Duration(days: 30));
  final list = holidays
      .where((h) => !dateOnly(h.holidayDate).isBefore(floor))
      .toList()
    ..sort((a, b) => a.holidayDate.compareTo(b.holidayDate));
  return list;
}
