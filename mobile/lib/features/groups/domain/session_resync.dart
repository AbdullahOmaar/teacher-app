import 'package:mister/features/groups/domain/group_slots.dart';

/// إعادة مزامنة حصص مجموعة بعد تعديل مواعيدها — مرآة
/// `src/features/groups/sessionResync.ts` (MR-D126): الحصص القادمة
/// المنتظمة على يوم/وقت مش من المواعيد الجديدة تتشال لو بلا أثر؛
/// واللي عليها أثر (حضور/إشعار/حالة/ملاحظة/أصل منقولة) ما تتمسحش
/// وترجع في قائمة تُقال للمدرس؛ ثم توليد جديد على المواعيد الجديدة.
/// هذا الملف: الأنواع + التصنيف النقي؛ التنفيذ في الريبو.
enum KeptWhy { attendance, notification, status, note, origin }

class ResyncKept {
  const ResyncKept({required this.date, required this.time, required this.why});

  /// 'YYYY-MM-DD'.
  final String date;

  /// وقت مختصر "HH:MM".
  final String time;
  final KeptWhy why;
}

class ResyncResult {
  const ResyncResult({
    required this.deleted,
    required this.created,
    required this.kept,
  });

  final int deleted;
  final int created;
  final List<ResyncKept> kept;
}

/// حصة خفيفة لتصنيف المزامنة — أعمدة `SESSION_COLS` في الويب.
class SessionLite {
  const SessionLite({
    required this.id,
    required this.sessionDate,
    required this.startTime,
    required this.durationMinutes,
    required this.status,
    this.note,
    this.originSessionId,
  });

  factory SessionLite.fromJson(Map<String, dynamic> json) => SessionLite(
        id: json['id'] as String,
        sessionDate: json['session_date'] as String,
        startTime: json['start_time'] as String,
        durationMinutes: (json['duration_minutes'] as num).toInt(),
        status: json['status'] as String,
        note: json['note'] as String?,
        originSessionId: json['origin_session_id'] as String?,
      );

  final String id;

  /// 'YYYY-MM-DD'.
  final String sessionDate;
  final String startTime;
  final int durationMinutes;
  final String status;
  final String? note;
  final String? originSessionId;
}

/// يوم الأسبوع بترقيم الويب (0 = الأحد … 6 = السبت) من 'YYYY-MM-DD'.
int jsDayOfDate(String dateStr) {
  final parts = dateStr.split('-');
  final d = DateTime(
    int.parse(parts[0]),
    int.parse(parts[1]),
    int.parse(parts[2]),
  );
  return d.weekday % 7;
}

/// هل الحصة على واحد من مواعيد المجموعة (نفس اليوم ووقت البدء)؟ —
/// مرآة `sessionMatchesSlots`.
bool sessionMatchesSlots(SessionLite session, List<GroupSlot> slots) {
  final day = jsDayOfDate(session.sessionDate);
  final time = shortTime(session.startTime);
  return slots.any((s) => s.day == day && s.startTime == time);
}

/// الموعد المطابق ليوم الحصة (أول موعد بنفس اليوم) — للمدة الصحيحة.
GroupSlot? slotForDate(String date, List<GroupSlot> slots) {
  final day = jsDayOfDate(date);
  for (final s in slots) {
    if (s.day == day) return s;
  }
  return null;
}

/// تصنيف الحصص القديمة (stale): محفوظة بأثرها أو قابلة للحذف —
/// ترتيب أسباب الحفظ كما الويب حرفيًا: حضور، إشعار، حالة، ملاحظة،
/// أصل منقولة.
({List<ResyncKept> kept, List<SessionLite> untouched}) classifyStaleSessions(
  List<SessionLite> stale, {
  required Set<String> withAttendance,
  required Set<String> withNotification,
}) {
  final kept = <ResyncKept>[];
  final untouched = <SessionLite>[];
  for (final r in stale) {
    final why = withAttendance.contains(r.id)
        ? KeptWhy.attendance
        : withNotification.contains(r.id)
            ? KeptWhy.notification
            : r.status != 'scheduled'
                ? KeptWhy.status
                : (r.note != null && r.note!.isNotEmpty)
                    ? KeptWhy.note
                    : r.originSessionId != null
                        ? KeptWhy.origin
                        : null;
    if (why != null) {
      kept.add(
        ResyncKept(date: r.sessionDate, time: shortTime(r.startTime), why: why),
      );
    } else {
      untouched.add(r);
    }
  }
  return (kept: kept, untouched: untouched);
}

/// شهور نافذة التوليد حول اليوم — مرآة `generationWindowMonths`:
/// الشهر الماضي + الحالي + القادم (بدايات شهور 'YYYY-MM-01').
/// نقطة ربط: PR #375 (توليد الجدول) يمسك عقد التوليد نفسه؛ هنا
/// النافذة فقط لحساب مدى المزامنة كما الويب.
List<String> generationWindowMonths(DateTime anchor) {
  String monthStart(int year, int month) {
    final d = DateTime(year, month, 1);
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-01';
  }

  return [
    monthStart(anchor.year, anchor.month - 1),
    monthStart(anchor.year, anchor.month),
    monthStart(anchor.year, anchor.month + 1),
  ];
}

/// آخر يوم في شهر بداية 'YYYY-MM-01' بصيغة 'YYYY-MM-DD' — مرآة
/// `monthEndStr`.
String monthEndStr(String monthStart) {
  final parts = monthStart.split('-');
  final end = DateTime(int.parse(parts[0]), int.parse(parts[1]) + 1, 0);
  return '${end.year}-${end.month.toString().padLeft(2, '0')}-'
      '${end.day.toString().padLeft(2, '0')}';
}

/// تاريخ اليوم المحلي 'YYYY-MM-DD' — مرآة `todayStr`.
String todayStr(DateTime now) =>
    '${now.year}-${now.month.toString().padLeft(2, '0')}-'
    '${now.day.toString().padLeft(2, '0')}';
