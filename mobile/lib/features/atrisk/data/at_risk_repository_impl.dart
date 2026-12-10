import 'package:mister/core/data/services.dart';
import 'package:mister/features/atrisk/data/at_risk_repository.dart';
import 'package:mister/features/atrisk/domain/models/at_risk.dart';
import 'package:mister/l10n/app_localizations.dart';

/// تنفيذ AtRiskRepository — مرآة `src/features/atrisk/api.ts` في
/// الويب حرفيًا على مساره الحي: شرائح قطاع الخطر من RPC
/// ‏`home_payload(p_teacher_id, p_today)` (مهاجرة 0095، علم
/// USE_HOME_PAYLOAD في الويب) والاشتقاق نفسه عميلًا فوقها —
/// سلسلة غياب متتالٍ ≥ 3 في أسوأ مجموعة، ومتأخرات ممتدة ≥ شهرين
/// (مالك فقط: الشريحة المالية لا تصل غير المالك خادميًا أصلًا،
/// والاشتقاق نفسه يُحجب هنا عند غير المالك كما في الويب)،
/// وإخفاء بعد آخر متابعة، والترتيب القانوني.
/// العقد يأخذ teacherId وحده: اليوم من ساعة الجهاز المحلية
/// (`todayStr` في الويب) والمالك = جلسة المستخدم هي المدرس نفسه
/// (تعريف الويب للدور وبوابة الـRPC الخادمية معًا).
/// أخطاء الخدمة تخرج AppError بمفتاح ARB أصلًا — لا خطأ خام.

/// عتبة الغياب المتتالي (حصص) — ABSENCE_STREAK_THRESHOLD في الويب.
const int absenceStreakThreshold = 3;

/// عتبة امتداد المتأخرات (شهور شاملة الطرفين) — OVERDUE_SPAN_THRESHOLD.
const int overdueSpanThreshold = 2;

/// علامة حصة مرتبة بترتيبها الفعلي — SessionMarkInput في الويب.
typedef SessionMarkInput = ({DateTime at, String? mark});

/// سلسلة الغياب المتتالي — `absenceStreakOf` في الويب حرفيًا:
/// نمشي من الأحدث للأقدم، نتخطى غير المُعلَّمة (لا تكسر)، ونقف
/// عند أول حالة غير غياب. lastAbsenceAt = ميعاد أحدث غياب في
/// السلسلة (null بلا سلسلة — الويب يستخدم 0).
({int streak, DateTime? lastAbsenceAt}) absenceStreakOf(
  List<SessionMarkInput> sessions,
) {
  var streak = 0;
  DateTime? lastAbsenceAt;
  for (var i = sessions.length - 1; i >= 0; i--) {
    final mark = sessions[i].mark;
    if (mark == null) continue;
    if (mark != 'a') break;
    streak += 1;
    lastAbsenceAt ??= sessions[i].at;
  }
  return (streak: streak, lastAbsenceAt: lastAbsenceAt);
}

/// فرق الشهور بين شهري 'YYYY-MM-DD' (أولهما) — `monthDiff` في الويب.
int monthDiff(String fromMonthStart, String toMonthStart) {
  final from = fromMonthStart.split('-');
  final to = toMonthStart.split('-');
  return (int.parse(to[0]) - int.parse(from[0])) * 12 +
      (int.parse(to[1]) - int.parse(from[1]));
}

/// بداية الشهر التالي لشهر 'YYYY-MM-DD' محليًا — `nextMonthStartTs`.
DateTime nextMonthStart(String monthStart) {
  final parts = monthStart.split('-');
  return DateTime(int.parse(parts[0]), int.parse(parts[1]) + 1, 1);
}

/// اشتقاق سبب المتأخرات لطالب من صفوف أرصدته المتأخرة (period_month
/// قبل الشهر الحالي ورصيد > 0 — الترشيح خادمي في الحمولة) —
/// `overdueDerivationOf` في الويب حرفيًا: الامتداد من أقدم شهر
/// متأخر حتى الشهر الحالي شاملاً الطرفين، وتحت العتبة null،
/// وeventAt أحدث لحظة «أصبح فيها جزء من الرصيد متأخرًا».
({int monthsSpan, double amount, DateTime eventAt})? overdueDerivationOf(
  List<({String invoiceId, String periodMonth, double balance})> rows,
  Map<String, DateTime> createdByInvoiceId,
  String currentMonth,
) {
  if (rows.isEmpty) return null;
  var oldest = rows.first.periodMonth;
  for (final r in rows) {
    if (r.periodMonth.compareTo(oldest) < 0) oldest = r.periodMonth;
  }
  final span = monthDiff(oldest, currentMonth) + 1;
  if (span < overdueSpanThreshold) return null;
  var amount = 0.0;
  DateTime? eventAt;
  for (final r in rows) {
    amount += r.balance;
    final created = createdByInvoiceId[r.invoiceId];
    final became = nextMonthStart(r.periodMonth);
    final at = created != null && created.isAfter(became) ? created : became;
    if (eventAt == null || at.isAfter(eventAt)) eventAt = at;
  }
  return (monthsSpan: span, amount: amount, eventAt: eventAt!);
}

/// هل تُخفي «آخر متابعة» الطالب؟ — `hiddenByFollowup` في الويب:
/// نعم فقط إن كانت أحدث من كل أحداث خطره الحالية أو مساوية لها.
bool hiddenByFollowup(List<DateTime> eventAts, DateTime? followedAt) {
  if (followedAt == null) return false;
  return eventAts.every((at) => !at.isAfter(followedAt));
}

/// الترتيب القانوني — `compareAtRisk` في الويب: عدد الأسباب أكثر
/// أولًا، ثم الغياب الأطول، ثم المتأخرات الأكبر، ثم الاسم.
/// الويب يقارن الاسم بـ`localeCompare(..., 'ar')`؛ دارت بلا
/// مقارنة locale عربية في المكتبة القياسية فالمقارنة بنقاط
/// الترميز (`compareTo`) — اختلاف مُسمّى في جسم الـPR.
int compareAtRisk(
  ({int reasonsCount, int absenceStreak, double overdueAmount, String name}) a,
  ({int reasonsCount, int absenceStreak, double overdueAmount, String name}) b,
) {
  final byReasons = b.reasonsCount.compareTo(a.reasonsCount);
  if (byReasons != 0) return byReasons;
  final byStreak = b.absenceStreak.compareTo(a.absenceStreak);
  if (byStreak != 0) return byStreak;
  final byAmount = b.overdueAmount.compareTo(a.overdueAmount);
  if (byAmount != 0) return byAmount;
  return a.name.compareTo(b.name);
}

class AtRiskRepositoryImpl implements AtRiskRepository {
  AtRiskRepositoryImpl(
    this._service,
    this._l10n, {
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final SupabaseService _service;
  final AppLocalizations _l10n;
  final DateTime Function() _now;

  /// 'YYYY-MM-DD' محلي — `todayStr` في الويب.
  String _todayStr() {
    final n = _now();
    final m = n.month.toString().padLeft(2, '0');
    final d = n.day.toString().padLeft(2, '0');
    return '${n.year}-$m-$d';
  }

  static List<Map<String, dynamic>> _rows(Object? value) =>
      (value as List? ?? const []).whereType<Map<String, dynamic>>().toList();

  static double _num(Object? value) =>
      value is num ? value.toDouble() : double.tryParse('$value') ?? 0;

  @override
  Future<List<AtRiskStudent>> fetch(String teacherId) async {
    final today = _todayStr();
    final currentMonth = '${today.substring(0, 7)}-01';
    final isOwner = _service.currentUserId == teacherId;
    final payload = await _service.rpc('home_payload', {
      'p_teacher_id': teacherId,
      'p_today': today,
    });
    final slice = (payload?['atrisk'] as Map?)?.cast<String, dynamic>() ??
        const <String, dynamic>{};

    final students = _rows(slice['students']);
    if (students.isEmpty) return const [];
    final studentById = {for (final s in students) s['id'] as String: s};
    final groupNameById = {
      for (final g in _rows(slice['groups']))
        g['id'] as String: g['name'] as String,
    };
    final sessions = _rows(slice['sessions']);
    final balRows = isOwner
        ? _rows(slice['overdue_balances'])
        : const <Map<String, dynamic>>[];
    final enrRows = _rows(slice['enrollments']);
    final attRows = _rows(slice['marks']);
    final invRows = _rows(slice['invoice_created']);

    final groupsByStudent = <String, List<String>>{};
    for (final row in enrRows) {
      groupsByStudent
          .putIfAbsent(row['student_id'] as String, () => [])
          .add(row['group_id'] as String);
    }

    // (أ) الغياب المتتالي: حصص ≤ اليوم غير الملغاة بترتيبها
    // الفعلي (الحمولة مرتبة session_date ثم start_time خادميًا).
    final absenceReasonByStudent = <String, AtRiskReason>{};
    if (sessions.isNotEmpty) {
      final sessionsByGroup = <String, List<Map<String, dynamic>>>{};
      for (final s in sessions) {
        sessionsByGroup.putIfAbsent(s['group_id'] as String, () => []).add(s);
      }
      final markBySessionStudent = <String, String>{
        for (final row in attRows)
          '${row['session_id']}|${row['student_id']}': row['status'] as String,
      };
      for (final st in students) {
        final studentId = st['id'] as String;
        for (final groupId in groupsByStudent[studentId] ?? const []) {
          final groupSessions = sessionsByGroup[groupId] ?? const [];
          final result = absenceStreakOf([
            for (final sess in groupSessions)
              (
                at: DateTime.parse(
                  '${sess['session_date']}T'
                  '${(sess['start_time'] as String).substring(0, 8)}',
                ),
                mark: markBySessionStudent['${sess['id']}|$studentId'],
              ),
          ]);
          if (result.streak >= absenceStreakThreshold) {
            final prev = absenceReasonByStudent[studentId];
            if (prev == null || result.streak > (prev.streak ?? 0)) {
              absenceReasonByStudent[studentId] = AtRiskReason(
                kind: AtRiskReasonKind.absence,
                eventAt: result.lastAbsenceAt!,
                streak: result.streak,
                groupName:
                    groupNameById[groupId] ?? _l10n.atrisk_api_group_fallback,
              );
            }
          }
        }
      }
    }

    // (ب) المتأخرات الممتدة — مالك فقط.
    final overdueReasonByStudent = <String, AtRiskReason>{};
    if (isOwner && balRows.isNotEmpty) {
      final createdById = {
        for (final r in invRows)
          r['id'] as String: DateTime.parse(r['created_at'] as String),
      };
      final byStudent = <String,
          List<({String invoiceId, String periodMonth, double balance})>>{};
      for (final row in balRows) {
        byStudent.putIfAbsent(row['student_id'] as String, () => []).add(
          (
            invoiceId: row['invoice_id'] as String,
            periodMonth: row['period_month'] as String,
            balance: _num(row['balance']),
          ),
        );
      }
      for (final entry in byStudent.entries) {
        if (!studentById.containsKey(entry.key)) continue;
        final derived =
            overdueDerivationOf(entry.value, createdById, currentMonth);
        if (derived == null) continue;
        overdueReasonByStudent[entry.key] = AtRiskReason(
          kind: AtRiskReasonKind.overdue,
          eventAt: derived.eventAt,
          monthsSpan: derived.monthsSpan,
          amount: derived.amount,
        );
      }
    }

    // دمج الأسباب + إخفاء المتابعة (الحمولة مرتبة followed_at
    // تنازليًا — أول صف لكل طالب هو آخر متابعة).
    final candidateIds = <String>{
      ...absenceReasonByStudent.keys,
      ...overdueReasonByStudent.keys,
    };
    if (candidateIds.isEmpty) return const [];
    final lastFollowByStudent = <String, DateTime>{};
    for (final row in _rows(slice['followups'])) {
      final studentId = row['student_id'] as String;
      if (!candidateIds.contains(studentId)) continue;
      lastFollowByStudent.putIfAbsent(
        studentId,
        () => DateTime.parse(row['followed_at'] as String),
      );
    }
    final contacts = <String, ({String? name, String? phone})>{
      for (final c in _rows(slice['guardian_contacts']))
        c['student_id'] as String: (
          name: c['name'] as String?,
          phone: c['phone'] as String?,
        ),
    };

    final result = <AtRiskStudent>[];
    for (final id in candidateIds) {
      final reasons = <AtRiskReason>[
        if (absenceReasonByStudent[id] != null) absenceReasonByStudent[id]!,
        if (overdueReasonByStudent[id] != null) overdueReasonByStudent[id]!,
      ];
      if (hiddenByFollowup(
        reasons.map((r) => r.eventAt).toList(),
        lastFollowByStudent[id],
      )) {
        continue;
      }
      final st = studentById[id]!;
      final ({String? name, String? phone})? contact = contacts[id];
      result.add(
        AtRiskStudent(
          studentId: id,
          studentName: st['name'] as String,
          studentCode: st['public_code'] as String? ?? '',
          phone: st['phone'] as String?,
          guardianName: st['guardian_name'] as String?,
          guardianPhone: st['guardian_phone'] as String?,
          reasons: reasons,
          absenceStreak: absenceReasonByStudent[id]?.streak ?? 0,
          overdueAmount: overdueReasonByStudent[id]?.amount ?? 0,
          contactName: contact?.name,
          contactPhone: contact?.phone,
        ),
      );
    }
    result.sort(
      (a, b) => compareAtRisk(
        (
          reasonsCount: a.reasons.length,
          absenceStreak: a.absenceStreak,
          overdueAmount: a.overdueAmount,
          name: a.studentName,
        ),
        (
          reasonsCount: b.reasons.length,
          absenceStreak: b.absenceStreak,
          overdueAmount: b.overdueAmount,
          name: b.studentName,
        ),
      ),
    );
    return result;
  }

  /// تسجيل «تمت المتابعة» — إدخال صف في at_risk_followups كما في
  /// `markAtRiskFollowedUp` في الويب. العقد لا يحمل userId ولا
  /// ملخص الأسباب: الفاعل من الجلسة وnote خالية — فجوة عقد
  /// مُسمّاة في جسم الـPR (الويب يخزن ملخص الأسباب نصًا).
  @override
  Future<void> markFollowedUp(String teacherId, String studentId) async {
    await _service.insertRow('at_risk_followups', {
      'teacher_id': teacherId,
      'student_id': studentId,
      'followed_by': _service.currentUserId,
      'note': null,
    });
  }
}
