// نماذج النسخ الاحتياطي والتصدير — عقود فيز 2 v2.3 §8-7 (F2-T6).
//
// المصادر (الويب حرفيًا):
// - `src/features/settings/apiBackup.ts` — `BACKUP_TABLES` (28 جدولًا
//   بترتيب اعتماد الاستيراد) + `BackupFile` + `buildBackupDownload`؛
// - `src/features/settings/apiExport.ts` — `CsvKind` + `CSV_KINDS` +
//   `buildCsvFile`؛
// - `src/lib/csv.ts` — `csvEsc`/`toCsv`؛
// - `src/features/settings/apiSettings.ts` — `touchLastExportAt`؛
// - `src/features/notifications/api.ts` — تنبيه النسخة (30 يومًا).
//
// النطاق: تصدير وتنزيل فقط. الاستيراد/الاستعادة مؤجل لقرار مدير/مالك
// لأنه يستبدل بيانات — لا واجهة استيراد ولا كود استيراد هنا إطلاقًا.

/// أنواع ملفات CSV الستة — `CsvKind` في الويب حرفيًا.
enum CsvKind { students, invoices, payments, attendance, scores, expenses }

/// مواصفة جدول في النسخة — `BackupTableSpec` في الويب حرفيًا
/// (المفتاح + تسمية ARB؛ الأعمدة والقيد في طبقة البيانات).
class BackupTableSpec {
  const BackupTableSpec({required this.key, required this.labelKey});

  /// مفتاح القسم في ملف JSON (اسم الجدول).
  final String key;

  /// مفتاح ARB للتسمية العربية/الإنجليزية
  /// (`settings_settings_api_backup_<key>`).
  final String labelKey;
}

/// الترتيب = ترتيب الاستيراد الآمن حسب اعتماد المفاتيح الخارجية
/// (`BACKUP_TABLES` في الويب حرفيًا — 28 جدولًا).
const List<BackupTableSpec> backupTables = [
  BackupTableSpec(key: 'groups', labelKey: 'settings_settings_api_backup_groups'),
  BackupTableSpec(key: 'students', labelKey: 'settings_settings_api_backup_students'),
  BackupTableSpec(key: 'guardians', labelKey: 'settings_settings_api_backup_guardians'),
  BackupTableSpec(key: 'group_waitlist', labelKey: 'settings_settings_api_backup_group_waitlist'),
  BackupTableSpec(key: 'student_notes', labelKey: 'settings_settings_api_backup_student_notes'),
  BackupTableSpec(key: 'enrollments', labelKey: 'settings_settings_api_backup_enrollments'),
  BackupTableSpec(key: 'holidays', labelKey: 'settings_settings_api_backup_holidays'),
  BackupTableSpec(key: 'recurring_expenses', labelKey: 'settings_settings_api_backup_recurring_expenses'),
  BackupTableSpec(key: 'expenses', labelKey: 'settings_settings_api_backup_expenses'),
  BackupTableSpec(key: 'sessions', labelKey: 'settings_settings_api_backup_sessions'),
  BackupTableSpec(key: 'invoices', labelKey: 'settings_settings_api_backup_invoices'),
  BackupTableSpec(key: 'assessments', labelKey: 'settings_settings_api_backup_assessments'),
  BackupTableSpec(key: 'invoice_lines', labelKey: 'settings_settings_api_backup_invoice_lines'),
  BackupTableSpec(key: 'payments', labelKey: 'settings_settings_api_backup_payments'),
  BackupTableSpec(key: 'attendance', labelKey: 'settings_settings_api_backup_attendance'),
  BackupTableSpec(key: 'assessment_questions', labelKey: 'settings_settings_api_backup_assessment_questions'),
  BackupTableSpec(key: 'scores', labelKey: 'settings_settings_api_backup_scores'),
  BackupTableSpec(key: 'guardian_students', labelKey: 'settings_settings_api_backup_guardian_students'),
  BackupTableSpec(key: 'receipt_counters', labelKey: 'settings_settings_api_backup_receipt_counters'),
  BackupTableSpec(key: 'daily_closings', labelKey: 'settings_settings_api_backup_daily_closings'),
  BackupTableSpec(key: 'payment_proofs', labelKey: 'settings_settings_api_backup_payment_proofs'),
  BackupTableSpec(key: 'activity_log', labelKey: 'settings_settings_api_backup_activity_log'),
  BackupTableSpec(key: 'online_exams', labelKey: 'settings_settings_api_backup_online_exams'),
  BackupTableSpec(key: 'exam_attempts', labelKey: 'settings_settings_api_backup_exam_attempts'),
  BackupTableSpec(key: 'guardian_notifications', labelKey: 'settings_settings_api_backup_guardian_notifications'),
  BackupTableSpec(key: 'push_subscriptions', labelKey: 'settings_settings_api_backup_push_subscriptions'),
  BackupTableSpec(key: 'push_digest_log', labelKey: 'settings_settings_api_backup_push_digest_log'),
  BackupTableSpec(key: 'at_risk_followups', labelKey: 'settings_settings_api_backup_at_risk_followups'),
];

/// صيغة ملف النسخة وإصدارها — `BACKUP_FORMAT`/`BACKUP_VERSION` حرفيًا.
const String backupFormat = 'teacher-app-backup';
const int backupVersion = 1;

/// مهلة تنبيه النسخة — 30 يومًا (`BACKUP_DUE_MS` في الويب حرفيًا).
const int backupDueDays = 30;

/// ملف نسخة JSON جاهز للمشاركة — `BackupDownload` في عقد v2.3 §8-7.
class BackupDownload {
  const BackupDownload({
    required this.filename,
    required this.content,
    required this.rowCount,
    required this.tableCount,
  });

  /// `mister-backup-YYYY-MM-DD.json` (عقد §8-7 — لا `teacher-backup`
  /// كما في الويب).
  final String filename;
  final String content;

  /// إجمالي صفوف الجداول (بلا صف الإعدادات).
  final int rowCount;

  /// 28 — عدد الجداول في النسخة.
  final int tableCount;
}

/// ملف CSV جاهز للمشاركة — `CsvDownload` في عقد v2.3 §8-7.
class CsvDownload {
  const CsvDownload({
    required this.filename,
    required this.content,
    required this.rowCount,
  });

  /// `<kind>-YYYY-MM-DD.csv` (عقد §8-7 — مرآة الويب).
  final String filename;

  /// المحتوى مع BOM — جاهز للمشاركة المباشرة.
  final String content;

  /// عدد صفوف البيانات (بلا سطر الترويسات) — من `CsvResult` في
  /// الويب؛ يلزم رسالة النجاح (`settings_export_downloaded`).
  final int rowCount;
}
