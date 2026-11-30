import 'dart:convert';

import 'package:mister/core/data/fake_database.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/backup/data/backup_repository.dart';
import 'package:mister/features/backup/domain/backup_builders.dart';
import 'package:mister/features/backup/domain/models/backup.dart';
import 'package:mister/features/backup/domain/models/backup_import.dart';
import 'package:mister/l10n/app_localizations_ar.dart';

/// التنفيذ الوهمي (وضع USE_FAKE_DATA) — نفس واجهة عقد v2.3.
///
/// الصفوف الحقيقية من بذور `FakeDatabase` (مرآة `fetchBackup`):
/// المجموعات (4) + الطلاب (10) + قوائم الانتظار (3) + التسجيلات
/// (13) + الإجازات (1) + التقييمات (4) + الدرجات (10) + سجل النشاط
/// (7) + صف الإعدادات — إجمالي 52 صفًا. الجداول العشرون الأخرى
/// بلا صفوف مزروعة في Fake فتُصدَّر قوائم فارغة (لا بيانات مخترعة):
/// أولياء الأمور (بياناتهم مضمّنة في صف الطالب في هذا التطبيق)،
/// الملاحظات، المصروفات الثابتة/المصروفات، الحصص (المخزّنة — الحصص
/// المولّدة من قواعد المجموعات ليست صفوفًا مخزّنة)، الفواتير وبنودها،
/// الدفعات، الحضور، أسئلة التقييمات، ربط الأولياء، عدّادات الإيصالات،
/// إغلاقات الخزنة، إثباتات الدفع، الامتحانات الإلكترونية ومحاولاتها،
/// تنبيهات الوصول/المغادرة، اشتراكات Push وسجل الملخص، ومتابعات
/// المعرّضين. وCSV كذلك: الطلاب والدرجات بصفوف حقيقية، والأنواع
/// الأربعة الأخرى ترويسات فقط في وضع Fake.
///
/// المدرّس الوهمي هو المالك (بيانات العرض كلها لمساحة مالك).
class FakeBackupRepository implements BackupRepository {
  final FakeDatabase _db = FakeDatabase.instance;

  @override
  Future<bool> isOwner(String teacherId) async => true;

  @override
  Future<DateTime?> lastExportAt(String teacherId) async =>
      _db.teacherSettings.lastExportAt;

  @override
  Future<BackupDownload> exportJson(String teacherId) async {
    final exportedAt = FakeDatabase.nowFn();
    final tableRows = <String, List<Map<String, dynamic>>>{
      'groups': _db.groups.map(groupRow).toList(),
      'students': _db.students.map(studentRow).toList(),
      'group_waitlist': _db.waitlist.map(waitlistRow).toList(),
      'enrollments': _db.enrollments.map(enrollmentRow).toList(),
      'holidays': _db.holidays.map(holidayRow).toList(),
      'assessments': _db.assessments.map(assessmentRow).toList(),
      'scores': _db.scores.map(scoreRow).toList(),
      'activity_log': _db.activityLog.map(activityRow).toList(),
    };
    final file = buildBackupFile(
      teacherId: teacherId,
      exportedAt: exportedAt,
      settingsRow: teacherSettingsRow(_db.teacherSettings),
      tableRows: tableRows,
    );
    var rowCount = 0;
    final data = file['data'] as Map<String, dynamic>;
    for (final spec in backupTables) {
      rowCount += (data[spec.key] as List).length;
    }
    return BackupDownload(
      filename: backupFileName(exportedAt),
      content: backupFileContent(file),
      rowCount: rowCount,
      tableCount: backupTables.length,
    );
  }

  @override
  Future<CsvDownload> exportCsv(String teacherId, CsvKind kind) async {
    // الترويسات المترجمة من ARB — والتنفيذ الوهمي عربي أولًا
    // (AppLocalizationsAr) كما في باقي النصوص المضمّنة في Fake
    // (تنبيهات FakeNotificationsRepository مثلًا)؛ والتنفيذ الحقيقي
    // يحقن ترجمة اللغة الحالية عند بنائه (انظر الواجهة).
    final l10n = AppLocalizationsAr();
    final rows = switch (kind) {
      CsvKind.students => studentsCsvRows(
          l10n: l10n,
          students: _db.students,
          groups: _db.groups,
          enrollments: _db.enrollments,
        ),
      CsvKind.scores => scoresCsvRows(
          scores: _db.scores,
          assessments: _db.assessments,
          students: _db.students,
          groups: _db.groups,
        ),
      // بلا صفوف مزروعة في Fake — ترويسات فقط.
      CsvKind.invoices ||
      CsvKind.payments ||
      CsvKind.attendance ||
      CsvKind.expenses => const <List<Object?>>[],
    };
    return CsvDownload(
      filename: csvFileName(kind, FakeDatabase.nowFn()),
      content: buildCsvContent(csvHeaders(l10n, kind), rows),
      rowCount: rows.length,
    );
  }

  @override
  Future<void> touchLastExportAt(String teacherId) async {
    _db.teacherSettings = _db.teacherSettings.copyWith(
      lastExportAt: FakeDatabase.nowFn(),
    );
  }

  @override
  Future<BackupImportReport> importJson(
    String teacherId,
    String jsonText,
  ) async {
    // يعيد التحقق داخليًا كما في العقد — ملف غير صالح ← AppError
    // بمفتاح التحقق الأول (نفس ما يفعله التنفيذ الحقيقي).
    final validation = parseBackupJson(jsonText);
    if (!validation.ok) {
      throw AppError(
        kind: AppErrorKind.validation,
        arbKey: validation.errors.first.arbKey,
      );
    }
    // محاكاة الاستيراد على البذور الحالية فقط — بلا كتابة في
    // FakeDatabase (الكتابة الحقيقية في `BackupRepositoryImpl` عند
    // الخط أ): الصف الموجود بنفس الهوية يُتخطى، والجديد يُحسب
    // مستورَدًا؛ فاستيراد نسخة صدّرها الـFake نفسه = كل شيء متخطى
    // (اختبار الذهاب والإياب). الجداول الـ28 كلها في التقرير كما في
    // الويب (الواجهة تعرض النشط فقط).
    final data =
        (jsonDecode(jsonText) as Map<String, dynamic>)['data']
            as Map<String, dynamic>;
    final tables = <TableImportResult>[];
    var totalImported = 0;
    var totalSkipped = 0;
    for (final spec in backupTables) {
      final raw = data[spec.key];
      final rows = raw is List ? raw : const <Object?>[];
      final existing = _existingKeys(spec.key);
      var imported = 0;
      var skipped = 0;
      for (final row in rows) {
        if (row is Map<String, dynamic> &&
            existing.contains(_rowPk(spec.key, row))) {
          skipped++;
        } else {
          imported++;
        }
      }
      tables.add(
        TableImportResult(
          key: spec.key,
          imported: imported,
          skipped: skipped,
          failed: 0,
        ),
      );
      totalImported += imported;
      totalSkipped += skipped;
    }
    return BackupImportReport(
      tables: tables,
      totalImported: totalImported,
      totalSkipped: totalSkipped,
      totalFailed: 0,
      settingsUpdated: validation.hasSettings,
      errorSamples: const [],
    );
  }

  /// هويات الصفوف الموجودة في بذور الـFake لجدول ما — للجداول
  /// المزروعة فقط (الثمانية)؛ الباقي فارغ في الـFake فكل صفه جديد.
  Set<String> _existingKeys(String tableKey) => switch (tableKey) {
    'groups' => _db.groups.map((g) => g.id).toSet(),
    'students' => _db.students.map((s) => s.id).toSet(),
    'group_waitlist' => _db.waitlist.map((w) => w.id).toSet(),
    'enrollments' => _db.enrollments.map((e) => e.id).toSet(),
    'holidays' => _db.holidays.map((h) => h.id).toSet(),
    'assessments' => _db.assessments.map((a) => a.id).toSet(),
    'scores' =>
      _db.scores.map((s) => '${s.assessmentId}|${s.studentId}').toSet(),
    'activity_log' => _db.activityLog.map((a) => a.id).toSet(),
    _ => const <String>{},
  };

  /// مفتاح الصف داخل نطاق المدرس (مرآة `pkKeyOf` في الويب — للدرجات
  /// المفتاح المركّب `assessment_id|student_id`؛ والباقي `id`).
  String _rowPk(String tableKey, Map<String, dynamic> row) =>
      tableKey == 'scores'
          ? '${row['assessment_id']}|${row['student_id']}'
          : row['id']?.toString() ?? '';
}
