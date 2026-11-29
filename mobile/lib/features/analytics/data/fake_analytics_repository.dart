import 'package:mister/core/data/fake_database.dart';
import 'package:mister/features/analytics/data/analytics_repository.dart';
import 'package:mister/features/analytics/domain/models/analytics.dart';

/// تنفيذ وهمي لـ AnalyticsRepository بنفس واجهة عقد v2.0 §8-3 حرفيًا —
/// لوضع تطوير الواجهة (USE_FAKE_DATA) فقط.
///
/// جدول ثابت لستة أشهر تنتهي بـ `monthStart` — قيم حتمية (لا `now`)
/// فاللقطات الذهبية لا تتعفّن مع مرور الأسابيع. المدى المعروض هو
/// ما يرجعه الريبو (6 أشهر هنا)؛ العقد بلا معامل مدى، فالواجهة
/// تشتق المدى من `months.length`.
class FakeAnalyticsRepository implements AnalyticsRepository {
  FakeAnalyticsRepository([FakeDatabase? db]) : _db = db ?? FakeDatabase.instance;

  final FakeDatabase _db;

  Future<void> _delay() =>
      Future<void>.delayed(const Duration(milliseconds: 250));

  // الأقدم → الأحدث (6 أشهر تنتهي بـ monthStart).
  static const _collected = [3800.0, 4200.0, 4600.0, 5100.0, 4900.0, 5400.0];
  static const _rates = [88, 91, 89, 93, 90, 94];
  static const _overdue = [900.0, 1200.0, 800.0, 1500.0, 600.0, 1100.0];
  static const _newStudents = [2, 3, 1, 4, 2, 3];
  static const _cumulative = [17, 20, 21, 25, 27, 30];
  static const _markedPerMonth = 120;

  @override
  Future<AnalyticsData> fetch(
    String teacherId, {
    required String monthStart,
  }) async {
    await _delay();
    final end = DateTime.parse(monthStart);
    final months = <AnalyticsMonth>[];
    var totalCollected = 0.0;
    var totalAttended = 0;
    var totalMarked = 0;
    var currentOverdue = 0.0;
    for (var i = 0; i < 6; i++) {
      final m = DateTime(end.year, end.month - 5 + i, 1);
      final attended = (_markedPerMonth * _rates[i] / 100).round();
      totalCollected += _collected[i];
      totalAttended += attended;
      totalMarked += _markedPerMonth;
      currentOverdue += _overdue[i];
      months.add(
        AnalyticsMonth(
          month:
              '${m.year}-${m.month.toString().padLeft(2, '0')}-01',
          collected: _collected[i],
          attendanceRate: _rates[i].toDouble(),
          attended: attended,
          marked: _markedPerMonth,
          overdue: _overdue[i],
          newStudents: _newStudents[i],
          cumulativeStudents: _cumulative[i],
        ),
      );
    }
    final avgAttendance = totalMarked == 0
        ? null
        : (totalAttended / totalMarked * 1000).round() / 10;
    final groupNames = {for (final g in _db.groups) g.id: g.name};
    final insights = buildAnalyticsInsights(
      months: months,
      overdueByGroup: [
        AnalyticsTopGroup(
          name: groupNames['g1'] ?? '—',
          amount: 1500,
        ),
      ],
      absenceByGroup: [
        AnalyticsTopAbsence(name: groupNames['g2'] ?? '—', absences: 9),
      ],
      absenceByStudent: [
        AnalyticsTopAbsence(
          name: _db.students.isEmpty ? '—' : _db.students.first.name,
          absences: 6,
        ),
      ],
    );
    return AnalyticsData(
      months: months,
      totalCollected: totalCollected,
      avgAttendance: avgAttendance,
      currentOverdue: currentOverdue,
      activeStudents: _db.students.where((s) => !s.paused).length,
      hasAnyData: true,
      insights: insights,
    );
  }
}
