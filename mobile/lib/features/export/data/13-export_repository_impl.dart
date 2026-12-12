import 'package:mister/core/data/services.dart';
import 'package:mister/features/export/data/export_repository.dart';
import 'package:mister/features/export/domain/csv_builder.dart';
import 'package:mister/features/export/domain/csv_tables.dart';
import 'package:mister/features/students/domain/models/bulk_import.dart';
import 'package:mister/features/students/data/students_repository.dart';

/// تنفيذ التصدير — نفس استعلامات `src/features/settings/apiExport.ts`
/// بنفس الأعمدة والأعمدة المدمجة، ونفس صياغة الملف النهائي.
class ExportRepositoryImpl implements ExportRepository {
  ExportRepositoryImpl(this._service, this._students);

  final SupabaseService _service;
  final StudentsRepository _students;

  /// صفحة التصدير = ١٠٠٠ صف كما `fetchPaged` في الويب، لتفادي حد
  /// PostgREST الافتراضي.
  static const int _pageSize = 1000;

  Future<List<Map<String, Object?>>> _fetchAll(
    String table, {
    required String columns,
    required String teacherId,
    required String orderColumn,
  }) async {
    final all = <Map<String, Object?>>[];
    var from = 0;
    while (true) {
      final page = await _service.selectPaged(
        table,
        columns: columns,
        filters: {'teacher_id': teacherId},
        orderColumn: orderColumn,
        from: from,
        to: from + _pageSize - 1,
      );
      all.addAll(page);
      if (page.length < _pageSize) break;
      from += _pageSize;
    }
    return all;
  }

  Future<CsvTable> _table(
    CsvKind kind,
    String teacherId,
    ExportLabels labels,
    String Function(String?) methodLabel,
    String Function(String?) statusLabel,
  ) async {
    switch (kind) {
      case CsvKind.students:
        final students = await _fetchAll(
          'students',
          columns:
              'id, public_code, name, grade, school, paused, phone, guardian_name, guardian_phone, level_note',
          teacherId: teacherId,
          orderColumn: 'created_at',
        );
        final groups = await _fetchAll(
          'groups',
          columns: 'id, name',
          teacherId: teacherId,
          orderColumn: 'created_at',
        );
        final enrollments = await _fetchAll(
          'enrollments',
          columns: 'student_id, group_id',
          teacherId: teacherId,
          orderColumn: 'created_at',
        );
        return studentsTable(
          students: students,
          groups: groups,
          enrollments: enrollments,
          labels: labels,
        );
      case CsvKind.invoices:
        final invoices = await _fetchAll(
          'invoices',
          columns:
              'id, period_month, students(name, public_code), groups(name)',
          teacherId: teacherId,
          orderColumn: 'created_at',
        );
        final balances = await _fetchAll(
          'invoice_balances',
          columns: 'invoice_id, total, paid, balance',
          teacherId: teacherId,
          orderColumn: 'invoice_id',
        );
        return invoicesTable(
          invoices: invoices,
          balances: balances,
          labels: labels,
        );
      case CsvKind.payments:
        final payments = await _fetchAll(
          'payments',
          columns:
              'paid_on, receipt_no, amount, method, invoices(period_month, students(name))',
          teacherId: teacherId,
          orderColumn: 'created_at',
        );
        return paymentsTable(
          payments: payments,
          labels: labels,
          methodLabel: methodLabel,
        );
      case CsvKind.attendance:
        final rows = await _fetchAll(
          'attendance',
          columns:
              'status, sessions!inner(session_date, groups(name)), students(name)',
          teacherId: teacherId,
          orderColumn: 'id',
        );
        return attendanceTable(
          rows: rows.where((r) => r['status'] != null).toList(),
          labels: labels,
          statusLabel: statusLabel,
        );
      case CsvKind.scores:
        final rows = await _fetchAll(
          'scores',
          columns:
              'score, assessments!inner(title, assess_date, max_score, groups(name)), students(name)',
          teacherId: teacherId,
          orderColumn: 'id',
        );
        return scoresTable(rows: rows, labels: labels);
      case CsvKind.expenses:
        final expenses = await _fetchAll(
          'expenses',
          columns: 'expense_date, category, amount, note',
          teacherId: teacherId,
          orderColumn: 'created_at',
        );
        return expensesTable(expenses: expenses, labels: labels);
    }
  }

  @override
  Future<ExportFile> buildCsv({
    required String teacherId,
    required CsvKind kind,
    required ExportLabels labels,
    required String Function(String? method) methodLabel,
    required String Function(String? status) statusLabel,
    required DateTime now,
  }) async {
    final table = await _table(
      kind,
      teacherId,
      labels,
      methodLabel,
      statusLabel,
    );
    return ExportFile(
      filename: csvFilename(kind.name, now),
      content: csvFileContent(table.headers, table.rows),
      rowCount: table.rows.length,
    );
  }

  @override
  Future<QuickImportResult> quickImport({
    required String teacherId,
    required String text,
    required String guardianDefaultPrefix,
  }) async {
    final groups = await _fetchAll(
      'groups',
      columns: 'id, name',
      teacherId: teacherId,
      orderColumn: 'created_at',
    );
    final rows = <BulkImportRow>[];
    var skipped = 0;
    for (final raw in text.split(RegExp(r'\r?\n'))) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      final parts = line.split(',').map((p) => p.trim()).toList();
      final name = parts.isNotEmpty ? parts[0] : '';
      if (name.isEmpty) {
        skipped += 1;
        continue;
      }
      final phone = parts.length > 1 && parts[1].isNotEmpty ? parts[1] : null;
      final groupText = parts.length > 2 ? parts[2] : '';
      Map<String, Object?>? match;
      if (groupText.isNotEmpty) {
        for (final g in groups) {
          final groupName = g['name']?.toString() ?? '';
          if (groupName.contains(groupText) || groupText.contains(groupName)) {
            match = g;
            break;
          }
        }
      }
      match ??= groups.isEmpty ? null : groups.first;
      final firstName = name.split(RegExp(r'\s+')).first;
      rows.add(
        BulkImportRow(
          rowNumber: rows.length + 1,
          student: BulkStudentInput(
            name: name,
            grade: null,
            school: null,
            phone: phone,
            guardianName: '$guardianDefaultPrefix $firstName',
            guardianPhone: null,
            levelNote: null,
            paused: false,
          ),
          enrollments: [
            if (match != null)
              AtomicEnrollmentInput(
                groupId: match['id']!.toString(),
                priceOverride: null,
                prepaidSessions: null,
              ),
          ],
        ),
      );
    }
    final outcomes = await _students.importStudentsBulk(teacherId, rows);
    var created = 0;
    var enrolled = 0;
    final errors = <String>[];
    for (final outcome in outcomes) {
      if (outcome.ok) {
        created += 1;
        enrolled += 1;
      } else {
        errors.add(outcome.errorMarker ?? '');
      }
    }
    return QuickImportResult(
      created: created,
      enrolled: enrolled,
      skippedLines: skipped,
      errors: errors.where((e) => e.isNotEmpty).toList(),
    );
  }
}
