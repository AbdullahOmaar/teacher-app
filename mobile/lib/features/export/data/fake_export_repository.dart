import 'package:mister/features/export/data/export_repository.dart';
import 'package:mister/features/export/domain/csv_builder.dart';
import 'package:mister/features/export/domain/csv_tables.dart';

/// تنفيذ وهمي للتصدير — للتستات وللمعاينة بلا شبكة.
class FakeExportRepository implements ExportRepository {
  FakeExportRepository({this.rows = 3, this.importResult});

  final int rows;
  final QuickImportResult? importResult;
  final List<CsvKind> exportedKinds = [];

  @override
  Future<ExportFile> buildCsv({
    required String teacherId,
    required CsvKind kind,
    required ExportLabels labels,
    required String Function(String? method) methodLabel,
    required String Function(String? status) statusLabel,
    required DateTime now,
  }) async {
    exportedKinds.add(kind);
    final table = CsvTable(
      [labels.code, labels.name],
      [
        for (var i = 1; i <= rows; i++) ['C$i', 'طالب $i'],
      ],
    );
    return ExportFile(
      filename: csvFilename(kind.name, now),
      content: csvFileContent(table.headers, table.rows),
      rowCount: rows,
    );
  }

  @override
  Future<QuickImportResult> quickImport({
    required String teacherId,
    required String text,
    required String guardianDefaultPrefix,
  }) async =>
      importResult ??
      const QuickImportResult(
        created: 0,
        enrolled: 0,
        skippedLines: 0,
        errors: [],
      );
}
