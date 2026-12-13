import 'package:mister/core/data/services.dart';
import 'package:mister/features/assistant/data/assistant_service.dart';
import 'package:mister/features/groups/data/groups_repository.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/home/data/home_repository.dart';
import 'package:mister/features/home/domain/home_calc.dart';
import 'package:mister/features/schedule/data/schedule_repository.dart';
import 'package:mister/features/schedule/domain/models/session.dart';

/// تنفيذ HomeRepository — مرآة `src/features/home/api.ts` +
/// `hooks.ts` في الويب: مؤشرات ودلتات وأرصدة وعلامات من حمولة
/// `home_payload` الواحدة (مهاجرة 0095 — شرائح المال محجوبة
/// خادميًا عن المساعد)، وحصص اليوم وغدًا بعد ضمان التوليد
/// (فشله لا يمنع القراءة — `useUpcomingSessions` في الويب)،
/// ومجموعات المدرس لأسماء/قاعات الحصص وخطوة البدء.
class HomeRepositoryImpl implements HomeRepository {
  HomeRepositoryImpl(
    this._service,
    this._schedule,
    this._groups,
    this._assistant,
  );

  final SupabaseService _service;
  final ScheduleRepository _schedule;
  final GroupsRepository _groups;
  final AssistantService _assistant;

  @override
  Future<HomeSnapshot> load(
    String teacherId, {
    required bool isOwner,
    required bool includeChannels,
    required DateTime now,
  }) async {
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));

    // الحمولة والمجموعات والحصص بالتوازي — خطافات الويب تنطلق معًا
    // عند الفتح وتتشارك نداء الحمولة الواحد.
    final payloadFuture = _fetchPayload(teacherId, today);
    final groupsFuture = _groups.list(teacherId);
    final sessionsFuture = _fetchSessions(teacherId, today, tomorrow);
    final payload = await payloadFuture;
    final groups = await groupsFuture;
    final rawSessions = await sessionsFuture;

    final sessions = _withGroups(rawSessions, groups);
    final todayIds = [
      for (final s in sessions)
        if (_sameDay(s.session.sessionDate, today)) s.session.id,
    ];
    final progress = _progressFromPayload(payload, todayIds);

    TeacherChannels? channels;
    if (includeChannels) {
      channels = await _fetchChannels(teacherId, payload);
    }

    final monthPayments = payload['month_payments'] as Map?;
    final deltas = (payload['deltas'] as Map?) ?? const {};
    return HomeSnapshot(
      activeStudentsCount: _int(payload['active_students_count']),
      monthAttendance: _attendance(payload['month_attendance']),
      anyAttendanceCount: _int(payload['any_attendance_count']),
      deltas: HomeDeltas(
        attPrev: _attendance(deltas['att_prev']),
        joinsCur: _int(deltas['joins_cur']),
        joinsPrev: _int(deltas['joins_prev']),
        collectedPrev: _doubleOrNull(deltas['collected_prev']),
      ),
      collectedMonth: monthPayments == null
          ? null
          : _double(monthPayments['collected_month']),
      collectedToday: monthPayments == null
          ? null
          : _double(monthPayments['collected_today']),
      invoiceBalances: [
        for (final row in (payload['invoice_balances'] as List?) ?? const [])
          if (row is Map)
            HomeInvoiceBalance(
              periodMonth: row['period_month']?.toString() ?? '',
              total: _double(row['total']),
              balance: _double(row['balance']),
            ),
      ],
      sessions: sessions,
      groups: groups,
      progress: progress,
      progressError: progress == null,
      channels: channels,
    );
  }

  @override
  Future<HomeProgress> loadProgress(
    String teacherId, {
    required List<String> sessionIds,
    required List<String> groupIds,
  }) async {
    // إعادة المحاولة الموجهة: نفس شرائح الحمولة التي تقرأها
    // خطافات الويب (fetchPayloadAttendanceForSessions /
    // fetchPayloadActiveCountsByGroup) — نداء حمولة واحد.
    final payload = await _fetchPayload(teacherId, DateTime.now());
    final progress = _progressFromPayload(payload, sessionIds);
    if (progress == null) {
      throw StateError('home_payload progress slices missing');
    }
    return progress;
  }

  Future<Map<String, dynamic>> _fetchPayload(
    String teacherId,
    DateTime today,
  ) async {
    final data = await _service.rpc('home_payload', {
      'p_teacher_id': teacherId,
      'p_today': homeDateStr(today),
    });
    return data ?? const {};
  }

  /// حصص اليوم وغدًا — قبل القراءة ضمان توليد نافذة الجدول؛
  /// فشل التوليد خطوة مساعدة لا تكسر القراءة (الويب يسجّله
  /// ويعرض الموجود). عقد فلاتر على main بلا `p_months` بعد
  /// (يصل مع D132-ب) — التوليد الخادمي الافتراضي يغطي النافذة.
  Future<List<Session>> _fetchSessions(
    String teacherId,
    DateTime today,
    DateTime tomorrow,
  ) async {
    try {
      await _schedule.generateTeacherSessions(teacherId);
    } catch (_) {
      // توليد مساعد — نعرض ما هو موجود في الجدول على أي حال.
    }
    final sessions =
        await _schedule.sessionsInRange(teacherId, today, tomorrow);
    sessions.sort((a, b) {
      final byDate = a.sessionDate.compareTo(b.sessionDate);
      return byDate != 0 ? byDate : a.startTime.compareTo(b.startTime);
    });
    return sessions;
  }

  /// إرفاق اسم المجموعة وقاعتها واستبعاد حصص المجموعات المؤرشفة
  /// (MR-D17) وما قبل يوم إنشاء مجموعتها (MR-D25) — مرآة
  /// `fetchSessionsInRange` في الويب.
  List<HomeSession> _withGroups(List<Session> sessions, List<Group> groups) {
    final byId = {for (final g in groups) g.id: g};
    final out = <HomeSession>[];
    for (final s in sessions) {
      final group = byId[s.groupId];
      if (group != null && group.archivedAt != null) continue;
      if (group != null &&
          _dateOnly(s.sessionDate).isBefore(_cairoDateOnly(group.createdAt))) {
        continue;
      }
      out.add(
        HomeSession(
          session: s,
          groupName: group?.name ?? '—',
          groupRoom: group?.room,
        ),
      );
    }
    return out;
  }

  /// شرائح تقدم التحضير من الحمولة — null عند غيابها (شيب خطأ
  /// قابل لإعادة المحاولة في بطاقة الحصة، كما الويب).
  HomeProgress? _progressFromPayload(
    Map<String, dynamic> payload,
    List<String> todaySessionIds,
  ) {
    final counts = payload['group_active_counts'];
    final marks = payload['sessions_2d_marks'];
    if (counts is! Map || marks is! List) return null;
    final wanted = todaySessionIds.toSet();
    final markedBySession = <String, int>{};
    for (final row in marks) {
      if (row is! Map) continue;
      final sessionId = row['session_id']?.toString();
      if (sessionId == null || !wanted.contains(sessionId)) continue;
      if (row['status'] != null) {
        markedBySession[sessionId] = (markedBySession[sessionId] ?? 0) + 1;
      }
    }
    return HomeProgress(
      activeCountsByGroup: {
        for (final entry in counts.entries)
          entry.key.toString(): _int(entry.value),
      },
      markedBySession: markedBySession,
    );
  }

  /// قنوات خطوة البدء — `fetchTeacherChannels` في الويب: تهيئة
  /// واتساب من عدّ الحمولة، وحالة مفتاح المساعد بأفضل جهد
  /// (تعذّرها = «غير مُعدّ» بلا كسر للخطوة).
  Future<TeacherChannels?> _fetchChannels(
    String teacherId,
    Map<String, dynamic> payload,
  ) async {
    var keySet = false;
    try {
      keySet = (await _assistant.keyStatus(teacherId)).isSet;
    } catch (_) {
      keySet = false;
    }
    return TeacherChannels(
      whatsappAvailable: true,
      assistantKeyAvailable: true,
      whatsappConfigured: _int(payload['whatsapp_config_count']) > 0,
      assistantKeySet: keySet,
    );
  }

  static HomeAttendance _attendance(Object? raw) {
    final Map<dynamic, dynamic> map = raw is Map ? raw : const {};
    return HomeAttendance(
      marked: _int(map['marked']),
      attended: _int(map['attended']),
    );
  }

  static int _int(Object? value) => switch (value) {
        final num n => n.toInt(),
        final String s => int.tryParse(s) ?? 0,
        _ => 0,
      };

  static double _double(Object? value) => switch (value) {
        final num n => n.toDouble(),
        final String s => double.tryParse(s) ?? 0,
        _ => 0,
      };

  static double? _doubleOrNull(Object? value) =>
      value == null ? null : _double(value);

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  /// تاريخ لحظة بتوقيت Africa/Cairo — `cairoDateStr` في الويب:
  /// مصر UTC+2، وصيفًا UTC+3 من آخر جمعة في أبريل لآخر خميس في
  /// أكتوبر (من 2023). المقارنة بيوم الإنشاء فقط (MR-D25).
  static DateTime _cairoDateOnly(DateTime instant) {
    final utc = instant.toUtc();
    final offset = _cairoOffsetHours(utc);
    final cairo = utc.add(Duration(hours: offset));
    return DateTime(cairo.year, cairo.month, cairo.day);
  }

  static int _cairoOffsetHours(DateTime utc) {
    if (utc.year < 2023) return 2;
    final dstStart = _lastWeekdayOfMonth(utc.year, 4, DateTime.friday);
    final dstEnd = _lastWeekdayOfMonth(utc.year, 10, DateTime.thursday);
    final inDst = !utc.isBefore(dstStart) && utc.isBefore(dstEnd);
    return inDst ? 3 : 2;
  }

  static DateTime _lastWeekdayOfMonth(int year, int month, int weekday) {
    var day = DateTime.utc(year, month + 1, 0);
    while (day.weekday != weekday) {
      day = day.subtract(const Duration(days: 1));
    }
    return day;
  }
}
