import 'package:mister/core/data/fake_database.dart';
import 'package:mister/features/backup/data/backup_repository.dart';
import 'package:mister/features/backup/domain/backup_builders.dart';
import 'package:mister/features/backup/domain/models/backup.dart';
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
}
