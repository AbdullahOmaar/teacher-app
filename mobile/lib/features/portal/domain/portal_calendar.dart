// منطق تقويم «حصصي القادمة» النقي — مرآة calendarLogic.ts حرفيًا:
// مفاتيح الشهور وشبكة الشهر وتجميع الحصص بالتاريخ، بلا أي ويدجت.
import 'package:mister/features/portal/domain/models/portal.dart';

/// مفتاح شهر 'YYYY-MM' من تاريخ 'YYYY-MM-DD'.
String monthKeyOf(String dateStr) => dateStr.substring(0, 7);

String _pad2(int n) => n.toString().padLeft(2, '0');

String _dateKey(DateTime d) => '${d.year}-${_pad2(d.month)}-${_pad2(d.day)}';

/// إزاحة شهرية على مفتاح 'YYYY-MM' (n قد تكون سالبة).
String shiftMonthKey(String monthKey, int n) {
  final parts = monthKey.split('-');
  final d = DateTime(int.parse(parts[0]), int.parse(parts[1]) + n, 1);
  return '${d.year}-${_pad2(d.month)}';
}

/// تواريخ شبكة شهر كاملة: 42 خلية (6 أسابيع) تبدأ من الأحد السابق
/// لأول الشهر أو أوله نفسه — بنفس منطق شبكة تقويم الجدول.
List<String> monthGridDates(String monthKey) {
  final parts = monthKey.split('-');
  final year = int.parse(parts[0]);
  final month = int.parse(parts[1]);
  final first = DateTime(year, month, 1);
  // DateTime.weekday: الاثنين 1 .. الأحد 7 — إزاحة الأحد السابق.
  final start = DateTime(year, month, 1 - (first.weekday % 7));
  return [
    for (var i = 0; i < 42; i++)
      _dateKey(DateTime(start.year, start.month, start.day + i)),
  ];
}

/// تجميع الحصص بالتاريخ، مرتبة داخل اليوم بوقت البدء.
Map<String, List<StudentPortalSession>> groupSessionsByDate(
  List<StudentPortalSession> sessions,
) {
  final map = <String, List<StudentPortalSession>>{};
  for (final s in sessions) {
    map.putIfAbsent(s.date, () => []).add(s);
  }
  for (final arr in map.values) {
    arr.sort((a, b) => a.startTime.compareTo(b.startTime));
  }
  return map;
}
