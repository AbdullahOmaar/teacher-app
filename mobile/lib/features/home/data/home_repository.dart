import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/home/domain/home_calc.dart';
import 'package:mister/features/schedule/domain/models/session.dart';

/// عقد الرئيسية — مرآة استعلامات `src/features/home/hooks.ts` في
/// الويب: حمولة واحدة (`home_payload` — مهاجرة 0095) للمؤشرات
/// ودلتاتها وأرصدتها وعلامات حصص اليوم وغدًا، وحصص اليوم وغدًا
/// بعد ضمان التوليد، ومجموعات المدرس (أسماء/قاعات/أرشفة/خطوة
/// البدء)، وقنوات خطوة «ابدأ هنا» عند طلبها.
///
/// دلالات الفشل كما الويب: فشل الحمولة أو الحصص أو المجموعات =
/// خطأ الشاشة الأساسي؛ فشل القنوات/مفتاح المساعد لا يحجب البطاقة
/// (الخطوة غائبة أو غير مكتملة)؛ فشل عدّ/علامات تقدم التحضير =
/// شيب خطأ قابل لإعادة المحاولة في بطاقة الحصة نفسها.
abstract class HomeRepository {
  /// تحميل الرئيسية كاملة. [isOwner] يحسم طلب شرائح المال من
  /// الحمولة (الخادم يحجبها عن المساعد أصلًا) و[includeChannels]
  /// يُطلب فقط حين يمكن لبطاقة «ابدأ هنا» أن تظهر (مالك غير
  /// تجريبي) — كما `useTeacherChannels` في الويب.
  Future<HomeSnapshot> load(
    String teacherId, {
    required bool isOwner,
    required bool includeChannels,
    required DateTime now,
  });

  /// إعادة جلب عدّ النشطين وعلامات حضور حصص اليوم وحدها — إعادة
  /// محاولة شيب تقدم التحضير في الويب (PAT-1: موجّهة للاستعلامين
  /// الفاشلين لا للصفحة كلها).
  Future<HomeProgress> loadProgress(
    String teacherId, {
    required List<String> sessionIds,
    required List<String> groupIds,
  });
}

/// حصة مع اسم مجموعتها وقاعتها — `SessionWithGroup` في الويب.
class HomeSession {
  const HomeSession({
    required this.session,
    required this.groupName,
    required this.groupRoom,
  });

  final Session session;
  final String groupName;
  final String? groupRoom;
}

/// تقدم تحضير حصص اليوم: عدّ نشطي كل مجموعة + علامات الحضور
/// المعلّمة لكل حصة.
class HomeProgress {
  const HomeProgress({
    required this.activeCountsByGroup,
    required this.markedBySession,
  });

  final Map<String, int> activeCountsByGroup;
  final Map<String, int> markedBySession;
}

/// حضور فترة (شهر/نافذة مقارنة) — `MonthlyAttendance` في الويب.
class HomeAttendance {
  const HomeAttendance({required this.marked, required this.attended});

  final int marked;
  final int attended;

  double? get rate => attendanceRatePct(attended, marked);
}

/// بيانات مقارنة الدلتا — `HomeDeltas` في الويب.
class HomeDeltas {
  const HomeDeltas({
    required this.attPrev,
    required this.joinsCur,
    required this.joinsPrev,
    required this.collectedPrev,
  });

  final HomeAttendance attPrev;
  final int joinsCur;
  final int joinsPrev;

  /// null للمساعد (لا مالية).
  final double? collectedPrev;
}

/// لقطة الرئيسية الكاملة — كل ما ترسمه الشاشة من نداء الحمولة
/// وقراءة الحصص والمجموعات.
class HomeSnapshot {
  const HomeSnapshot({
    required this.activeStudentsCount,
    required this.monthAttendance,
    required this.anyAttendanceCount,
    required this.deltas,
    required this.collectedMonth,
    required this.collectedToday,
    required this.invoiceBalances,
    required this.sessions,
    required this.groups,
    required this.progress,
    required this.progressError,
    required this.channels,
  });

  /// كل الطلاب النشطين (paused = false) — لا طلاب حصص اليوم.
  final int activeStudentsCount;
  final HomeAttendance monthAttendance;

  /// أي حضور معلّم تاريخيًا — خطوة «سجّل أول حضور».
  final int anyAttendanceCount;
  final HomeDeltas deltas;

  /// محصّل الشهر/اليوم — null للمساعد (شريحة مالك في الحمولة).
  final double? collectedMonth;
  final double? collectedToday;

  /// أرصدة الفواتير — فارغة للمساعد (محجوبة خادميًا).
  final List<HomeInvoiceBalance> invoiceBalances;

  /// حصص اليوم وغدًا مرتبة، بلا مؤرشفة المجموعات وبلا ما قبل
  /// يوم إنشاء مجموعتها (MR-D17/MR-D25 كما الويب).
  final List<HomeSession> sessions;

  /// مجموعات المدرس كلها (خطوة البدء الأولى + أسماء/قاعات).
  final List<Group> groups;

  /// تقدم تحضير حصص اليوم — null عند فشله ([progressError]).
  final HomeProgress? progress;
  final bool progressError;

  /// قنوات خطوة البدء — null عند عدم طلبها أو فشلها (البطاقة
  /// تُعرض بالخطوات الأساسية وحدها كما الويب).
  final TeacherChannels? channels;

  HomeSnapshot copyWith({HomeProgress? progress, bool? progressError}) {
    return HomeSnapshot(
      activeStudentsCount: activeStudentsCount,
      monthAttendance: monthAttendance,
      anyAttendanceCount: anyAttendanceCount,
      deltas: deltas,
      collectedMonth: collectedMonth,
      collectedToday: collectedToday,
      invoiceBalances: invoiceBalances,
      sessions: sessions,
      groups: groups,
      progress: progress ?? this.progress,
      progressError: progressError ?? this.progressError,
      channels: channels,
    );
  }
}
