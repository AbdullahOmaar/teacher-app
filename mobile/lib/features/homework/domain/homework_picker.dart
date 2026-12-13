import 'package:mister/features/schedule/domain/models/session.dart';

/// منطق منتقي حصص الواجبات النقي — مرآة تقسيم `HomeworkPage.tsx`
/// في الويب (W1-2 + MR-D92) حرفيًا:
///
/// - الماضي واليوم أولًا: القائمة القادمة من الـ API تنازلية (الأحدث
///   أولًا) فالماضي فيها جاهز بأحدث حصة فعلية في المقدمة.
/// - المستقبل يُعكَس ليبدأ بأقرب حصة قادمة، ويُعرض في قسم مطوي منفصل.
/// - الافتراضي: آخر حصة فاتت أو النهاردة، وإلا أقرب قادمة.
/// - كل قسم يعرض أحدث/أقرب [homeworkPickerLimit] حصة وسطر فيض بعدها.
/// - الحصة القادمة (تاريخها بعد النهاردة) مقفولة التعليم لحد يومها.

/// حد عرض كل قسم في المنتقي — `PICKER_LIMIT` في الويب.
const homeworkPickerLimit = 12;

/// تاريخ اليوم بلا وقت — المقارنة بالتاريخ وحده كما `todayStr` في الويب.
DateTime homeworkToday(DateTime now) => DateTime(now.year, now.month, now.day);

bool _isFuture(Session session, DateTime today) =>
    homeworkToday(session.sessionDate).isAfter(today);

/// حصص الماضي واليوم بترتيب القائمة التنازلي كما وصلت (الأحدث أولًا).
List<Session> homeworkPastSessions(List<Session> sessions, DateTime today) =>
    sessions.where((s) => !_isFuture(s, today)).toList();

/// الحصص القادمة معكوسة: أقرب حصة قادمة أولًا.
List<Session> homeworkFutureSessions(List<Session> sessions, DateTime today) =>
    sessions.where((s) => _isFuture(s, today)).toList().reversed.toList();

/// الافتراضي: آخر حصة فاتت أو النهاردة، وإلا أقرب قادمة، وإلا لا شيء.
String? homeworkDefaultSessionId(List<Session> sessions, DateTime today) {
  final past = homeworkPastSessions(sessions, today);
  if (past.isNotEmpty) return past.first.id;
  final future = homeworkFutureSessions(sessions, today);
  return future.isEmpty ? null : future.first.id;
}

/// المعروض من قسم واحد: أول [homeworkPickerLimit] حصة فقط.
List<Session> homeworkShownSessions(List<Session> section) =>
    section.take(homeworkPickerLimit).toList();

/// هل للقسم فيض beyond المعروض (سطر «بنعرض أحدث/أقرب …»)؟
bool homeworkSectionOverflows(List<Session> section) =>
    section.length > homeworkPickerLimit;

/// MR-D92: حصة قادمة لسه ما حصلتش — تعليم «سلّم» مقفول لحد يومها.
bool homeworkFutureLocked(Session session, DateTime today) =>
    _isFuture(session, today);
