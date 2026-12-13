import 'package:mister/core/data/services.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/features/atrisk/domain/whatsapp.dart';
import 'package:mister/features/grades/domain/models/assessment.dart';
import 'package:mister/features/notifications/data/notifications_repository.dart';
import 'package:mister/features/notifications/domain/models/alert.dart';
import 'package:mister/l10n/app_localizations.dart';

/// تنفيذ NotificationsRepository — مرآة `src/features/notifications/api.ts`
/// في الويب حرفيًا على مساره الحي: شرائح الأقسام السبعة من RPC
/// ‏`alerts_payload(p_teacher_id, p_today)` (مهاجرة 0095، علم
/// USE_ALERTS_PAYLOAD في الويب) والاشتقاق نفسه عميلًا فوقها
/// بالترتيب القانوني att ← absence ← prepaid ← fin ← grade ←
/// proof ← backup، وبنفس العتبات والنصوص (مفاتيح ARB نفسها —
/// النص يُبنى هنا كما يبنيه الويب بـt()).
/// العقد يأخذ teacherId وحده: اليوم من ساعة الجهاز المحلية
/// (`todayStr` في الويب) والمالك = جلسة المستخدم هي المدرس نفسه
/// (تعريف الويب للدور) — فأقسام fin/proof/backup تُشتق للمالك
/// فقط، وشرائحها المالية لا تصل غير المالك خادميًا أصلًا. بذلك
/// تُغلق فجوة العقد الموثقة في الواجهة بلا تغيير العقد.
/// أخطاء الخدمة تخرج AppError بمفتاح ARB أصلًا — لا خطأ خام.

/// عتبة الغياب المتكرر ونافذته — ABSENCE_THRESHOLD/WINDOW في الويب.
const int absenceAlertThreshold = 3;
const int absenceAlertWindowDays = 30;

/// باقي باقة طالب — `prepaidLeft` في الويب: prepaid − الحضور
/// الفعلي (p/l/m) بحد أدنى صفر.
int prepaidLeft(int prepaidSessions, int usedCount) {
  final left = prepaidSessions - usedCount;
  return left < 0 ? 0 : left;
}

/// تصنيف عرض تنبيه الباقة — `prepaidZone` في الويب: نفدت = فردي
/// عاجل، باقٍ ≤ 25% = ملخّص مجموعة، فوق ذلك لا تنبيه.
enum PrepaidZone { urgent, follow }

PrepaidZone? prepaidZone(int left, int prepaid) {
  if (left <= 0) return PrepaidZone.urgent;
  if (prepaid > 0 && left / prepaid <= 0.25) return PrepaidZone.follow;
  return null;
}

/// تاريخ لحظة بتوقيت Africa/Cairo 'YYYY-MM-DD' — `cairoDateStr`
/// في الويب (Intl بـtimeZone Africa/Cairo). دارت بلا قاعدة مناطق
/// زمنية في المكتبة القياسية، فالقاعدة المصرية مطبقة صراحة:
/// UTC+2 شتاءً وUTC+3 صيفًا من آخر جمعة في أبريل (00:00 محلي)
/// لآخر خميس في أكتوبر (24:00 محلي) — نظام التوقيت الصيفي
/// المصري منذ 2023.
String cairoDateStr(DateTime instant) {
  final utc = instant.toUtc();
  final offset = _cairoOffsetHours(utc);
  final cairo = utc.add(Duration(hours: offset));
  final m = cairo.month.toString().padLeft(2, '0');
  final d = cairo.day.toString().padLeft(2, '0');
  return '${cairo.year}-$m-$d';
}

int _cairoOffsetHours(DateTime utc) {
  // بداية الصيفي: آخر جمعة أبريل 00:00 بتوقيت الشتاء (UTC+2)
  // = الخميس السابق 22:00 UTC. نهايته: آخر خميس أكتوبر 24:00
  // بتوقيت الصيف (UTC+3) = الخميس نفسه 21:00 UTC.
  final start = _lastWeekdayOfMonth(utc.year, 4, DateTime.friday)
      .subtract(const Duration(hours: 2));
  final end = _lastWeekdayOfMonth(utc.year, 10, DateTime.thursday)
      .add(const Duration(hours: 21));
  return !utc.isBefore(start) && utc.isBefore(end) ? 3 : 2;
}

DateTime _lastWeekdayOfMonth(int year, int month, int weekday) {
  var day = DateTime.utc(year, month + 1, 0);
  while (day.weekday != weekday) {
    day = day.subtract(const Duration(days: 1));
  }
  return day;
}

/// حصة قبل يوم إنشاء مجموعتها — `isSessionBeforeGroupCreation`
/// في الويب: بلا تاريخ إنشاء لا يُخفى شيء.
bool isSessionBeforeGroupCreation(
  String sessionDate,
  String? groupCreatedAt,
) {
  if (groupCreatedAt == null) return false;
  return sessionDate.compareTo(cairoDateStr(DateTime.parse(groupCreatedAt))) <
      0;
}

/// طالب جهة اتصال — ContactStudent في الويب مسطّحًا.
typedef _ContactStudent = ({
  String id,
  String name,
  String publicCode,
  String? phone,
  String? guardianName,
  String? guardianPhone,
  bool paused,
});

class NotificationsRepositoryImpl implements NotificationsRepository {
  NotificationsRepositoryImpl(
    this._service,
    this._l10n, {
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final SupabaseService _service;
  final AppLocalizations _l10n;
  final DateTime Function() _now;

  static List<Map<String, dynamic>> _rows(Object? value) =>
      (value as List? ?? const []).whereType<Map<String, dynamic>>().toList();

  static double _num(Object? value) =>
      value is num ? value.toDouble() : double.tryParse('$value') ?? 0;

  static int _int(Object? value) => _num(value).toInt();

  /// "HH:MM:SS" ← "HH:MM" — `shortTime` في الويب (slice آمن).
  static String _shortTime(String time) =>
      time.length <= 5 ? time : time.substring(0, 5);

  /// مبلغ بصيغة الويب — `formatMoney`: تجميع آلاف en-US داخل
  /// قالب `format_money_amount` («1,500 ج»).
  String _formatMoney(double value) {
    final amount = value.isFinite ? value : 0.0;
    final sign = amount < 0 ? '-' : '';
    final abs = amount.abs();
    final intPart = abs.truncate();
    var fraction = (abs - intPart).toStringAsFixed(3).substring(2);
    fraction = fraction.replaceAll(RegExp(r'0+$'), '');
    final grouped = intPart.toString().replaceAllMapped(
          RegExp(r'(\d)(?=(\d{3})+$)'),
          (m) => '${m[1]},',
        );
    final text = fraction.isEmpty ? '$sign$grouped' : '$sign$grouped.$fraction';
    return _l10n.format_money_amount(text);
  }

  /// حلّ ولي الأمر — `resolveGuardian` في الويب: جهة الاتصال
  /// المرتبطة أولًا، ثم guardian_name/‏phone، ثم هاتف الطالب؛
  /// والاسم الاحتياطي «ولي أمر {الاسم الأول}».
  ({String name, String? phone}) _resolveGuardian(
    _ContactStudent student,
    ({String? name, String? phone})? contact,
  ) {
    final firstName = student.name.trim().split(RegExp(r'\s+')).first;
    final name = contact?.name ??
        ((student.guardianName?.trim().isNotEmpty ?? false)
            ? student.guardianName!
            : _l10n.attendance_guardian_fallback(firstName).trim());
    final phone = contact?.phone ?? student.guardianPhone ?? student.phone;
    return (name: name, phone: phone);
  }

  /// رابط واتساب برسالة مبنية من اسم ولي الأمر الفعّال — `waUrlFor`.
  String? _waUrlFor(
    _ContactStudent student,
    ({String? name, String? phone})? contact,
    String Function(String guardianName) buildMessage,
  ) {
    final resolved = _resolveGuardian(student, contact);
    final base = buildWaLink(resolved.phone);
    if (base == null) return null;
    return '$base?text=${Uri.encodeComponent(buildMessage(resolved.name))}';
  }

  @override
  Future<List<AlertItem>> alerts(String teacherId) async {
    final now = _now();
    final today = '${now.year}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    final isOwner = _service.currentUserId == teacherId;
    final payload = await _service.rpc('alerts_payload', {
      'p_teacher_id': teacherId,
      'p_today': today,
    });
    final p = payload ?? const <String, dynamic>{};

    final groupNameById = {
      for (final g in _rows(p['groups']))
        g['id'] as String: g['name'] as String,
    };
    final contactStudents = <String, _ContactStudent>{
      for (final r in _rows(p['contact_students']))
        r['id'] as String: (
          id: r['id'] as String,
          name: r['name'] as String,
          publicCode: r['public_code'] as String? ?? '',
          phone: r['phone'] as String?,
          guardianName: r['guardian_name'] as String?,
          guardianPhone: r['guardian_phone'] as String?,
          paused: r['paused'] == true,
        ),
    };
    final guardianContacts = <String, ({String? name, String? phone})>{};
    for (final c in _rows(p['guardian_contacts'])) {
      guardianContacts.putIfAbsent(
        c['student_id'] as String,
        () => (name: c['name'] as String?, phone: c['phone'] as String?),
      );
    }

    return [
      ..._attSection(p),
      ..._absenceSection(p, contactStudents, guardianContacts),
      ..._prepaidSection(p, guardianContacts),
      if (isOwner)
        ..._finSection(p, contactStudents, guardianContacts, groupNameById),
      ..._gradeSection(p, contactStudents, guardianContacts, groupNameById),
      if (isOwner) ..._proofSection(p),
      if (isOwner) ..._backupSection(p, now),
    ];
  }

  /// att: حصص اليوم المجدولة فيها طلاب نشطون بلا حالة مسجلة.
  List<AlertItem> _attSection(Map<String, dynamic> p) {
    final section = <AlertItem>[];
    final todaySessions = _rows(p['today_sessions'])
        .where(
          (row) => !isSessionBeforeGroupCreation(
            row['session_date'] as String,
            row['group_created_at'] as String?,
          ),
        )
        .where((row) => row['status'] == 'scheduled')
        .toList();
    if (todaySessions.isEmpty) return section;
    final activeCounts =
        (p['group_active_counts'] as Map?)?.cast<String, dynamic>() ?? const {};
    final markedBySession = <String, int>{};
    for (final m in _rows(p['today_marks'])) {
      if (m['status'] != null) {
        final sessionId = m['session_id'] as String;
        markedBySession[sessionId] = (markedBySession[sessionId] ?? 0) + 1;
      }
    }
    for (final s in todaySessions) {
      final total = _int(activeCounts[s['group_id']]);
      final unmarked = total - (markedBySession[s['id']] ?? 0);
      if (total > 0 && unmarked > 0) {
        final groupName = s['group_name'] as String? ?? '—';
        section.add(
          AlertItem(
            kind: AlertKind.att,
            text: _l10n.notifications_alert_att_text(unmarked, groupName),
            to: '/attendance?session=${s['id']}',
            groupName: groupName,
            detail: _l10n.notifications_alert_att_detail(
              '${_int(s['duration_minutes'])}',
              _shortTime(s['start_time'] as String? ?? ''),
            ),
          ),
        );
      }
    }
    return section;
  }

  /// absence: غياب متكرر ≥ 3 في آخر 30 يومًا لطالب نشط، الأعلى أولًا.
  List<AlertItem> _absenceSection(
    Map<String, dynamic> p,
    Map<String, _ContactStudent> contactStudents,
    Map<String, ({String? name, String? phone})> guardianContacts,
  ) {
    final section = <AlertItem>[];
    final counts =
        (p['absence_counts'] as Map?)?.cast<String, dynamic>() ?? const {};
    final repeatIds = counts.entries
        .map((e) => (id: e.key, n: _int(e.value)))
        .where((e) => e.n >= absenceAlertThreshold)
        .toList()
      ..sort((a, b) => b.n.compareTo(a.n));
    for (final entry in repeatIds) {
      final st = contactStudents[entry.id];
      if (st == null || st.paused) continue;
      final n = entry.n;
      section.add(
        AlertItem(
          kind: AlertKind.absence,
          text: _l10n.notifications_alert_absence_text(
            n,
            '$absenceAlertWindowDays',
            st.name,
          ),
          to: '/students/${entry.id}',
          studentId: entry.id,
          studentName: st.name,
          detail: _l10n.notifications_alert_absence_detail,
          waUrl: _waUrlFor(
            st,
            guardianContacts[entry.id],
            (g) => _l10n.notifications_alert_absence_wa(
              n,
              '$absenceAlertWindowDays',
              g,
              st.name,
            ),
          ),
        ),
      );
    }
    return section;
  }

  /// prepaid: نفدت = فردي عاجل؛ باقٍ ≤ 25% = ملخّص واحد لكل مجموعة.
  List<AlertItem> _prepaidSection(
    Map<String, dynamic> p,
    Map<String, ({String? name, String? phone})> guardianContacts,
  ) {
    final section = <AlertItem>[];
    final rows = _rows(p['prepaid_enrollments']);
    if (rows.isEmpty) return section;
    final used = <String, int>{
      for (final u in _rows(p['prepaid_used_counts']))
        '${u['student_id']}|${u['group_id']}': _int(u['n']),
    };
    final followByGroup =
        <String, ({String groupName, List<AlertPrepaidMember> members})>{};
    for (final r in rows) {
      final prepaid = _int(r['prepaid_sessions']);
      final left = prepaidLeft(
        prepaid,
        used['${r['student_id']}|${r['group_id']}'] ?? 0,
      );
      final zone = prepaidZone(left, prepaid);
      if (zone == null) continue;
      final groupName =
          r['group_name'] as String? ?? _l10n.common_group_fallback;
      final st = (
        id: r['student_id'] as String,
        name: r['student_name'] as String? ?? '—',
        publicCode: r['student_public_code'] as String? ?? '',
        phone: r['student_phone'] as String?,
        guardianName: r['student_guardian_name'] as String?,
        guardianPhone: r['student_guardian_phone'] as String?,
        paused: false,
      );
      if (zone == PrepaidZone.urgent) {
        section.add(
          AlertItem(
            kind: AlertKind.prepaid,
            text: _l10n.notifications_alert_prepaid_depleted(
              groupName,
              st.name,
            ),
            to: '/students/${r['student_id']}',
            studentId: r['student_id'] as String,
            studentName: st.name,
            groupName: groupName,
            waUrl: _waUrlFor(
              st,
              guardianContacts[st.id],
              (g) => _l10n.notifications_alert_prepaid_depleted_wa(
                groupName,
                g,
                st.name,
              ),
            ),
          ),
        );
      } else {
        final entry = followByGroup.putIfAbsent(
          r['group_id'] as String,
          () => (groupName: groupName, members: <AlertPrepaidMember>[]),
        );
        entry.members.add(
          AlertPrepaidMember(
            studentId: st.id,
            studentName: st.name,
            left: left,
            prepaid: prepaid,
            waUrl: _waUrlFor(
              st,
              guardianContacts[st.id],
              (g) => _l10n.notifications_alert_prepaid_low_wa(
                groupName,
                g,
                '$left',
                st.name,
              ),
            ),
          ),
        );
      }
    }
    for (final entry in followByGroup.entries) {
      // الويب يرتب الأعضاء: المتبقي تصاعديًا ثم الاسم
      // بـlocaleCompare('ar')؛ دارت compareTo (اختلاف مُسمّى).
      entry.value.members.sort((a, b) {
        final byLeft = a.left.compareTo(b.left);
        return byLeft != 0 ? byLeft : a.studentName.compareTo(b.studentName);
      });
      section.add(
        AlertItem(
          kind: AlertKind.prepaid,
          text: _l10n.notifications_alert_prepaid_summary(
            entry.value.members.length,
            entry.value.groupName,
          ),
          to: '/students?group=${entry.key}',
          groupName: entry.value.groupName,
          detail: _l10n.notifications_alert_prepaid_summary_detail,
          prepaidMembers: entry.value.members,
        ),
      );
    }
    return section;
  }

  /// fin (مالك فقط): طالب نشط رصيده > 0 مع فواتيره المستحقة.
  List<AlertItem> _finSection(
    Map<String, dynamic> p,
    Map<String, _ContactStudent> contactStudents,
    Map<String, ({String? name, String? phone})> guardianContacts,
    Map<String, String> groupNameById,
  ) {
    final section = <AlertItem>[];
    final balRows = _rows(p['student_balances']);
    if (balRows.isEmpty) return section;
    final invoicesByStudent = <String, List<AlertInvoiceRef>>{};
    for (final row in _rows(p['invoice_balances_due'])) {
      final invoiceId = row['invoice_id'] as String?;
      final studentId = row['student_id'] as String?;
      final groupId = row['group_id'] as String?;
      final periodMonth = row['period_month'] as String?;
      if (invoiceId == null ||
          studentId == null ||
          groupId == null ||
          periodMonth == null) {
        continue;
      }
      invoicesByStudent.putIfAbsent(studentId, () => []).add(
            AlertInvoiceRef(
              invoiceId: invoiceId,
              periodMonth: periodMonth,
              groupName: groupNameById[groupId] ?? '—',
              total: _num(row['total']),
              paid: _num(row['paid']),
              balance: _num(row['balance']),
            ),
          );
    }
    for (final list in invoicesByStudent.values) {
      list.sort((a, b) => a.periodMonth.compareTo(b.periodMonth));
    }
    for (final b in balRows) {
      final studentId = b['student_id'] as String?;
      if (studentId == null) continue;
      final st = contactStudents[studentId];
      if (st == null || st.paused) continue;
      final balance = _num(b['balance']);
      final invoices = invoicesByStudent[studentId] ?? const [];
      section.add(
        AlertItem(
          kind: AlertKind.fin,
          text: _l10n.notifications_alert_fin_text(
            _formatMoney(balance),
            st.name,
          ),
          to: '/students/$studentId',
          studentId: studentId,
          studentName: st.name,
          detail: invoices.isNotEmpty
              ? _l10n.notifications_alert_fin_detail(
                  invoices.length,
                  periodLabel(_l10n, invoices.first.periodMonth),
                )
              : null,
          invoices: invoices,
          waUrl: _waUrlFor(
            st,
            guardianContacts[studentId],
            (g) => _l10n.notifications_alert_fin_wa(
              _formatMoney(balance),
              g,
              st.name,
            ),
          ),
        ),
      );
    }
    return section;
  }

  /// grade: تقييم فيه درجات < 50% — مجمّع لكل تقييم بترتيب الظهور.
  List<AlertItem> _gradeSection(
    Map<String, dynamic> p,
    Map<String, _ContactStudent> contactStudents,
    Map<String, ({String? name, String? phone})> guardianContacts,
    Map<String, String> groupNameById,
  ) {
    final section = <AlertItem>[];
    final byAssessment = <String,
        ({
      String title,
      String groupId,
      double max,
      List<({String studentId, double score})> lows,
    })>{};
    for (final row in _rows(p['scores'])) {
      final max = _num(row['assessment_max_score']);
      if (max <= 0) continue;
      final score = _num(row['score']);
      if (score / max * 100 < 50) {
        final entry = byAssessment.putIfAbsent(
          row['assessment_id'] as String,
          () => (
            title: row['assessment_title'] as String,
            groupId: row['assessment_group_id'] as String,
            max: max,
            lows: <({String studentId, double score})>[],
          ),
        );
        entry.lows.add((studentId: row['student_id'] as String, score: score));
      }
    }
    for (final entry in byAssessment.entries) {
      final v = entry.value;
      final lowStudents = <AlertLowStudent>[
        for (final l in v.lows)
          () {
            final st = contactStudents[l.studentId];
            final roster = st ??
                (
                  id: l.studentId,
                  name: '—',
                  publicCode: '',
                  phone: null,
                  guardianName: null,
                  guardianPhone: null,
                  paused: false,
                );
            return AlertLowStudent(
              studentId: l.studentId,
              studentName: st?.name ?? '—',
              score: l.score,
              maxScore: v.max,
              pct: pctOf(l.score, v.max) ?? 0,
              waUrl: _waUrlFor(
                roster,
                guardianContacts[l.studentId],
                (g) => _l10n.grades_score_wa_message(
                  g,
                  fmtScore(v.max),
                  roster.name,
                  '${pctOf(l.score, v.max) ?? 0}',
                  fmtScore(l.score),
                  v.title,
                ),
              ),
            );
          }(),
      ];
      section.add(
        AlertItem(
          kind: AlertKind.grade,
          text: _l10n.notifications_alert_grade_text(v.lows.length, v.title),
          to: '/assessments/${entry.key}',
          groupName: groupNameById[v.groupId],
          detail: v.lows
              .map(
                (l) => _l10n.notifications_alert_grade_line(
                  fmtScore(v.max),
                  contactStudents[l.studentId]?.name ?? '—',
                  fmtScore(l.score),
                ),
              )
              .join(' · '),
          lowStudents: lowStudents,
        ),
      );
    }
    return section;
  }

  /// proof (مالك فقط): إثباتات دفع معلّقة — تنبيه مجمّع واحد بعدّادها.
  List<AlertItem> _proofSection(Map<String, dynamic> p) {
    final count = _int(p['proof_count']);
    if (count <= 0) return const [];
    return [
      AlertItem(
        kind: AlertKind.proof,
        text: _l10n.notifications_alert_proof_text(count),
        to: '/invoices',
        detail: _l10n.notifications_alert_proof_detail,
      ),
    ];
  }

  /// backup (مالك فقط): لا تصدير أبدًا أو مرّت ≥ 30 يومًا — صامت.
  List<AlertItem> _backupSection(Map<String, dynamic> p, DateTime now) {
    final last = p['last_export_at'] as String?;
    final due = last == null ||
        now.difference(DateTime.parse(last)) >= const Duration(days: 30);
    if (!due) return const [];
    return [
      AlertItem(
        kind: AlertKind.backup,
        text: _l10n.notifications_alert_backup_text,
        to: '/backup',
        silent: true,
      ),
    ];
  }
}
