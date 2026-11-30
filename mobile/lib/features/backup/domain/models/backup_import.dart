// نماذج الاستيراد — عقود فيز 3 v3.2 §9-2 (F3-T3).
//
// مرآة `apiBackup.ts` حرفيًا: `BackupValidation` + `ImportReport` +
// `TableImportResult`؛ وتكييف الموبايل (عقود §5): عيّنات الأخطاء
// مفاتيح ARB لا نصوص خام (`BackupImportError {tableKey, errorKey}`)،
// وتسميات الجداول مفاتيح ARB (`labelKey` عبر `backupTableLabel`) لا
// نصوص مترجمة مخزّنة في النموذج.
//
// ملحوظة نطاق: `parseBackupJson` (الدالة النقية) و`BackupRepositoryImpl`
// (التنفيذ الحقيقي) طبقة بيانات عند الخط أ — وهذه النماذج هي السطح
// المشترك الذي يعيده `importJson` ويعرضه الفيوموديل، فهي هنا لأن
// الواجهة لا تُبنى بلا أنواعها؛ والتنفيذ الحقيقي يعيد استخدامها
// حرفيًا (بلا تنفيذ Supabase في هذا الملف).

/// خطأ تحقق واحد — مفتاح ARB + بارامتراته (تُحلّ عند العرض في
/// `localizeBackupValidationError` — لا نص مترجم يُخزَّن).
class BackupValidationError {
  const BackupValidationError(
    this.arbKey, {
    this.tableKey,
    this.version,
    this.supported,
  });

  /// مفتاح ARB (`settings_settings_api_backup_*` — §8 في تحضير F3-T3).
  final String arbKey;

  /// جدول القسم (لـ `section_not_list` / `section_bad_rows`) — التسمية
  /// تُحلّ عند العرض من `backupTableLabel`.
  final String? tableKey;

  /// إصدار الملف (لـ `version_too_new`).
  final int? version;

  /// الإصدار المدعوم (لـ `version_too_new`).
  final int? supported;
}

/// نتيجة التحقق الجاف — مرآة `BackupValidation` في الويب حرفيًا، مع
/// تكييف: الأخطاء مفاتيح ARB لا نصوص؛ و`backup` (الملف المفسَّر) لا
/// يُحمل هنا لأن `importJson` يأخذ النص الخام ويعيد التحقق داخليًا
/// (عقد §9-2) — فالملخص (الإصدار/التاريخ/المعرّف/العدّادات) يكفي
/// الواجهة لعرضه قبل التأكيد.
class BackupValidation {
  const BackupValidation.valid({
    required this.version,
    required this.exportedAt,
    required this.sourceTeacherId,
    required this.counts,
    required this.hasSettings,
  })  : ok = true,
        errors = const [];

  const BackupValidation.invalid(this.errors)
      : ok = false,
        version = null,
        exportedAt = null,
        sourceTeacherId = null,
        counts = const {},
        hasSettings = false;

  final bool ok;

  /// أخطاء التحقق (مفاتيح ARB — فارغة عندما `ok`).
  final List<BackupValidationError> errors;

  /// إصدار الملف (صالح فقط).
  final int? version;

  /// تاريخ التصدير من `exported_at` (null = غائب/غير صالح — يُعرض «—»).
  final DateTime? exportedAt;

  /// معرّف حساب المصدر (لمقارنة «من حساب تاني» — معلوماتي فقط).
  final String? sourceTeacherId;

  /// عدد صفوف كل جدول معروف في الملف (الغائب = 0) — لملخص ما قبل
  /// الاستيراد (صالح فقط).
  final Map<String, int> counts;

  /// هل يحمل الملف صف إعدادات؟
  final bool hasSettings;
}

/// نتيجة جدول واحد في تقرير الاستيراد — مرآة `TableImportResult`
/// حرفيًا (التسمية تُحلّ عند العرض من `backupTableLabel`).
class TableImportResult {
  const TableImportResult({
    required this.key,
    required this.imported,
    required this.skipped,
    required this.failed,
  });

  /// مفتاح الجدول (`groups` … `at_risk_followups`).
  final String key;
  final int imported;
  final int skipped;
  final int failed;
}

/// عيّنة خطأ صف فاشل — تكييف موبايل (عقود §5): مفتاحا ARB
/// يُحلَّان عند العرض (`label: message`)؛ بلا نص خادم خام أبدًا.
class BackupImportError {
  const BackupImportError({required this.tableKey, required this.errorKey});

  /// جدول الصف الفاشل (تسميته تُحلّ عند العرض).
  final String tableKey;

  /// مفتاح ARB للخطأ (من `mapSupabaseError` في التنفيذ الحقيقي).
  final String errorKey;
}

/// تقرير الاستيراد النهائي — مرآة `ImportReport` حرفيًا.
class BackupImportReport {
  const BackupImportReport({
    required this.tables,
    required this.totalImported,
    required this.totalSkipped,
    required this.totalFailed,
    required this.settingsUpdated,
    required this.errorSamples,
  });

  /// نتيجة كل جدول (الـ28 — الواجهة تعرض النشط فقط).
  final List<TableImportResult> tables;
  final int totalImported;
  final int totalSkipped;
  final int totalFailed;

  /// هل دُمجت إعدادات المدرس؟
  final bool settingsUpdated;

  /// عيّنات أخطاء الصفوف الفاشلة (بحد أقصى 5 في التنفيذ الحقيقي).
  final List<BackupImportError> errorSamples;
}
