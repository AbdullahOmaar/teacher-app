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
// النطاق: تصدير وتنزيل + استيراد/استعادة (عقود فيز 3 v3.2 §9-2 —
// الاستيراد إضافي فقط: الموجود بنفس الهوية يُتخطى، بلا حذف ولا
// استبدال؛ والإعدادات تُدمج بمسارها الخاص).
//
// ملحوظة: ملف `backup_import.dart` المجاور يحمل نماذج الاستيراد
// (`BackupValidation`/`BackupImportReport`/…) — وهذا الملف يحمل
// مواصفات الجداول وملفات التنزيل المشتركة بين التصدير والاستيراد.

/// أنواع ملفات CSV الستة — `CsvKind` في الويب حرفيًا.
enum CsvKind { students, invoices, payments, attendance, scores, expenses }

/// مواصفة جدول في النسخة — `BackupTableSpec` في الويب حرفيًا
/// (المفتاح + تسمية ARB + الأعمدة حرفيًا + حقول الهوية).
class BackupTableSpec {
  const BackupTableSpec({
    required this.key,
    required this.labelKey,
    required this.columns,
    required this.pk,
  });

  /// مفتاح القسم في ملف JSON (اسم الجدول).
  final String key;

  /// مفتاح ARB للتسمية العربية/الإنجليزية
  /// (`settings_settings_api_backup_<key>`).
  final String labelKey;

  /// أعمدة الجدول حرفيًا — القائمة البيضاء للتصدير والاستيراد معًا
  /// (لا عمود خارجها يُقرأ أو يُكتب أبدًا).
  final List<String> columns;

  /// حقول الهوية داخل نطاق المدرس (لكشف الموجود وتخطّيه عند
  /// الاستيراد).
  final List<String> pk;
}

/// الترتيب = ترتيب الاستيراد الآمن حسب اعتماد المفاتيح الخارجية
/// (`BACKUP_TABLES` في الويب حرفيًا — 28 جدولًا).
const List<BackupTableSpec> backupTables = [
  BackupTableSpec(
    key: 'groups',
    labelKey: 'settings_settings_api_backup_groups',
    columns: ['id', 'teacher_id', 'name', 'billing_type', 'price', 'days', 'start_time', 'duration_minutes', 'room', 'capacity', 'assistant_name', 'links', 'archived_at', 'created_at', 'updated_at'],
    pk: ['id'],
  ),
  BackupTableSpec(
    key: 'students',
    labelKey: 'settings_settings_api_backup_students',
    columns: ['id', 'teacher_id', 'public_code', 'name', 'grade', 'school', 'paused', 'phone', 'guardian_name', 'guardian_phone', 'level_note', 'created_at', 'updated_at'],
    pk: ['id'],
  ),
  BackupTableSpec(
    key: 'guardians',
    labelKey: 'settings_settings_api_backup_guardians',
    columns: ['id', 'teacher_id', 'user_id', 'display_name', 'phone', 'created_at', 'updated_at'],
    pk: ['id'],
  ),
  BackupTableSpec(
    key: 'group_waitlist',
    labelKey: 'settings_settings_api_backup_group_waitlist',
    columns: ['id', 'teacher_id', 'group_id', 'name', 'phone', 'note', 'source', 'wants_trial', 'created_at'],
    pk: ['id'],
  ),
  BackupTableSpec(
    key: 'student_notes',
    labelKey: 'settings_settings_api_backup_student_notes',
    columns: ['id', 'teacher_id', 'student_id', 'note_date', 'text', 'created_at'],
    pk: ['id'],
  ),
  BackupTableSpec(
    key: 'enrollments',
    labelKey: 'settings_settings_api_backup_enrollments',
    columns: ['id', 'teacher_id', 'student_id', 'group_id', 'price_override', 'prepaid_sessions', 'created_at'],
    pk: ['id'],
  ),
  BackupTableSpec(
    key: 'holidays',
    labelKey: 'settings_settings_api_backup_holidays',
    columns: ['id', 'teacher_id', 'holiday_date', 'name', 'created_at'],
    pk: ['id'],
  ),
  BackupTableSpec(
    key: 'recurring_expenses',
    labelKey: 'settings_settings_api_backup_recurring_expenses',
    columns: ['id', 'teacher_id', 'category', 'amount', 'note', 'created_at', 'updated_at'],
    pk: ['id'],
  ),
  BackupTableSpec(
    key: 'expenses',
    labelKey: 'settings_settings_api_backup_expenses',
    columns: ['id', 'teacher_id', 'expense_date', 'category', 'amount', 'note', 'created_at'],
    pk: ['id'],
  ),
  BackupTableSpec(
    key: 'sessions',
    labelKey: 'settings_settings_api_backup_sessions',
    columns: ['id', 'teacher_id', 'group_id', 'session_date', 'start_time', 'duration_minutes', 'kind', 'status', 'origin_session_id', 'note', 'created_at', 'updated_at'],
    pk: ['id'],
  ),
  BackupTableSpec(
    key: 'invoices',
    labelKey: 'settings_settings_api_backup_invoices',
    columns: ['id', 'teacher_id', 'student_id', 'group_id', 'period_month', 'created_at'],
    pk: ['id'],
  ),
  BackupTableSpec(
    key: 'assessments',
    labelKey: 'settings_settings_api_backup_assessments',
    columns: ['id', 'teacher_id', 'group_id', 'title', 'type', 'assess_date', 'max_score', 'pass_score', 'created_at', 'updated_at'],
    pk: ['id'],
  ),
  BackupTableSpec(
    key: 'invoice_lines',
    labelKey: 'settings_settings_api_backup_invoice_lines',
    columns: ['id', 'teacher_id', 'invoice_id', 'line_type', 'description', 'amount', 'reason', 'created_at'],
    pk: ['id'],
  ),
  BackupTableSpec(
    key: 'payments',
    labelKey: 'settings_settings_api_backup_payments',
    columns: ['id', 'teacher_id', 'invoice_id', 'amount', 'method', 'paid_on', 'receipt_no', 'reverses_payment_id', 'voided', 'created_at'],
    pk: ['id'],
  ),
  BackupTableSpec(
    key: 'attendance',
    labelKey: 'settings_settings_api_backup_attendance',
    columns: ['teacher_id', 'session_id', 'student_id', 'status', 'homework_done', 'starred', 'left_at', 'created_at', 'updated_at'],
    pk: ['session_id', 'student_id'],
  ),
  BackupTableSpec(
    key: 'assessment_questions',
    labelKey: 'settings_settings_api_backup_assessment_questions',
    columns: ['id', 'teacher_id', 'assessment_id', 'position', 'type', 'text', 'options', 'correct_answer', 'points', 'created_at'],
    pk: ['id'],
  ),
  BackupTableSpec(
    key: 'scores',
    labelKey: 'settings_settings_api_backup_scores',
    columns: ['teacher_id', 'assessment_id', 'student_id', 'score', 'source', 'exam_attempt_id', 'created_at', 'updated_at'],
    pk: ['assessment_id', 'student_id'],
  ),
  BackupTableSpec(
    key: 'guardian_students',
    labelKey: 'settings_settings_api_backup_guardian_students',
    columns: ['teacher_id', 'guardian_id', 'student_id', 'relationship', 'created_at'],
    pk: ['guardian_id', 'student_id'],
  ),
  BackupTableSpec(
    key: 'receipt_counters',
    labelKey: 'settings_settings_api_backup_receipt_counters',
    columns: ['teacher_id', 'counter_year', 'last_number'],
    pk: ['counter_year'],
  ),
  BackupTableSpec(
    key: 'daily_closings',
    labelKey: 'settings_settings_api_backup_daily_closings',
    columns: ['id', 'teacher_id', 'closing_date', 'expected_cash', 'expected_electronic', 'expenses_total', 'counted_cash', 'counted_electronic', 'note', 'closed_by', 'created_at', 'updated_at'],
    pk: ['id'],
  ),
  BackupTableSpec(
    key: 'payment_proofs',
    labelKey: 'settings_settings_api_backup_payment_proofs',
    columns: ['id', 'teacher_id', 'guardian_id', 'student_id', 'invoice_id', 'amount', 'method', 'storage_path', 'status', 'rejection_reason', 'reviewed_by', 'reviewed_at', 'payment_id', 'uploaded_at', 'created_at', 'updated_at'],
    pk: ['id'],
  ),
  BackupTableSpec(
    key: 'activity_log',
    labelKey: 'settings_settings_api_backup_activity_log',
    columns: ['id', 'teacher_id', 'actor_id', 'actor_role', 'actor_name', 'event_type', 'entity_type', 'entity_id', 'entity_label', 'details', 'created_at'],
    pk: ['id'],
  ),
  BackupTableSpec(
    key: 'online_exams',
    labelKey: 'settings_settings_api_backup_online_exams',
    columns: ['id', 'teacher_id', 'assessment_id', 'group_id', 'status', 'duration_minutes', 'max_attempts', 'starts_at', 'ends_at', 'allow_review', 'shuffle_questions', 'shuffle_options', 'created_at', 'updated_at'],
    pk: ['id'],
  ),
  BackupTableSpec(
    key: 'exam_attempts',
    labelKey: 'settings_settings_api_backup_exam_attempts',
    columns: ['id', 'teacher_id', 'exam_id', 'student_id', 'attempt_no', 'status', 'seed', 'presentation', 'answers', 'started_at', 'submitted_at', 'score', 'max_score', 'pct', 'score_posted', 'created_at', 'updated_at'],
    pk: ['id'],
  ),
  BackupTableSpec(
    key: 'guardian_notifications',
    labelKey: 'settings_settings_api_backup_guardian_notifications',
    columns: ['id', 'teacher_id', 'student_id', 'guardian_id', 'session_id', 'kind', 'event_at', 'read_at', 'created_at'],
    pk: ['id'],
  ),
  BackupTableSpec(
    key: 'push_subscriptions',
    labelKey: 'settings_settings_api_backup_push_subscriptions',
    columns: ['id', 'teacher_id', 'subscriber_kind', 'user_id', 'portal_token_id', 'guardian_id', 'student_id', 'endpoint', 'p256dh', 'auth', 'user_agent', 'is_active', 'disabled_at', 'disabled_reason', 'failure_count', 'last_success_at', 'last_failure_at', 'created_at', 'updated_at'],
    pk: ['id'],
  ),
  BackupTableSpec(
    key: 'push_digest_log',
    labelKey: 'settings_settings_api_backup_push_digest_log',
    columns: ['id', 'teacher_id', 'digest_date', 'sessions_count', 'overdue_count', 'overdue_amount', 'sent_at'],
    pk: ['digest_date'],
  ),
  BackupTableSpec(
    key: 'at_risk_followups',
    labelKey: 'settings_settings_api_backup_at_risk_followups',
    columns: ['id', 'teacher_id', 'student_id', 'followed_by', 'followed_at', 'note'],
    pk: ['id'],
  ),
];

/// أعمدة صف `teacher_settings` في النسخة — `SETTINGS_COLS` في
/// `apiShared.ts` حرفيًا (تُقرأ عند التصدير وتُكتب عند دمج الإعدادات
/// في الاستيراد — بلا `last_export_at` أبدًا عند الاستيراد).
const List<String> settingsColumns = [
  'teacher_id',
  'whatsapp_template',
  'center_share_percent',
  'reminder_minutes',
  'theme',
  'brand_name',
  'brand_logo_path',
  'brand_accent',
  'push_daily_digest_enabled',
  'push_daily_digest_time',
  'push_daily_digest_last_sent_on',
  'mascot_accessory',
  'show_mascot',
  'portal_link_ttl_days',
  'portal_guardian_show_attendance',
  'portal_guardian_show_scores',
  'portal_guardian_show_notes',
  'portal_guardian_show_money',
  'portal_guardian_show_groups',
  'portal_student_show_schedule',
  'portal_student_show_homework',
  'portal_student_show_grades',
  'portal_student_show_money',
  'portal_student_show_content',
  'last_export_at',
  'created_at',
  'updated_at',
  'print_font',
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
