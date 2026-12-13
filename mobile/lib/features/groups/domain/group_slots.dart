import 'package:mister/features/groups/domain/models/group.dart';

/// مواعيد المجموعة الأسبوعية — مرآة `src/features/groups/slots.ts`
/// حرفيًا (3A-926): تفسير jsonb الخام مع سقوط للأعمدة القديمة،
/// اشتقاق المرايا، التحقق قبل الحفظ، وكشف التداخل. القاعدة
/// الذهبية: slots (حين توجد وعناصرها صالحة) هي مصدر الحقيقة؛
/// والأعمدة days/start_time/duration_minutes مرايا للقراء القائمين.

/// الحد الأقصى لمدة الحصة بالدقائق (MR-D35 — 480 = 8 ساعات).
const int maxSlotDurationMinutes = 480;

/// موعد أسبوعي واحد: يوم (0 = الأحد … 6 = السبت) + وقت بداية
/// "HH:MM" + مدة بالدقائق — مرآة `GroupSlot` في الويب.
class GroupSlot {
  const GroupSlot({
    required this.day,
    required this.startTime,
    required this.durationMinutes,
  });

  final int day;

  /// "HH:MM" دائمًا (مقصوص من "HH:MM:SS" عند التفسير).
  final String startTime;
  final int durationMinutes;

  Map<String, dynamic> toJson() => {
        'day': day,
        'start_time': startTime,
        'duration_minutes': durationMinutes,
      };

  @override
  bool operator ==(Object other) =>
      other is GroupSlot &&
      other.day == day &&
      other.startTime == startTime &&
      other.durationMinutes == durationMinutes;

  @override
  int get hashCode => Object.hash(day, startTime, durationMinutes);
}

/// "HH:MM:SS" → "HH:MM" — مرآة `shortTime` في الويب.
String shortTime(String time) => time.length > 5 ? time.substring(0, 5) : time;

/// وقت "HH:MM" إلى دقائق من منتصف الليل — مرآة `timeToMin`.
int timeToMinutes(String time) {
  final parts = shortTime(time).split(':');
  final h = int.tryParse(parts.first) ?? 0;
  final m = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
  return h * 60 + m;
}

bool _isValidSlot(Object? v) {
  if (v is! Map) return false;
  final day = v['day'];
  final start = v['start_time'];
  final duration = v['duration_minutes'];
  return day is num &&
      day == day.roundToDouble() &&
      day >= 0 &&
      day <= 6 &&
      start is String &&
      RegExp(r'^\d{1,2}:\d{2}').hasMatch(start) &&
      duration is num &&
      duration.isFinite &&
      duration > 0;
}

/// مواعيد مشتقة من الأعمدة القديمة: موعد لكل يوم بنفس الوقت والمدة.
List<GroupSlot> slotsFromLegacy({
  required List<int> days,
  required String startTime,
  required int durationMinutes,
}) {
  final sorted = [...days]..sort();
  return [
    for (final day in sorted)
      GroupSlot(
        day: day,
        startTime: shortTime(startTime),
        durationMinutes: durationMinutes,
      ),
  ];
}

/// تفسير مواعيد مجموعة من قيمتها الخام: عناصر slots الصالحة كما
/// هي (بوقت مقصوص لـ "HH:MM")؛ فإن غابت أو خلت من أي عنصر صالح،
/// تُشتق من الأعمدة القديمة — مرآة `parseGroupSlots`.
List<GroupSlot> parseGroupSlots(
  Object? raw, {
  required List<int> days,
  required String startTime,
  required int durationMinutes,
}) {
  if (raw is List) {
    final valid = <GroupSlot>[
      for (final v in raw)
        if (_isValidSlot(v))
          GroupSlot(
            day: ((v as Map)['day'] as num).toInt(),
            startTime: shortTime(v['start_time'] as String),
            durationMinutes: (v['duration_minutes'] as num).toInt(),
          ),
    ];
    if (valid.isNotEmpty) return valid;
  }
  return slotsFromLegacy(
    days: days,
    startTime: startTime,
    durationMinutes: durationMinutes,
  );
}

/// المرايا القديمة المشتقة من المواعيد — مرآة `slotsToMirrors`:
/// days فريدة مرتبة، وstart_time/duration من أول موعد بعد ترتيب
/// اليوم ثم الوقت؛ الافتراضي 15:00/60 عند الفراغ.
({List<int> days, String startTime, int durationMinutes}) slotsToMirrors(
  List<GroupSlot> slots,
) {
  final sorted = [...slots]..sort(
      (a, b) => a.day != b.day
          ? a.day - b.day
          : timeToMinutes(a.startTime) - timeToMinutes(b.startTime),
    );
  final days = <int>[];
  for (final s in sorted) {
    if (!days.contains(s.day)) days.add(s.day);
  }
  return (
    days: days,
    startTime: sorted.isEmpty ? '15:00' : sorted.first.startTime,
    durationMinutes: sorted.isEmpty ? 60 : sorted.first.durationMinutes,
  );
}

/// مشكلة تحقق المواعيد قبل الحفظ — null = سليمة (مرآة `slotProblem`).
enum SlotProblem { empty, time, duration, durationMax }

SlotProblem? slotProblem(List<GroupSlot> slots) {
  if (slots.isEmpty) return SlotProblem.empty;
  for (final s in slots) {
    if (!RegExp(r'^\d{1,2}:\d{2}$').hasMatch(s.startTime)) {
      return SlotProblem.time;
    }
    if (s.durationMinutes < 30) return SlotProblem.duration;
    if (s.durationMinutes > maxSlotDurationMinutes) {
      return SlotProblem.durationMax;
    }
  }
  return null;
}

/// تداخل موعدين: نفس اليوم وتقاطع فترتيهما — مرآة `slotsOverlap`.
bool slotsOverlap(GroupSlot a, GroupSlot b) {
  if (a.day != b.day) return false;
  final aStart = timeToMinutes(a.startTime);
  final bStart = timeToMinutes(b.startTime);
  return aStart < bStart + b.durationMinutes &&
      bStart < aStart + a.durationMinutes;
}

/// تعارض واحد مع مجموعة أخرى — مرآة `Conflict` في نموذج الويب:
/// أول موعد متداخل للمجموعة الأخرى (يومه ووقته المختصر).
class GroupConflict {
  const GroupConflict({
    required this.groupName,
    required this.day,
    required this.time,
  });

  final String groupName;
  final int day;

  /// وقت موعد المجموعة الأخرى المختصر "HH:MM" (كما الويب حرفيًا).
  final String time;
}

/// كشف تعارض المواعيد: موعد مرشّح يتداخل مع أي موعد لمجموعة أخرى
/// في نفس اليوم — تنبيه فقط، لا يمنع الحفظ (مرآة `findConflicts`).
List<GroupConflict> findGroupConflicts(
  List<Group> groups,
  List<GroupSlot> candidateSlots, {
  String? excludeId,
}) {
  final out = <GroupConflict>[];
  for (final g in groups) {
    if (excludeId != null && g.id == excludeId) continue;
    for (final other in g.slots) {
      if (candidateSlots.any((c) => slotsOverlap(c, other))) {
        out.add(
          GroupConflict(
            groupName: g.name,
            day: other.day,
            time: shortTime(other.startTime),
          ),
        );
        break;
      }
    }
  }
  return out;
}

/// عرض اسم المساعد — مرآة `displayAssistantName` (MR-D36): تُجرَّد
/// أي بادئة «مساعد:» مكررة من بداية الاسم قبل التقديم فلا تتضاعف.
String displayAssistantName(String name) {
  var out = name.trim();
  final prefix = RegExp(r'^مساعد\s*:\s*');
  while (prefix.hasMatch(out)) {
    out = out.replaceFirst(prefix, '').trim();
  }
  return out;
}

/// رابط خارجي آمن للعرض — مرآة `safeExternalUrl`: http/https فقط،
/// وأي scheme آخر أو نص غير صالح يُرفض (null).
String? safeExternalUrl(String raw) {
  final t = raw.trim();
  if (t.isEmpty) return null;
  final uri = Uri.tryParse(t);
  if (uri == null) return null;
  return (uri.scheme == 'https' || uri.scheme == 'http') && uri.host.isNotEmpty
      ? t
      : null;
}

/// تنظيف النص الحر عند الحفظ — مرآة `cleanText`: قصّ الأطراف +
/// دمج أي تتابع مسافات بيضاء داخلية في مسافة واحدة.
String cleanText(String value) => value.trim().replaceAll(RegExp(r'\s+'), ' ');
