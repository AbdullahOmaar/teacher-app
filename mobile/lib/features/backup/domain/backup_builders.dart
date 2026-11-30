import 'dart:convert';

import 'package:mister/core/ui/format.dart';
import 'package:mister/features/activity/domain/models/activity.dart';
import 'package:mister/features/backup/domain/models/backup.dart';
import 'package:mister/features/backup/domain/models/backup_import.dart';
import 'package:mister/features/grades/domain/models/assessment.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/schedule/domain/models/session.dart';
import 'package:mister/features/settings/domain/models/teacher_settings.dart';
import 'package:mister/features/students/domain/models/student.dart';
import 'package:mister/l10n/app_localizations.dart';

/// دوال نقية لبناء ملفات النسخ والتصدير — مرآة الويب حرفيًا
/// (`apiBackup.ts` + `apiExport.ts` + `lib/csv.ts`). بلا أي اعتماد على
/// الريبو أو السياق؛ تُختبَر وحدويًا.

// ---------------------------------------------------------------------------
// CSV — `lib/csv.ts` حرفيًا
// ---------------------------------------------------------------------------

/// هروب CSV قياسي: اقتباس عند وجود فاصلة/اقتباس/سطر جديد ومضاعفة
/// علامات الاقتباس. + تحييد حقن الصيغ: خلية نصية تبدأ بـ `= + - @`
/// قد ينفّذها Excel/Sheets كصيغة عند فتح الملف — تُسبَق بفاصلة علوية
/// فتُعرَض كنص. الأرقام الصرفة (مثل ‎-50) تبقى كما هي حتى تظل قابلة
/// للجمع حسابيًا. والأرقام تُكتب بلا ‎.0‎ زائدة كما في `String(number)`
/// في جافاسكربت.
String csvEsc(Object? value) {
  if (value == null) return '';
  if (value is num) return formatAmount(value.toDouble());
  var s = value.toString();
  if (RegExp(r'^\s*[=+\-@]').hasMatch(s) &&
      !RegExp(r'^\s*[+-]?[\d.,]+$').hasMatch(s)) {
    s = "'$s";
  }
  return RegExp(r'[",\r\n]').hasMatch(s)
      ? '"${s.replaceAll('"', '""')}"'
      : s;
}

/// ترويسات + صفوف ← نص CSV بفاصل أسطر ‎`\r\n` (بلا BOM — الـBOM
/// يضيفه `buildCsvContent` كما في `buildCsvFile` في الويب).
String toCsv(List<String> headers, List<List<Object?>> rows) {
  return [headers, ...rows]
      .map((r) => r.map(csvEsc).join(','))
      .join('\r\n');
}

/// محتوى CSV جاهز للمشاركة: BOM ‏UTF-8 + `toCsv` (الويب: ‏`'\uFEFF'
/// + toCsv(...)` حتى يفتح Excel العربي النص سليمًا).
String buildCsvContent(List<String> headers, List<List<Object?>> rows) {
  return '\uFEFF${toCsv(headers, rows)}';
}

// ---------------------------------------------------------------------------
// أسماء الملفات — `todayFileStamp` في الويب حرفيًا
// ---------------------------------------------------------------------------

String _fileStamp(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

/// `mister-backup-YYYY-MM-DD.json` (عقد §8-7 — لا `teacher-backup`
/// كما في الويب).
String backupFileName(DateTime date) => 'mister-backup-${_fileStamp(date)}.json';

/// `{kind}-YYYY-MM-DD.csv` (الويب: `buildCsvFile`).
String csvFileName(CsvKind kind, DateTime date) =>
    '${kind.name}-${_fileStamp(date)}.csv';

// ---------------------------------------------------------------------------
// حالة النسخة — عقد تنبيه النسخ الاحتياطي (§5.7 في الويب)
// ---------------------------------------------------------------------------

/// النسخة مستحقة = لا تصدير أبدًا أو مرّت ≥ 30 يومًا على آخر تصدير —
/// قاعدة نقية في عقد v2.3 §8-7 حرفيًا (مرآة تنبيه الويب).
bool backupIsDue(DateTime? lastExportAt, DateTime now) {
  if (lastExportAt == null) return true;
  return now.difference(lastExportAt).inDays >= backupDueDays;
}

// ---------------------------------------------------------------------------
// ملف JSON — `fetchBackup` + `buildBackupDownload` حرفيًا
// ---------------------------------------------------------------------------

String? _iso(DateTime? date) => date?.toIso8601String();

String _dateOnly(DateTime date) => _fileStamp(date);

/// عدد بلا ‎.0‎ زائدة في JSON — `JSON.stringify(400)` يكتب ‎`400` لا
/// ‎`400.0`؛ و`jsonEncode` في دارت يكتب ‎`400.0` للـ double.
Object? _jsonNum(num? value) {
  if (value == null) return null;
  if (value == value.truncateToDouble()) return value.toInt();
  return value;
}

/// صف `teacher_settings` بأعمدة `SETTINGS_COLS` حرفيًا
/// (`apiShared.ts`) — ومنها `last_export_at` نفسه.
Map<String, dynamic> teacherSettingsRow(TeacherSettings s) => {
      'teacher_id': s.teacherId,
      'whatsapp_template': s.whatsappTemplate,
      'center_share_percent': _jsonNum(s.centerSharePercent),
      'reminder_minutes': s.reminderMinutes,
      'theme': s.theme.toJson(),
      'brand_name': s.brandName,
      'brand_logo_path': s.brandLogoPath,
      'brand_accent': s.brandAccent,
      'push_daily_digest_enabled': s.pushDailyDigestEnabled,
      'push_daily_digest_time': s.pushDailyDigestTime,
      'push_daily_digest_last_sent_on': _iso(s.pushDailyDigestLastSentOn),
      'mascot_accessory': s.mascotAccessory,
      'show_mascot': s.showMascot,
      'portal_link_ttl_days': s.portalLinkTtlDays,
      'portal_guardian_show_attendance': s.portalGuardianShowAttendance,
      'portal_guardian_show_scores': s.portalGuardianShowScores,
      'portal_guardian_show_notes': s.portalGuardianShowNotes,
      'portal_guardian_show_money': s.portalGuardianShowMoney,
      'portal_guardian_show_groups': s.portalGuardianShowGroups,
      'portal_student_show_schedule': s.portalStudentShowSchedule,
      'portal_student_show_homework': s.portalStudentShowHomework,
      'portal_student_show_grades': s.portalStudentShowGrades,
      'portal_student_show_money': s.portalStudentShowMoney,
      'last_export_at': _iso(s.lastExportAt),
      'created_at': _iso(s.createdAt),
      'updated_at': _iso(s.updatedAt),
      'print_font': s.printFont,
    };

// --- صفوف الجداول: أعمدة `BACKUP_TABLES` حرفيًا لكل جدول ---------

Map<String, dynamic> groupRow(Group g) => {
      'id': g.id,
      'teacher_id': g.teacherId,
      'name': g.name,
      'billing_type': Group.billingToDb(g.billingType),
      'price': _jsonNum(g.price),
      'days': g.days,
      'start_time': g.startTime,
      'duration_minutes': g.durationMinutes,
      'room': g.room,
      'capacity': g.capacity,
      'assistant_name': g.assistantName,
      'links': g.links,
      'archived_at': _iso(g.archivedAt),
      'created_at': _iso(g.createdAt),
      'updated_at': _iso(g.updatedAt),
    };

Map<String, dynamic> studentRow(Student s) => {
      'id': s.id,
      'teacher_id': s.teacherId,
      'public_code': s.publicCode,
      'name': s.name,
      'grade': s.grade,
      'school': s.school,
      'paused': s.paused,
      'phone': s.phone,
      'guardian_name': s.guardianName,
      'guardian_phone': s.guardianPhone,
      'level_note': s.levelNote,
      'created_at': _iso(s.createdAt),
      'updated_at': _iso(s.updatedAt),
    };

Map<String, dynamic> waitlistRow(GroupWaitlist w) => {
      'id': w.id,
      'teacher_id': w.teacherId,
      'group_id': w.groupId,
      'name': w.name,
      'phone': w.phone,
      'note': w.note,
      'source': w.source,
      'wants_trial': w.wantsTrial,
      'created_at': _iso(w.createdAt),
    };

Map<String, dynamic> enrollmentRow(Enrollment e) => {
      'id': e.id,
      'teacher_id': e.teacherId,
      'student_id': e.studentId,
      'group_id': e.groupId,
      'price_override': _jsonNum(e.priceOverride),
      'prepaid_sessions': e.prepaidSessions,
      'created_at': _iso(e.createdAt),
    };

Map<String, dynamic> holidayRow(Holiday h) => {
      'id': h.id,
      'teacher_id': h.teacherId,
      'holiday_date': _dateOnly(h.holidayDate),
      'name': h.name,
      'created_at': _iso(h.createdAt),
    };

Map<String, dynamic> assessmentRow(Assessment a) => {
      'id': a.id,
      'teacher_id': a.teacherId,
      'group_id': a.groupId,
      'title': a.title,
      'type': a.type.dbValue,
      'assess_date': a.assessDate,
      'max_score': _jsonNum(a.maxScore),
      'pass_score': _jsonNum(a.passScore),
      'created_at': _iso(a.createdAt),
      'updated_at': _iso(a.updatedAt),
    };

Map<String, dynamic> scoreRow(Score s) => {
      'teacher_id': s.teacherId,
      'assessment_id': s.assessmentId,
      'student_id': s.studentId,
      'score': _jsonNum(s.score),
      'source': s.source.dbValue,
      'exam_attempt_id': s.examAttemptId,
      'created_at': _iso(s.createdAt),
      'updated_at': _iso(s.updatedAt),
    };

Map<String, dynamic> activityRow(ActivityLogItem item) => {
      'id': item.id,
      'teacher_id': item.teacherId,
      'actor_id': item.actorId,
      'actor_role': item.actorRole.dbValue,
      'actor_name': item.actorName,
      'event_type': item.eventType,
      'entity_type': item.entityType,
      'entity_id': item.entityId,
      'entity_label': item.entityLabel,
      'details': item.details,
      'created_at': _iso(item.createdAt),
    };

/// خريطة ملف النسخة الكاملة (`BackupFile` في الويب حرفيًا):
/// ‏`format`/`version`/`exported_at`/`teacher_id` + ‏`data` وفيها صف
/// الإعدادات أولًا ثم الجداول الـ28 بالترتيب (الغائب = قائمة فارغة).
Map<String, dynamic> buildBackupFile({
  required String teacherId,
  required DateTime exportedAt,
  required Map<String, dynamic>? settingsRow,
  required Map<String, List<Map<String, dynamic>>> tableRows,
}) {
  final data = <String, dynamic>{'teacher_settings': settingsRow};
  for (final spec in backupTables) {
    data[spec.key] = tableRows[spec.key] ?? const <Map<String, dynamic>>[];
  }
  return {
    'format': backupFormat,
    'version': backupVersion,
    'exported_at': exportedAt.toIso8601String(),
    'teacher_id': teacherId,
    'data': data,
  };
}

/// محتوى الملف: `JSON.stringify(backup, null, 2)` في الويب حرفيًا.
String backupFileContent(Map<String, dynamic> file) =>
    const JsonEncoder.withIndent('  ').convert(file);

// ---------------------------------------------------------------------------
// تسميات التصدير من ARB — نصوص الويب حرفيًا (`settingsApiCol*` +
// `settingsApiCsv*` + `settingsApiBackup*`)
// ---------------------------------------------------------------------------

/// تسمية جدول في قائمة الجداول المطوية (من مفتاح `labelKey`).
String backupTableLabel(AppLocalizations l10n, String key) => switch (key) {
      'groups' => l10n.settings_settings_api_backup_groups,
      'students' => l10n.settings_settings_api_backup_students,
      'guardians' => l10n.settings_settings_api_backup_guardians,
      'group_waitlist' => l10n.settings_settings_api_backup_group_waitlist,
      'student_notes' => l10n.settings_settings_api_backup_student_notes,
      'enrollments' => l10n.settings_settings_api_backup_enrollments,
      'holidays' => l10n.settings_settings_api_backup_holidays,
      'recurring_expenses' =>
        l10n.settings_settings_api_backup_recurring_expenses,
      'expenses' => l10n.settings_settings_api_backup_expenses,
      'sessions' => l10n.settings_settings_api_backup_sessions,
      'invoices' => l10n.settings_settings_api_backup_invoices,
      'assessments' => l10n.settings_settings_api_backup_assessments,
      'invoice_lines' => l10n.settings_settings_api_backup_invoice_lines,
      'payments' => l10n.settings_settings_api_backup_payments,
      'attendance' => l10n.settings_settings_api_backup_attendance,
      'assessment_questions' =>
        l10n.settings_settings_api_backup_assessment_questions,
      'scores' => l10n.settings_settings_api_backup_scores,
      'guardian_students' => l10n.settings_settings_api_backup_guardian_students,
      'receipt_counters' => l10n.settings_settings_api_backup_receipt_counters,
      'daily_closings' => l10n.settings_settings_api_backup_daily_closings,
      'payment_proofs' => l10n.settings_settings_api_backup_payment_proofs,
      'activity_log' => l10n.settings_settings_api_backup_activity_log,
      'online_exams' => l10n.settings_settings_api_backup_online_exams,
      'exam_attempts' => l10n.settings_settings_api_backup_exam_attempts,
      'guardian_notifications' =>
        l10n.settings_settings_api_backup_guardian_notifications,
      'push_subscriptions' => l10n.settings_settings_api_backup_push_subscriptions,
      'push_digest_log' => l10n.settings_settings_api_backup_push_digest_log,
      'at_risk_followups' => l10n.settings_settings_api_backup_at_risk_followups,
      _ => key,
    };

/// تسمية نوع CSV في القائمة (من `settingsApiCsv*Label` في الويب).
String csvKindLabel(AppLocalizations l10n, CsvKind kind) => switch (kind) {
      CsvKind.students => l10n.settings_settings_api_csv_students_label,
      CsvKind.invoices => l10n.settings_settings_api_csv_invoices_label,
      CsvKind.payments => l10n.settings_settings_api_csv_payments_label,
      CsvKind.attendance => l10n.settings_settings_api_csv_attendance_label,
      CsvKind.scores => l10n.settings_settings_api_csv_scores_label,
      CsvKind.expenses => l10n.settings_settings_api_csv_expenses_label,
    };

/// تلميح نوع CSV في القائمة (من `settingsApiCsv*Hint` في الويب).
String csvKindHint(AppLocalizations l10n, CsvKind kind) => switch (kind) {
      CsvKind.students => l10n.settings_settings_api_csv_students_hint,
      CsvKind.invoices => l10n.settings_settings_api_csv_invoices_hint,
      CsvKind.payments => l10n.settings_settings_api_csv_payments_hint,
      CsvKind.attendance => l10n.settings_settings_api_csv_attendance_hint,
      CsvKind.scores => l10n.settings_settings_api_csv_scores_hint,
      CsvKind.expenses => l10n.settings_settings_api_csv_expenses_hint,
    };

/// ترويسات أعمدة CSV — أعمدة المرجع §5.8 حرفيًا لكل نوع
/// (`settingsApiCol*` في الويب، بنفس الترتيب).
List<String> csvHeaders(AppLocalizations l10n, CsvKind kind) => switch (kind) {
      CsvKind.students => [
          l10n.settings_settings_api_col_code,
          l10n.settings_settings_api_col_name,
          l10n.settings_settings_api_col_grade,
          l10n.settings_settings_api_col_school,
          l10n.settings_settings_api_col_student_phone,
          l10n.settings_settings_api_col_guardian,
          l10n.settings_settings_api_col_guardian_phone,
          l10n.settings_settings_api_col_groups,
          l10n.settings_settings_api_col_status,
          l10n.settings_settings_api_col_level_note,
        ],
      CsvKind.invoices => [
          l10n.settings_settings_api_col_month,
          l10n.settings_settings_api_col_code,
          l10n.settings_settings_api_col_student,
          l10n.settings_settings_api_col_group,
          l10n.settings_settings_api_col_total,
          l10n.settings_settings_api_col_paid,
          l10n.settings_settings_api_col_balance,
        ],
      CsvKind.payments => [
          l10n.settings_settings_api_col_date,
          l10n.settings_settings_api_col_receipt_no,
          l10n.settings_settings_api_col_student,
          l10n.settings_settings_api_col_month,
          l10n.settings_settings_api_col_amount,
          l10n.settings_settings_api_col_method,
        ],
      CsvKind.attendance => [
          l10n.settings_settings_api_col_date,
          l10n.settings_settings_api_col_group,
          l10n.settings_settings_api_col_student,
          l10n.settings_settings_api_col_status,
        ],
      CsvKind.scores => [
          l10n.settings_settings_api_col_date,
          l10n.settings_settings_api_col_exam,
          l10n.settings_settings_api_col_group,
          l10n.settings_settings_api_col_student,
          l10n.settings_settings_api_col_score,
          l10n.settings_settings_api_col_max_score,
          l10n.settings_settings_api_col_pct,
        ],
      CsvKind.expenses => [
          l10n.settings_settings_api_col_date,
          l10n.settings_settings_api_col_category,
          l10n.settings_settings_api_col_amount,
          l10n.settings_settings_api_col_note,
        ],
    };

// ---------------------------------------------------------------------------
// صفوف CSV من بيانات Fake — مرآة `buildStudentsCsv`/`buildScoresCsv`
// في الويب (الأنواع الأربعة الأخرى بلا صفوف مزروعة في Fake — ترويسات
// فقط؛ صفوفها الكاملة مع التنفيذ الحقيقي للريبو عند طبقة البيانات).
// ---------------------------------------------------------------------------

/// صفوف طلاب CSV: الكود، الاسم، الصف، المدرسة، موبايل الطالب، ولي
/// الأمر، موبايل ولي الأمر، المجموعات (بفاصل `joinSeparator`)، الحالة
/// (موقوف/نشط)، ملاحظة المستوى — بترتيب الإنشاء كما في الويب.
List<List<Object?>> studentsCsvRows({
  required AppLocalizations l10n,
  required List<Student> students,
  required List<Group> groups,
  required List<Enrollment> enrollments,
}) {
  final groupName = {for (final g in groups) g.id: g.name};
  final groupsByStudent = <String, List<String>>{};
  for (final e in enrollments) {
    final name = groupName[e.groupId];
    if (name == null) continue;
    (groupsByStudent[e.studentId] ??= []).add(name);
  }
  return [
    for (final s in students)
      [
        s.publicCode,
        s.name,
        s.grade,
        s.school,
        s.phone,
        s.guardianName,
        s.guardianPhone,
        (groupsByStudent[s.id] ?? const <String>[])
            .join(l10n.settings_join_separator),
        s.paused
            ? l10n.settings_settings_api_student_paused
            : l10n.settings_settings_api_student_active,
        s.levelNote,
      ],
  ];
}

/// صفوف درجات CSV: التاريخ، الامتحان، المجموعة، الطالب، الدرجة،
/// النهائية، النسبة% — الأحدث أولًا ثم الطالب أبجديًا كما في الويب.
List<List<Object?>> scoresCsvRows({
  required List<Score> scores,
  required List<Assessment> assessments,
  required List<Student> students,
  required List<Group> groups,
}) {
  final byAssessment = {for (final a in assessments) a.id: a};
  final studentName = {for (final s in students) s.id: s.name};
  final groupName = {for (final g in groups) g.id: g.name};
  final flat = [
    for (final sc in scores)
      (
        date: byAssessment[sc.assessmentId]?.assessDate ?? '',
        title: byAssessment[sc.assessmentId]?.title ?? '—',
        group: groupName[byAssessment[sc.assessmentId]?.groupId] ?? '—',
        student: studentName[sc.studentId] ?? '—',
        score: sc.score,
        max: byAssessment[sc.assessmentId]?.maxScore ?? 0,
      ),
  ];
  flat.sort((a, b) {
    final byDate = b.date.compareTo(a.date);
    return byDate != 0 ? byDate : a.student.compareTo(b.student);
  });
  return [
    for (final f in flat)
      [
        f.date,
        f.title,
        f.group,
        f.student,
        f.score,
        f.max,
        f.max > 0 ? ((f.score / f.max) * 100).round() : '',
      ],
  ];
}

// ---------------------------------------------------------------------------
// التحقق من بنية النسخة — `parseBackupJson` في الويب حرفيًا
// (`apiBackup.ts` — عقود v3.2 §9-2)
// ---------------------------------------------------------------------------

/// تحقق جاف من نص نسخة قبل أي كتابة (قراءة فقط — لا لمس للقاعدة).
/// الأخطاء مفاتيح ARB (`settings_settings_api_backup_*` — §8 في
/// تحضير F3-T3) تُحلّ عند العرض؛ بلا نص خام.
///
/// ملحوظة نطاق: هذه الدالة النقية هي السطح المشترك الذي يستدعيه
/// الفيوموديل لملخص ما قبل الاستيراد ويعيد `importJson` التحقق به
/// داخليًا (عقد §9-2) — فهي هنا لأن الواجهة لا تُبنى بلا تحقق؛
/// والتنفيذ الحقيقي للاستيراد (`BackupRepositoryImpl`) عند الخط أ
/// يعيد استخدامها حرفيًا (بلا تنفيذ Supabase في هذه الدالة).
BackupValidation parseBackupJson(String text) {
  final Object? decoded;
  try {
    decoded = jsonDecode(text);
  } catch (_) {
    return const BackupValidation.invalid([
      BackupValidationError('settings_settings_api_backup_not_json'),
    ]);
  }
  if (decoded is! Map<String, dynamic>) {
    return const BackupValidation.invalid([
      BackupValidationError('settings_settings_api_backup_bad_structure'),
    ]);
  }
  final root = decoded;
  // نسخ التطبيق المرجعي القديم (`state`/`extras`) تُرفض برسالة
  // واضحة بدل تخمين تحويل.
  if (root.containsKey('state') || root.containsKey('extras')) {
    return const BackupValidation.invalid([
      BackupValidationError('settings_settings_api_backup_legacy_format'),
    ]);
  }
  if (root['format'] != backupFormat) {
    return const BackupValidation.invalid([
      BackupValidationError('settings_settings_api_backup_unknown_format'),
    ]);
  }
  final versionRaw = root['version'];
  // العدد الصحيح فقط (1.0 مقبولة كما في `Number.isInteger` في الويب).
  if (versionRaw is! num ||
      versionRaw != versionRaw.truncateToDouble() ||
      versionRaw < 1) {
    return const BackupValidation.invalid([
      BackupValidationError('settings_settings_api_backup_version_missing'),
    ]);
  }
  final version = versionRaw.toInt();
  if (version > backupVersion) {
    return BackupValidation.invalid([
      BackupValidationError(
        'settings_settings_api_backup_version_too_new',
        version: version,
        supported: backupVersion,
      ),
    ]);
  }
  final data = root['data'];
  if (data is! Map<String, dynamic>) {
    return const BackupValidation.invalid([
      BackupValidationError('settings_settings_api_backup_data_missing'),
    ]);
  }
  // أخطاء الأقسام تُجمع كلها (بلا توقف عند أول خطأ) كما في الويب.
  final errors = <BackupValidationError>[];
  final counts = <String, int>{};
  for (final spec in backupTables) {
    final v = data[spec.key];
    if (v == null) {
      counts[spec.key] = 0;
      continue;
    }
    if (v is! List) {
      errors.add(
        BackupValidationError(
          'settings_settings_api_backup_section_not_list',
          tableKey: spec.key,
        ),
      );
      continue;
    }
    if (v.any((r) => r is! Map<String, dynamic>)) {
      errors.add(
        BackupValidationError(
          'settings_settings_api_backup_section_bad_rows',
          tableKey: spec.key,
        ),
      );
      continue;
    }
    counts[spec.key] = v.length;
  }
  final rawSettings = data['teacher_settings'];
  var hasSettings = false;
  if (rawSettings != null) {
    if (rawSettings is! Map<String, dynamic>) {
      errors.add(
        const BackupValidationError(
          'settings_settings_api_backup_settings_invalid',
        ),
      );
    } else {
      hasSettings = true;
    }
  }
  if (errors.isNotEmpty) return BackupValidation.invalid(errors);
  final totalRows = counts.values.fold<int>(0, (a, b) => a + b);
  if (totalRows == 0 && !hasSettings) {
    return const BackupValidation.invalid([
      BackupValidationError('settings_settings_api_backup_empty'),
    ]);
  }
  final exportedRaw = root['exported_at'];
  return BackupValidation.valid(
    version: version,
    exportedAt:
        exportedRaw is String ? DateTime.tryParse(exportedRaw) : null,
    sourceTeacherId:
        root['teacher_id'] is String ? root['teacher_id'] as String : null,
    counts: counts,
    hasSettings: hasSettings,
  );
}
