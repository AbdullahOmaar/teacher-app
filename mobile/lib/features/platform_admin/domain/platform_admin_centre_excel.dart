import 'package:mister/features/attendance/domain/models/attendance.dart';
import 'package:mister/features/backup/domain/backup_builders.dart';
import 'package:mister/features/backup/domain/models/backup.dart';
import 'package:mister/l10n/app_localizations.dart';

/// Excel المركز من لوحة الأدمن — مرآة `centreExcel.ts` في الويب
/// حرفيًا (0117): التصدير من لقطة `platform_centre_export`
/// الموثّقة خادمياً (حارس أدمن فقط) بنفس أشكال صفوف PostgREST
/// التي يبني منها مسار المدرس ملفاته، والتشكيل نفسه من دوال
/// النسخ الاحتياطي القائمة فلا توجد صيغة تصدير ثانية. قبل تطبيق
/// 0117 ترجع الدالة غائبة ⇒ حالة «قريبًا» مصممة، لا خطأ خام أبداً.

/// لقطة مركز كاملة كما ترجع من `platform_centre_export` (0117).
class CentreExportData {
  const CentreExportData({
    required this.students,
    required this.groups,
    required this.enrollments,
    required this.invoices,
    required this.invoiceBalances,
    required this.payments,
    required this.attendance,
    required this.scores,
    required this.expenses,
  });

  final List<Map<String, dynamic>> students;
  final List<({String id, String name})> groups;
  final List<({String studentId, String groupId})> enrollments;
  final List<Map<String, dynamic>> invoices;
  final List<Map<String, dynamic>> invoiceBalances;
  final List<Map<String, dynamic>> payments;
  final List<Map<String, dynamic>> attendance;
  final List<Map<String, dynamic>> scores;
  final List<Map<String, dynamic>> expenses;
}

List<Map<String, dynamic>> _asRecordArray(Object? value) {
  if (value is! List) return const [];
  return [
    for (final v in value)
      if (v is Map) v.cast<String, dynamic>(),
  ];
}

/// تحليل حمولة اللقطة دفاعياً: أي مفتاح ناقص أو مشوّه يُقرأ
/// كمصفوفة فارغة — والحمولة غير الكائنية أصلاً ترجع null.
CentreExportData? parseCentreExport(Object? data) {
  if (data is! Map) return null;
  final groups = <({String id, String name})>[];
  for (final g in _asRecordArray(data['groups'])) {
    final id = g['id'];
    final name = g['name'];
    if (id is String && name is String) groups.add((id: id, name: name));
  }
  final enrollments = <({String studentId, String groupId})>[];
  for (final e in _asRecordArray(data['enrollments'])) {
    final studentId = e['student_id'];
    final groupId = e['group_id'];
    if (studentId is String && groupId is String) {
      enrollments.add((studentId: studentId, groupId: groupId));
    }
  }
  return CentreExportData(
    students: _asRecordArray(data['students']),
    groups: groups,
    enrollments: enrollments,
    invoices: _asRecordArray(data['invoices']),
    invoiceBalances: _asRecordArray(data['invoice_balances']),
    payments: _asRecordArray(data['payments']),
    attendance: _asRecordArray(data['attendance']),
    scores: _asRecordArray(data['scores']),
    expenses: _asRecordArray(data['expenses']),
  );
}

/// عدد صفوف كل نوع تصدير في اللقطة — لعرض الأزرار مع أعدادها.
Map<CsvKind, int> centreExportCounts(CentreExportData data) => {
      CsvKind.students: data.students.length,
      CsvKind.invoices: data.invoices.length,
      CsvKind.payments: data.payments.length,
      CsvKind.attendance: data.attendance.length,
      CsvKind.scores: data.scores.length,
      CsvKind.expenses: data.expenses.length,
    };

String _s(Object? value) => value?.toString() ?? '';

double _n(Object? value) => switch (value) {
      final num n => n.toDouble(),
      final String s => double.tryParse(s) ?? 0,
      _ => 0,
    };

Map<String, dynamic> _nested(Object? value) =>
    value is Map ? value.cast<String, dynamic>() : const {};

String _monthSlice(String value) =>
    value.length >= 7 ? value.substring(0, 7) : value;

/// صفوف CSV لنوع واحد من اللقطة — مرآة دوال `shape*CsvRows` في
/// الويب حرفيًا (الصفوف المتداخلة كما تبنيها 0117: طالب/مجموعة
/// داخل الفاتورة والدفعة والحضور والدرجة).
List<List<Object?>> centreCsvRows(
  AppLocalizations l10n,
  CentreExportData data,
  CsvKind kind,
) {
  switch (kind) {
    case CsvKind.students:
      final groupName = {for (final g in data.groups) g.id: g.name};
      final groupsByStudent = <String, List<String>>{};
      for (final e in data.enrollments) {
        final name = groupName[e.groupId];
        if (name != null) (groupsByStudent[e.studentId] ??= []).add(name);
      }
      return [
        for (final s in data.students)
          [
            s['public_code'],
            s['name'],
            s['grade'],
            s['school'],
            s['phone'],
            s['guardian_name'],
            s['guardian_phone'],
            (groupsByStudent[_s(s['id'])] ?? const <String>[])
                .join(l10n.settings_join_separator),
            s['paused'] == true
                ? l10n.settings_settings_api_student_paused
                : l10n.settings_settings_api_student_active,
            s['level_note'],
          ],
      ];
    case CsvKind.invoices:
      final balById = {
        for (final b in data.invoiceBalances) _s(b['invoice_id']): b,
      };
      return [
        for (final inv in data.invoices)
          () {
            final st = _nested(inv['students']);
            final g = _nested(inv['groups']);
            final b = balById[_s(inv['id'])];
            return <Object?>[
              _monthSlice(_s(inv['period_month'])),
              st['public_code'] ?? '',
              st['name'] ?? '—',
              g['name'] ?? '—',
              _n(b?['total']),
              _n(b?['paid']),
              _n(b?['balance']),
            ];
          }(),
      ];
    case CsvKind.payments:
      return [
        for (final p in data.payments)
          () {
            final inv = _nested(p['invoices']);
            final st = _nested(inv['students']);
            return <Object?>[
              p['paid_on'],
              p['receipt_no'],
              st['name'] ?? '—',
              _monthSlice(_s(inv['period_month'])),
              _n(p['amount']),
              paymentMethodLabel(l10n, _s(p['method'])),
            ];
          }(),
      ];
    case CsvKind.attendance:
      final flat = [
        for (final r in data.attendance)
          () {
            final se = _nested(r['sessions']);
            final g = _nested(se['groups']);
            final st = _nested(r['students']);
            final status = r['status'];
            return (
              date: _s(se['session_date']),
              group: _s(g['name']).isEmpty ? '—' : _s(g['name']),
              student: _s(st['name']).isEmpty ? '—' : _s(st['name']),
              label: status == null
                  ? ''
                  : attendanceStatusLabel(
                      l10n,
                      AttendanceValue.statusFromChar(_s(status)),
                    ),
            );
          }(),
      ];
      flat.sort((a, b) {
        final byDate = a.date.compareTo(b.date);
        if (byDate != 0) return byDate;
        final byGroup = a.group.compareTo(b.group);
        return byGroup != 0 ? byGroup : a.student.compareTo(b.student);
      });
      return [
        for (final f in flat) [f.date, f.group, f.student, f.label],
      ];
    case CsvKind.scores:
      final flat = [
        for (final r in data.scores)
          () {
            final a = _nested(r['assessments']);
            final g = _nested(a['groups']);
            final st = _nested(r['students']);
            final score = _n(r['score']);
            final max = _n(a['max_score']);
            return (
              date: _s(a['assess_date']),
              title: _s(a['title']).isEmpty ? '—' : _s(a['title']),
              group: _s(g['name']).isEmpty ? '—' : _s(g['name']),
              student: _s(st['name']).isEmpty ? '—' : _s(st['name']),
              score: score,
              max: max,
              pct: max > 0 ? ((score / max) * 100).round() : '',
            );
          }(),
      ];
      flat.sort((a, b) {
        final byDate = b.date.compareTo(a.date);
        return byDate != 0 ? byDate : a.student.compareTo(b.student);
      });
      return [
        for (final f in flat)
          [f.date, f.title, f.group, f.student, f.score, f.max, f.pct],
      ];
    case CsvKind.expenses:
      return [
        for (final e in data.expenses)
          [e['expense_date'], e['category'], _n(e['amount']), e['note']],
      ];
  }
}

/// ملف CSV جاهز للمشاركة لنوع واحد — نفس الترويسات والمحتوى
/// (BOM) واسم الملف في مسار المدرس حرفيًا.
({String filename, String content, int rowCount}) buildCentreCsv(
  AppLocalizations l10n,
  CentreExportData data,
  CsvKind kind, {
  required DateTime now,
}) {
  final rows = centreCsvRows(l10n, data, kind);
  return (
    filename: csvFileName(kind, now),
    content: buildCsvContent(csvHeaders(l10n, kind), rows),
    rowCount: rows.length,
  );
}

/// استيراد الأدمن غير متاح بعد (0117 غير مطبّقة) — استثناء مخصص
/// تترجمه الواجهة لحالة «قريبًا» مصممة، لا لرسالة خطأ خام.
class CentreImportUnavailable implements Exception {
  const CentreImportUnavailable();
}

/// عدّادات قراءة الإعلانات (0118): كم حساباً قرأ كل إعلان،
/// وإجمالي الحسابات القائمة (المقام). الغياب قبل تطبيق 0118
/// حالة مصممة: null فيُخفى سطر العدّاد وحده وتبقى القائمة شغالة.
class AnnouncementStats {
  const AnnouncementStats({
    required this.totalTeachers,
    required this.readsByAnnouncement,
  });

  final int totalTeachers;

  /// عدد الحسابات القارئة لكل إعلان — بمفتاح id الإعلان.
  final Map<String, int> readsByAnnouncement;
}

int _asCount(Object? value) =>
    value is num && value.isFinite && value > 0 ? value.floor() : 0;

/// تحويل حمولة `platform_announcement_stats` إلى شكل آمن — أي
/// قيمة مشوّهة تسقط لصفر/غياب بدل كسر القسم.
AnnouncementStats parseAnnouncementStats(Object? data) {
  final reads = <String, int>{};
  var total = 0;
  if (data is Map) {
    total = _asCount(data['total_teachers']);
    final announcements = data['announcements'];
    if (announcements is List) {
      for (final row in announcements) {
        if (row is! Map) continue;
        final id = row['announcement_id'];
        if (id is! String || id.isEmpty) continue;
        reads[id] = _asCount(row['reads_count']);
      }
    }
  }
  return AnnouncementStats(totalTeachers: total, readsByAnnouncement: reads);
}
