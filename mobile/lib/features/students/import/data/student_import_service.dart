import 'package:mister/features/groups/data/groups_repository.dart';
import 'package:mister/features/students/data/bulk_import_errors.dart';
import 'package:mister/features/students/data/students_repository.dart';
import 'package:mister/features/students/domain/models/bulk_import.dart';
import 'package:mister/features/students/import/domain/import_logic.dart';

/// عنصر حفظ واحد من معاينة الملف: صف مصنّف + قرار تضمين المكرر.
class FileImportItem {
  const FileImportItem({
    required this.classified,
    this.includeDuplicate = false,
  });

  final ClassifiedRow classified;

  /// تضمين صف مكرر قسرًا باختيار المدرّس في المعاينة.
  final bool includeDuplicate;
}

/// فشل صف واحد بعرضه النهائي: رقم الصف + الاسم + سبب قاموسي.
class ImportFailureLine {
  const ImportFailureLine({
    required this.rowNumber,
    required this.name,
    required this.reason,
  });

  final int rowNumber;
  final String name;
  final ImportReason reason;
}

/// نتيجة حفظ استيراد الملف — مرآة `FileImportResult` في الويب
/// (الأخطاء خطوط منظمة بدل نصوص مترجمة — الترجمة عند العرض).
class FileImportResult {
  const FileImportResult({
    required this.created,
    required this.enrolled,
    required this.skipped,
    required this.failed,
    required this.errors,
  });

  final int created;
  final int enrolled;
  final int skipped;
  final int failed;
  final List<ImportFailureLine> errors;
}

/// نتيجة الاستيراد النصي السريع — مرآة `QuickImportResult`.
class QuickImportResult {
  const QuickImportResult({
    required this.created,
    required this.enrolled,
    required this.skippedLines,
    required this.errors,
  });

  final int created;
  final int enrolled;

  /// أسطر بلا اسم (تُتخطى ولا تُرسل أصلًا).
  final int skippedLines;
  final List<ImportFailureLine> errors;
}

/// تنسيق استيراد الطلاب (ملف + نص) فوق `importStudentsBulk` —
/// مرآة `students/import/api.ts` + `settings/apiImport.ts` في الويب:
/// فشل أي صف يفشل الصف وحده ولا يوقف بقية الصفوف أبدًا، وصف بلا
/// نتيجة في المخرجات يُحسب فاشلًا دفاعيًا لا مفقودًا.
/// اسم ولي الأمر الافتراضي («ولي أمر {أول اسم}») قيمة مخزّنة
/// مترجمة — تمرّره طبقة العرض دالةً (`guardianNameFor`) لأن طبقة
/// البيانات بلا سياق ترجمة.
abstract class StudentImportService {
  Future<FileImportResult> importFromFile(
    String teacherId,
    List<FileImportItem> items, {
    String? groupId,
    required String Function(String firstName) guardianNameFor,
  });

  Future<QuickImportResult> quickImport(
    String teacherId,
    String text, {
    required String Function(String firstName) guardianNameFor,
  });
}

class StudentImportServiceImpl implements StudentImportService {
  StudentImportServiceImpl(this._students, this._groups);

  final StudentsRepository _students;
  final GroupsRepository _groups;

  static String _firstName(String name) => name.split(RegExp(r'\s+')).first;

  @override
  Future<FileImportResult> importFromFile(
    String teacherId,
    List<FileImportItem> items, {
    String? groupId,
    required String Function(String firstName) guardianNameFor,
  }) async {
    var created = 0;
    var enrolled = 0;
    var skipped = 0;
    var failed = 0;
    final errors = <ImportFailureLine>[];
    final rows = <BulkImportRow>[];
    final byRowNumber = <int, ClassifiedRow>{};

    for (final item in items) {
      final classified = item.classified;
      final shouldImport = classified.status == ImportRowStatus.ready ||
          (classified.status == ImportRowStatus.duplicate &&
              item.includeDuplicate);
      if (!shouldImport) {
        skipped += 1;
        continue;
      }
      final row = classified.row;
      byRowNumber[row.rowNumber] = classified;
      rows.add(BulkImportRow(
        rowNumber: row.rowNumber,
        student: BulkStudentInput(
          name: row.name,
          grade: row.grade,
          school: row.school,
          phone: row.phone,
          // ولي الأمر الافتراضي مثل الاستيراد النصي: «ولي أمر {أول اسم}»
          guardianName:
              row.guardianName ?? guardianNameFor(_firstName(row.name)),
          guardianPhone: row.guardianPhone,
          levelNote: row.levelNote,
        ),
        enrollments: groupId == null
            ? const []
            : [
                AtomicEnrollmentInput(
                  groupId: groupId,
                  priceOverride: classified.priceOverride,
                ),
              ],
        // الكود غير المكرر يُمرَّر صراحة (التريجر يحترمه) — ذهاب/إياب
        // التصدير والاستيراد بلا فقدان أكواد.
        publicCode: row.code,
      ),);
    }

    final outcomes = await _students.importStudentsBulk(teacherId, rows);
    final seen = <int>{};
    for (final outcome in outcomes) {
      seen.add(outcome.rowNumber);
      final classified = byRowNumber[outcome.rowNumber];
      if (!outcome.ok) {
        failed += 1;
        errors.add(ImportFailureLine(
          rowNumber: outcome.rowNumber,
          name: classified?.row.name ?? '',
          reason: mapBulkImportRowError(outcome.errorMarker,
                  code: classified?.row.code,) ??
              const ImportReason('students_imp_api_add_failed'),
        ),);
        continue;
      }
      created += 1;
      if (groupId != null) enrolled += 1;
    }
    // دفاعًا: أي صف بلا نتيجة في المخرجات يُحسب فاشلًا لا مفقودًا.
    for (final row in rows) {
      if (seen.contains(row.rowNumber)) continue;
      failed += 1;
      errors.add(ImportFailureLine(
        rowNumber: row.rowNumber,
        name: byRowNumber[row.rowNumber]?.row.name ?? '',
        reason: const ImportReason('students_imp_api_add_failed'),
      ),);
    }
    return FileImportResult(
      created: created,
      enrolled: enrolled,
      skipped: skipped,
      failed: failed,
      errors: errors,
    );
  }

  @override
  Future<QuickImportResult> quickImport(
    String teacherId,
    String text, {
    required String Function(String firstName) guardianNameFor,
  }) async {
    var created = 0;
    var enrolled = 0;
    var skippedLines = 0;
    final errors = <ImportFailureLine>[];
    final groups = await _groups.list(teacherId);
    final rows = <BulkImportRow>[];
    final lineMeta = <({String name, bool hadGroup})>[];

    for (final raw in text.split(RegExp(r'\r?\n'))) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      final parts = line.split(',').map((p) => p.trim()).toList();
      final name = parts.isNotEmpty ? parts[0] : '';
      if (name.isEmpty) {
        skippedLines += 1;
        continue;
      }
      final phone = parts.length > 1 && parts[1].isNotEmpty ? parts[1] : null;
      final groupText = parts.length > 2 ? parts[2] : '';
      // مطابقة المجموعة باحتواء الاسم في أي اتجاه، وإلا أول مجموعة.
      ({String id})? group;
      if (groupText.isNotEmpty) {
        for (final g in groups) {
          if (g.name.contains(groupText) || groupText.contains(g.name)) {
            group = (id: g.id);
            break;
          }
        }
      }
      group ??= groups.isNotEmpty ? (id: groups.first.id) : null;
      rows.add(BulkImportRow(
        rowNumber: rows.length + 1,
        student: BulkStudentInput(
          name: name,
          phone: phone,
          guardianName: guardianNameFor(_firstName(name)),
        ),
        enrollments: group == null
            ? const []
            : [AtomicEnrollmentInput(groupId: group.id)],
      ),);
      lineMeta.add((name: name, hadGroup: group != null));
    }

    final outcomes = await _students.importStudentsBulk(teacherId, rows);
    final seen = <int>{};
    for (final outcome in outcomes) {
      seen.add(outcome.rowNumber);
      final meta =
          outcome.rowNumber >= 1 && outcome.rowNumber <= lineMeta.length
              ? lineMeta[outcome.rowNumber - 1]
              : null;
      if (!outcome.ok) {
        errors.add(ImportFailureLine(
          rowNumber: outcome.rowNumber,
          name: meta?.name ?? '',
          reason: mapBulkImportRowError(outcome.errorMarker) ??
              const ImportReason('settings_settings_api_add_failed'),
        ),);
        continue;
      }
      created += 1;
      if (meta?.hadGroup ?? false) enrolled += 1;
    }
    // دفاعًا: أي سطر بلا نتيجة في المخرجات يُحسب خطأً لا مفقودًا.
    for (final row in rows) {
      if (seen.contains(row.rowNumber)) continue;
      errors.add(ImportFailureLine(
        rowNumber: row.rowNumber,
        name: lineMeta[row.rowNumber - 1].name,
        reason: const ImportReason('settings_settings_api_add_failed'),
      ),);
    }
    return QuickImportResult(
      created: created,
      enrolled: enrolled,
      skippedLines: skippedLines,
      errors: errors,
    );
  }
}
