/// تشكيل جداول التصدير — مرآة دوال `shape*CsvRows` في
/// `src/features/settings/apiExport.ts` بالويب.
///
/// الدوال **نقية**: بتاخد صفوفاً خام وترجّع ترويسة وصفوفاً، بلا أي وصول
/// لشبكة أو قاعدة بيانات. سبب الفصل نفسه المذكور في الويب: صيغة التصدير
/// تبقى في مكان واحد حتى لا تتفرّع نسختان.
///
/// النصوص (أسماء الأعمدة، حالات الطالب، فاصل التجميع) تُمرَّر جاهزة من
/// طبقة الترجمة، فمافيش نص مكتوب هنا.
library;

/// جدول جاهز للتحويل إلى CSV.
class CsvTable {
  const CsvTable(this.headers, this.rows);

  final List<String> headers;
  final List<List<Object?>> rows;
}

/// أسماء الأعمدة المشتركة بين الجداول (من `settings.settingsApiCol*`).
class ExportLabels {
  const ExportLabels({
    required this.code,
    required this.name,
    required this.grade,
    required this.school,
    required this.studentPhone,
    required this.guardian,
    required this.guardianPhone,
    required this.groups,
    required this.status,
    required this.levelNote,
    required this.month,
    required this.student,
    required this.group,
    required this.total,
    required this.paid,
    required this.balance,
    required this.date,
    required this.receiptNo,
    required this.amount,
    required this.method,
    required this.exam,
    required this.score,
    required this.maxScore,
    required this.pct,
    required this.category,
    required this.note,
    required this.studentActive,
    required this.studentPaused,
    required this.joinSeparator,
  });

  final String code;
  final String name;
  final String grade;
  final String school;
  final String studentPhone;
  final String guardian;
  final String guardianPhone;
  final String groups;
  final String status;
  final String levelNote;
  final String month;
  final String student;
  final String group;
  final String total;
  final String paid;
  final String balance;
  final String date;
  final String receiptNo;
  final String amount;
  final String method;
  final String exam;
  final String score;
  final String maxScore;
  final String pct;
  final String category;
  final String note;
  final String studentActive;
  final String studentPaused;
  final String joinSeparator;
}

/// القيمة البديلة للخانة الفارغة كما الويب (`'—'`).
const String csvDash = '—';

/// أول ٧ حروف من الشهر (`YYYY-MM`) كما الويب.
String monthKey(Object? periodMonth) {
  final s = periodMonth?.toString() ?? '';
  return s.length <= 7 ? s : s.substring(0, 7);
}

String _text(Object? v) => v?.toString() ?? '';

/// جدول الطلاب — أعمدة `shapeStudentsCsvRows`: الكود، الاسم، الصف،
/// المدرسة، موبايل الطالب، ولي الأمر، موبايل ولي الأمر، المجموعات،
/// الحالة، ملاحظة المستوى.
CsvTable studentsTable({
  required List<Map<String, Object?>> students,
  required List<Map<String, Object?>> groups,
  required List<Map<String, Object?>> enrollments,
  required ExportLabels labels,
}) {
  final groupName = <String, String>{
    for (final g in groups) _text(g['id']): _text(g['name']),
  };
  final groupsByStudent = <String, List<String>>{};
  for (final e in enrollments) {
    final studentId = _text(e['student_id']);
    final name = groupName[_text(e['group_id'])];
    if (name == null) continue;
    groupsByStudent.putIfAbsent(studentId, () => <String>[]).add(name);
  }
  return CsvTable(
    [
      labels.code,
      labels.name,
      labels.grade,
      labels.school,
      labels.studentPhone,
      labels.guardian,
      labels.guardianPhone,
      labels.groups,
      labels.status,
      labels.levelNote,
    ],
    [
      for (final s in students)
        [
          s['public_code'],
          s['name'],
          s['grade'],
          s['school'],
          s['phone'],
          s['guardian_name'],
          s['guardian_phone'],
          (groupsByStudent[_text(s['id'])] ?? const <String>[])
              .join(labels.joinSeparator),
          s['paused'] == true ? labels.studentPaused : labels.studentActive,
          s['level_note'],
        ],
    ],
  );
}

/// جدول الفواتير — الشهر، الكود، الطالب، المجموعة، الإجمالي، المدفوع،
/// المتبقي. الأرصدة تُقرأ من جدول `invoice_balances` بمفتاح `invoice_id`.
CsvTable invoicesTable({
  required List<Map<String, Object?>> invoices,
  required List<Map<String, Object?>> balances,
  required ExportLabels labels,
}) {
  final balById = <String, Map<String, Object?>>{
    for (final b in balances) _text(b['invoice_id']): b,
  };
  return CsvTable(
    [
      labels.month,
      labels.code,
      labels.student,
      labels.group,
      labels.total,
      labels.paid,
      labels.balance,
    ],
    [
      for (final inv in invoices)
        () {
          final student = (inv['students'] as Map?) ?? const {};
          final group = (inv['groups'] as Map?) ?? const {};
          final bal = balById[_text(inv['id'])] ?? const <String, Object?>{};
          return [
            monthKey(inv['period_month']),
            _text(student['public_code']),
            _text(student['name']).isEmpty ? csvDash : _text(student['name']),
            _text(group['name']).isEmpty ? csvDash : _text(group['name']),
            _number(bal['total']),
            _number(bal['paid']),
            _number(bal['balance']),
          ];
        }(),
    ],
  );
}

/// جدول المدفوعات — التاريخ، رقم الإيصال، الطالب، الشهر، المبلغ، الطريقة.
CsvTable paymentsTable({
  required List<Map<String, Object?>> payments,
  required ExportLabels labels,
  required String Function(String? method) methodLabel,
}) {
  return CsvTable(
    [
      labels.date,
      labels.receiptNo,
      labels.student,
      labels.month,
      labels.amount,
      labels.method,
    ],
    [
      for (final p in payments)
        () {
          final invoice = (p['invoices'] as Map?) ?? const {};
          final student = (invoice['students'] as Map?) ?? const {};
          final studentName = _text(student['name']);
          return [
            p['paid_on'],
            p['receipt_no'],
            studentName.isEmpty ? csvDash : studentName,
            monthKey(invoice['period_month']),
            _number(p['amount']),
            methodLabel(p['method']?.toString()),
          ];
        }(),
    ],
  );
}

/// المبالغ أرقام خام بلا لاحقة «ج» حتى يقدر Excel يجمع عليها؛ وأي قيمة
/// غير رقمية تصير صفراً كما الويب (`Number(x) || 0`).
Object _number(Object? v) {
  if (v == null) return 0;
  if (v is num) return v;
  final parsed = num.tryParse(v.toString());
  return parsed ?? 0;
}

/// جدول الحضور — التاريخ، المجموعة، الطالب، الحالة (بالاسم المترجم).
/// مرتّب تصاعدياً بالتاريخ ثم المجموعة ثم الطالب كما الويب.
CsvTable attendanceTable({
  required List<Map<String, Object?>> rows,
  required ExportLabels labels,
  required String Function(String? status) statusLabel,
}) {
  final flat = <({String date, String group, String student, String label})>[
    for (final r in rows)
      () {
        final session = (r['sessions'] as Map?) ?? const {};
        final sessionGroup = (session['groups'] as Map?) ?? const {};
        final student = (r['students'] as Map?) ?? const {};
        final groupName = _text(sessionGroup['name']);
        final studentName = _text(student['name']);
        final status = r['status']?.toString();
        return (
          date: _text(session['session_date']),
          group: groupName.isEmpty ? csvDash : groupName,
          student: studentName.isEmpty ? csvDash : studentName,
          label: status == null ? '' : statusLabel(status),
        );
      }(),
  ];
  flat.sort(
    (a, b) => a.date.compareTo(b.date) != 0
        ? a.date.compareTo(b.date)
        : (a.group.compareTo(b.group) != 0
            ? a.group.compareTo(b.group)
            : a.student.compareTo(b.student)),
  );
  return CsvTable(
    [labels.date, labels.group, labels.student, labels.status],
    [
      for (final f in flat) [f.date, f.group, f.student, f.label],
    ],
  );
}

/// جدول الدرجات — التاريخ، الامتحان، المجموعة، الطالب، الدرجة، النهائية،
/// النسبة%. مرتّب تنازلياً بالتاريخ ثم تصاعدياً بالطالب كما الويب.
CsvTable scoresTable({
  required List<Map<String, Object?>> rows,
  required ExportLabels labels,
}) {
  final flat = <({
    String date,
    String title,
    String group,
    String student,
    Object score,
    Object max,
    Object pct
  })>[
    for (final r in rows)
      () {
        final a = (r['assessments'] as Map?) ?? const {};
        final assessGroup = (a['groups'] as Map?) ?? const {};
        final student = (r['students'] as Map?) ?? const {};
        final score = _number(r['score']);
        final max = _number(a['max_score']);
        final maxValue = max is num ? max : 0;
        final title = _text(a['title']);
        final groupName = _text(assessGroup['name']);
        final studentName = _text(student['name']);
        return (
          date: _text(a['assess_date']),
          title: title.isEmpty ? csvDash : title,
          group: groupName.isEmpty ? csvDash : groupName,
          student: studentName.isEmpty ? csvDash : studentName,
          score: score,
          max: max,
          pct: maxValue > 0
              ? (((score is num ? score : 0) / maxValue) * 100).round()
              : '',
        );
      }(),
  ];
  flat.sort(
    (a, b) => b.date.compareTo(a.date) != 0
        ? b.date.compareTo(a.date)
        : a.student.compareTo(b.student),
  );
  return CsvTable(
    [
      labels.date,
      labels.exam,
      labels.group,
      labels.student,
      labels.score,
      labels.maxScore,
      labels.pct,
    ],
    [
      for (final f in flat)
        [f.date, f.title, f.group, f.student, f.score, f.max, f.pct],
    ],
  );
}

/// جدول المصروفات — التاريخ، النوع، المبلغ، ملاحظة.
CsvTable expensesTable({
  required List<Map<String, Object?>> expenses,
  required ExportLabels labels,
}) {
  return CsvTable(
    [labels.date, labels.category, labels.amount, labels.note],
    [
      for (final e in expenses)
        [e['expense_date'], e['category'], _number(e['amount']), e['note']],
    ],
  );
}

/// طابع التاريخ في اسم الملف (`YYYY-MM-DD`) — مرآة `todayFileStamp`.
String fileStamp(DateTime date) {
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '${date.year}-$m-$d';
}

/// اسم ملف التصدير كما الويب: `<kind>-<stamp>.csv`.
String csvFilename(String kind, DateTime date) =>
    '$kind-${fileStamp(date)}.csv';
