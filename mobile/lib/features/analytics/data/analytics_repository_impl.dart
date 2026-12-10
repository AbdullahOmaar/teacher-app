import 'package:mister/core/data/services.dart';
import 'package:mister/features/analytics/data/analytics_repository.dart';
import 'package:mister/features/analytics/domain/models/analytics.dart';
import 'package:mister/l10n/app_localizations.dart';

/// تنفيذ AnalyticsRepository — مرآة `src/features/analytics/api.ts`
/// في الويب حرفيًا: التحصيل من view ‏`monthly_profit` (نفس أعمدة
/// `fetchMonthlyProfit`)، ونسبة الحضور من صفوف attendance
/// المسجلة مربوطة بـ`sessions!inner(session_date, group_id)`
/// (p/l/m حضور)، والمتأخرات من `invoice_balances` (أرصدة موجبة
/// حسب period_month والمجموعة)، ونمو الطلاب من `students`،
/// وأسماء المجموعات للرؤى — كلها مصفّحة 1000 صف/صفحة كما في
/// `fetchAllPages` حتى لا يقتطع حد PostgREST الافتراضي صامتًا.
/// فجوة عقد مُسمّاة: الويب يأخذ مدى (3/6/12) منتهيًا بشهر اليوم؛
/// العقد هنا يأخذ `monthStart` وحده بلا مدى — التنفيذ يرجع ستة
/// أشهر منتهية بـ`monthStart` (نفس ما يرجعه الـFake وما تشتق
/// الواجهة المدى منه عبر months.length).
/// أخطاء الخدمة تخرج AppError بمفتاح ARB أصلًا — لا خطأ خام.
class AnalyticsRepositoryImpl implements AnalyticsRepository {
  AnalyticsRepositoryImpl(this._service, this._l10n);

  final SupabaseService _service;
  final AppLocalizations _l10n;

  /// حجم صفحة التصفح — PAGE في الويب.
  static const int pageSize = 1000;

  /// عدد شهور المدى الثابت (انظر فجوة العقد في الترويسة).
  static const int rangeMonths = 6;

  static const String profitCols =
      'teacher_id, month, collected, expenses, center_share_amount, '
      'net_profit';

  static double _num(Object? value) =>
      value is num ? value.toDouble() : double.tryParse('$value') ?? 0;

  /// نسبة الحضور % برقم عشري واحد — `attendanceRatePct` في الويب:
  /// null بلا تسجيلات (فجوة صادقة، لا صفر مضلّل).
  static double? attendanceRatePct(int attended, int marked) =>
      marked > 0 ? (attended / marked * 1000).round() / 10 : null;

  /// جلب مصفّح — `fetchAllPages` في الويب: نلف حتى صفحة ناقصة.
  Future<List<Map<String, dynamic>>> _fetchAllPages(
    Future<List<Map<String, dynamic>>> Function(int from, int to) fetchPage,
  ) async {
    final out = <Map<String, dynamic>>[];
    for (var from = 0;; from += pageSize) {
      final page = await fetchPage(from, from + pageSize - 1);
      out.addAll(page);
      if (page.length < pageSize) return out;
    }
  }

  @override
  Future<AnalyticsData> fetch(
    String teacherId, {
    required String monthStart,
  }) async {
    final anchor = DateTime.parse(monthStart);
    final months = <String>[
      for (var back = rangeMonths - 1; back >= 0; back--)
        _monthStr(DateTime(anchor.year, anchor.month - back, 1)),
    ];
    final firstMonth = months.first;
    final lastMonth = months.last;
    final lastParts = lastMonth.split('-');
    final lastDay = DateTime(
      int.parse(lastParts[0]),
      int.parse(lastParts[1]) + 1,
      0,
    ).day;
    final lastMonthEnd =
        '${lastMonth.substring(0, 7)}-${lastDay.toString().padLeft(2, '0')}';

    final results = await Future.wait([
      // التحصيل الشهري — fetchMonthlyProfit في الويب (month تنازليًا).
      _service.selectFiltered(
        'monthly_profit',
        columns: profitCols,
        filters: {'teacher_id': teacherId},
        orderBy: const [(column: 'month', ascending: false)],
      ),
      // حضور المدى مربوطًا بتاريخ الحصة ومجموعتها — مصفّحًا.
      _fetchAllPages(
        (from, to) => _service.selectFiltered(
          'attendance',
          columns: 'status, student_id, sessions!inner(session_date, group_id)',
          filters: {'teacher_id': teacherId},
          notNullColumns: const ['status'],
          gteFilters: {'sessions.session_date': firstMonth},
          lteFilters: {'sessions.session_date': lastMonthEnd},
          orderBy: const [
            (column: 'session_id', ascending: true),
            (column: 'student_id', ascending: true),
          ],
          rangeFrom: from,
          rangeTo: to,
        ),
      ),
      // كل أرصدة الفواتير — مصفّحة بترتيب invoice_id.
      _fetchAllPages(
        (from, to) => _service.selectPaged(
          'invoice_balances',
          columns: 'period_month, balance, group_id',
          filters: {'teacher_id': teacherId},
          orderColumn: 'invoice_id',
          from: from,
          to: to,
        ),
      ),
      // كل الطلاب الخفيفين — مصفّحين بترتيب id.
      _fetchAllPages(
        (from, to) => _service.selectPaged(
          'students',
          columns: 'id, name, created_at, paused',
          filters: {'teacher_id': teacherId},
          orderColumn: 'id',
          from: from,
          to: to,
        ),
      ),
      // أسماء المجموعات لتسمية الرؤى.
      _service.selectUnordered(
        'groups',
        columns: 'id, name',
        filters: {'teacher_id': teacherId},
      ),
    ]);
    final profitRows = results[0];
    final attendanceRows = results[1];
    final balances = results[2];
    final students = results[3];
    final groupNames = {
      for (final g in results[4]) g['id'] as String: g['name'] as String,
    };

    // تجميع الحضور شهريًا + غيابات المجموعات/الطلاب للرؤى.
    final attendanceByMonth = <String, ({int marked, int attended})>{};
    final absenceByGroup = <String, int>{};
    final absenceByStudent = <String, int>{};
    for (final r in attendanceRows) {
      final session = (r['sessions'] as Map?)?.cast<String, dynamic>();
      final date = session?['session_date'] as String?;
      final status = r['status'] as String?;
      if (date == null || status == null) continue;
      final key = '${date.substring(0, 7)}-01';
      final agg = attendanceByMonth[key] ?? (marked: 0, attended: 0);
      attendanceByMonth[key] = (
        marked: agg.marked + 1,
        attended: agg.attended +
            (status == 'p' || status == 'l' || status == 'm' ? 1 : 0),
      );
      if (status == 'a') {
        final groupId = session?['group_id'] as String?;
        if (groupId != null) {
          absenceByGroup[groupId] = (absenceByGroup[groupId] ?? 0) + 1;
        }
        final studentId = r['student_id'] as String;
        absenceByStudent[studentId] = (absenceByStudent[studentId] ?? 0) + 1;
      }
    }

    final profitByMonth = {
      for (final r in profitRows) r['month'] as String: _num(r['collected']),
    };
    final overdueByMonth = <String, double>{};
    final overdueByGroupId = <String, double>{};
    var currentOverdue = 0.0;
    for (final b in balances) {
      final balance = _num(b['balance']);
      if (balance > 0) {
        currentOverdue += balance;
        final periodMonth = b['period_month'] as String? ?? '';
        final groupId = b['group_id'] as String? ?? '';
        overdueByMonth[periodMonth] =
            (overdueByMonth[periodMonth] ?? 0) + balance;
        overdueByGroupId[groupId] = (overdueByGroupId[groupId] ?? 0) + balance;
      }
    }

    String createdMonthOf(Map<String, dynamic> s) =>
        '${(s['created_at'] as String).substring(0, 7)}-01';
    final newByMonth = <String, int>{};
    for (final s in students) {
      final key = createdMonthOf(s);
      newByMonth[key] = (newByMonth[key] ?? 0) + 1;
    }
    final activeStudents = students.where((s) => s['paused'] != true).length;

    var totalCollected = 0.0;
    var totalMarked = 0;
    var totalAttended = 0;
    final monthRows = <AnalyticsMonth>[
      for (final month in months)
        () {
          final collected = profitByMonth[month] ?? 0;
          final agg = attendanceByMonth[month];
          final marked = agg?.marked ?? 0;
          final attended = agg?.attended ?? 0;
          totalCollected += collected;
          totalMarked += marked;
          totalAttended += attended;
          return AnalyticsMonth(
            month: month,
            collected: collected,
            attendanceRate: attendanceRatePct(attended, marked),
            attended: attended,
            marked: marked,
            overdue: overdueByMonth[month] ?? 0,
            newStudents: newByMonth[month] ?? 0,
            cumulativeStudents: students
                .where((s) => createdMonthOf(s).compareTo(month) <= 0)
                .length,
          );
        }(),
    ];

    final hasAnyData = students.isNotEmpty ||
        balances.isNotEmpty ||
        profitRows.isNotEmpty ||
        totalMarked > 0;

    final studentNames = {
      for (final s in students) s['id'] as String: s['name'] as String,
    };
    final insights = buildAnalyticsInsights(
      months: monthRows,
      overdueByGroup: [
        for (final entry in overdueByGroupId.entries)
          AnalyticsTopGroup(
            name: groupNames[entry.key] ?? _l10n.common_group_fallback,
            amount: entry.value,
          ),
      ],
      absenceByGroup: [
        for (final entry in absenceByGroup.entries)
          AnalyticsTopAbsence(
            name: groupNames[entry.key] ?? _l10n.common_group_fallback,
            absences: entry.value,
          ),
      ],
      absenceByStudent: [
        for (final entry in absenceByStudent.entries)
          AnalyticsTopAbsence(
            name: studentNames[entry.key] ?? _l10n.analytics_fallback_student,
            absences: entry.value,
          ),
      ],
    );

    return AnalyticsData(
      months: monthRows,
      totalCollected: totalCollected,
      avgAttendance: attendanceRatePct(totalAttended, totalMarked),
      currentOverdue: currentOverdue,
      activeStudents: activeStudents,
      hasAnyData: hasAnyData,
      insights: insights,
    );
  }

  static String _monthStr(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-01';
}
