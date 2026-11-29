import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/features/backup/domain/backup_builders.dart';
import 'package:mister/features/notifications/data/notifications_repository.dart';
import 'package:mister/features/notifications/domain/models/alert.dart';

/// تنفيذ وهمي لـ NotificationsRepository بنفس واجهة عقد v2.0 §8-3
/// حرفيًا — لوضع تطوير الواجهة (USE_FAKE_DATA) فقط.
///
/// النصوص منقولة حرفيًا من قوالب ARB نفسها التي يستخدمها الويب
/// (`notifications_alert_*`) — والتنفيذ الوهمي يركّبها على بيانات
/// البذور كما يفعل `fetchAlerts` في الويب. الترتيب القانوني:
/// ‏att ← absence ← prepaid ← fin ← grade ← proof ← backup.
/// «اليوم» مرساة `FakeDatabase.nowFn()` فاللقطات حتمية.
class FakeNotificationsRepository implements NotificationsRepository {
  FakeNotificationsRepository([FakeDatabase? db])
      : _db = db ?? FakeDatabase.instance;

  final FakeDatabase _db;

  Future<void> _delay() =>
      Future<void>.delayed(const Duration(milliseconds: 250));

  String _monthStart(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-01';

  @override
  Future<List<AlertItem>> alerts(String teacherId) async {
    await _delay();
    final now = FakeDatabase.nowFn();
    final today = DateTime(now.year, now.month, now.day);
    final sessions = _db.sessionsInRange(today, today);
    final session = sessions.isEmpty ? null : sessions.first;
    final groupNames = {for (final g in _db.groups) g.id: g.name};
    final students = _db.students;
    final first = students.isEmpty ? null : students[0];
    final second = students.length > 1 ? students[1] : first;
    final third = students.length > 2 ? students[2] : first;
    final assessment =
        _db.assessments.isEmpty ? null : _db.assessments.first;
    final month = _monthStart(today);
    final prevMonth = _monthStart(DateTime(today.year, today.month - 1, 1));

    final out = <AlertItem>[];
    // att — حصة اليوم بلا حضور مسجّل.
    if (session != null) {
      out.add(
        AlertItem(
          kind: AlertKind.att,
          text:
              '${groupNames[session.groupId] ?? '—'}: 3 طالب لسه متسجلش حضورهم',
          to: '/attendance?session=${session.id}',
          detail:
              'الساعة ${formatTimeOfDay(session.startTime)} · ${session.durationMinutes} دقيقة',
          groupName: groupNames[session.groupId],
        ),
      );
    }
    // absence — غياب متكرر (≥ 3 في آخر 30 يومًا).
    if (second != null) {
      out.add(
        AlertItem(
          kind: AlertKind.absence,
          text: '${second.name} غاب 4 مرات خلال آخر 30 يوم',
          to: '/students/${second.id}',
          studentId: second.id,
          studentName: second.name,
          detail: 'غياب متكرر — راجع سجل حضوره',
        ),
      );
    }
    // prepaid — باقة نفدت (فردي عاجل) + ملخّص متابعة لمجموعة.
    if (first != null) {
      out.add(
        AlertItem(
          kind: AlertKind.prepaid,
          text: '(${groupNames['g1'] ?? '—'}): باقة ${first.name} نفدت',
          to: '/students/${first.id}',
          studentId: first.id,
          studentName: first.name,
          groupName: groupNames['g1'],
        ),
      );
    }
    out.add(
      AlertItem(
        kind: AlertKind.prepaid,
        text: '3 طلاب باقتهم قربت تخلص في ${groupNames['g2'] ?? '—'}',
        to: '/students?group=g2',
        groupName: groupNames['g2'],
        detail: 'باقي 25% أو أقل من الباقة — راجع الأعضاء',
        prepaidMembers: [
          if (second != null)
            AlertPrepaidMember(
              studentId: second.id,
              studentName: second.name,
              left: 2,
              prepaid: 8,
              waUrl: null,
            ),
          if (third != null)
            AlertPrepaidMember(
              studentId: third.id,
              studentName: third.name,
              left: 1,
              prepaid: 8,
              waUrl: null,
            ),
        ],
      ),
    );
    // fin — رصيد طالب > 0 (مالك فقط في الويب — الوهمي يفترض المالك).
    if (first != null) {
      out.add(
        AlertItem(
          kind: AlertKind.fin,
          text: '${first.name} عليه ${formatAmount(800)}',
          to: '/students/${first.id}',
          studentId: first.id,
          studentName: first.name,
          detail: 'فاتورتان غير مسددتين — آخرهما شهر ${month.substring(0, 7)}',
          invoices: [
            AlertInvoiceRef(
              invoiceId: 'inv-1',
              periodMonth: month,
              groupName: groupNames['g1'] ?? '—',
              total: 400,
              paid: 0,
              balance: 400,
            ),
            AlertInvoiceRef(
              invoiceId: 'inv-2',
              periodMonth: prevMonth,
              groupName: groupNames['g1'] ?? '—',
              total: 400,
              paid: 0,
              balance: 400,
            ),
          ],
        ),
      );
    }
    // grade — درجات < 50% في تقييم.
    if (assessment != null && second != null && third != null) {
      out.add(
        AlertItem(
          kind: AlertKind.grade,
          text: '2 طالب تحت 50% في ${assessment.title}',
          to: '/assessments/${assessment.id}',
          groupName: groupNames[assessment.groupId],
          detail:
              '${second.name}: 18 من 40 · ${third.name}: 15 من 40',
          lowStudents: [
            AlertLowStudent(
              studentId: second.id,
              studentName: second.name,
              score: 18,
              maxScore: 40,
              pct: 45,
              waUrl: null,
            ),
            AlertLowStudent(
              studentId: third.id,
              studentName: third.name,
              score: 15,
              maxScore: 40,
              pct: 38,
              waUrl: null,
            ),
          ],
        ),
      );
    }
    // proof — إثباتات دفع بانتظار المراجعة (مالك فقط).
    out.add(
      const AlertItem(
        kind: AlertKind.proof,
        text: 'عندك 2 إثبات دفع مستني المراجعة',
        to: '/invoices',
        detail: 'إثباتات مرفوعة من البوابة ومكتملة الرفع',
      ),
    );
    // backup — لا نسخة احتياطية منذ ≥ 30 يومًا (مالك فقط، صامت).
    // حي من `last_export_at` (عقد v2.3 §8-7: `backupIsDue`) — بعد
    // تصدير ناجح من شاشة النسخ يختفي التنبيه حتى يمر 30 يومًا.
    // البذرة بلا تصدير (null) فيظهر التنبيه كما في اللقطات.
    if (backupIsDue(_db.teacherSettings.lastExportAt, now)) {
      out.add(
        const AlertItem(
          kind: AlertKind.backup,
          text: 'مفيش نسخة احتياطية من أكتر من 30 يوم',
          to: '/backup',
          silent: true,
        ),
      );
    }
    return out;
  }
}
