import 'package:mister/core/data/fake_database.dart';
import 'package:mister/features/home/data/home_repository.dart';
import 'package:mister/features/home/domain/home_calc.dart';

/// تنفيذ وهمي لـ HomeRepository بنفس العقد — لوضع تطوير الواجهة
/// (USE_FAKE_DATA) فقط. يُشتق من بذور FakeDatabase بنفس دلالات
/// حمولة الويب: نشطون كلهم، لا حضور مسجل بعد (حالة صباح واقعية
/// فتظهر بطاقة «ابدأ هنا»)، وأرصدة غير مسددة من balancesMap
/// كفواتير شهر حالي.
class FakeHomeRepository implements HomeRepository {
  FakeHomeRepository([FakeDatabase? db]) : _db = db ?? FakeDatabase.instance;

  final FakeDatabase _db;

  @override
  Future<HomeSnapshot> load(
    String teacherId, {
    required bool isOwner,
    required bool includeChannels,
    required DateTime now,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    final groupsById = {for (final g in _db.groups) g.id: g};
    final sessions = [
      for (final s in _db.sessionsInRange(today, tomorrow))
        HomeSession(
          session: s,
          groupName: groupsById[s.groupId]?.name ?? '—',
          groupRoom: groupsById[s.groupId]?.room,
        ),
    ];
    final monthStart = homeMonthStartStr(homeDateStr(today));
    return HomeSnapshot(
      activeStudentsCount: _db.students.where((s) => !s.paused).length,
      monthAttendance: const HomeAttendance(marked: 0, attended: 0),
      anyAttendanceCount: 0,
      deltas: HomeDeltas(
        attPrev: const HomeAttendance(marked: 0, attended: 0),
        joinsCur: _joinsInMonth(today),
        joinsPrev: 0,
        collectedPrev: isOwner ? 0 : null,
      ),
      collectedMonth: isOwner ? 0 : null,
      collectedToday: isOwner ? 0 : null,
      invoiceBalances: isOwner
          ? [
              for (final entry in _db.balancesMap.entries)
                if (entry.value < 0)
                  HomeInvoiceBalance(
                    periodMonth: monthStart,
                    total: -entry.value,
                    balance: -entry.value,
                  ),
            ]
          : const [],
      sessions: sessions,
      groups: _db.groups,
      progress: _progress(),
      progressError: false,
      channels: includeChannels
          ? const TeacherChannels(
              whatsappAvailable: true,
              assistantKeyAvailable: true,
              whatsappConfigured: false,
              assistantKeySet: false,
            )
          : null,
    );
  }

  @override
  Future<HomeProgress> loadProgress(
    String teacherId, {
    required List<String> sessionIds,
    required List<String> groupIds,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    return _progress();
  }

  int _joinsInMonth(DateTime today) => _db.students
      .where(
        (s) =>
            s.createdAt.year == today.year &&
            s.createdAt.month == today.month &&
            !s.createdAt.isAfter(today.add(const Duration(days: 1))),
      )
      .length;

  HomeProgress _progress() {
    final activeIds = {
      for (final s in _db.students)
        if (!s.paused) s.id,
    };
    final counts = <String, int>{};
    for (final e in _db.enrollments) {
      if (!activeIds.contains(e.studentId)) continue;
      counts[e.groupId] = (counts[e.groupId] ?? 0) + 1;
    }
    return HomeProgress(
      activeCountsByGroup: counts,
      markedBySession: const {},
    );
  }
}
