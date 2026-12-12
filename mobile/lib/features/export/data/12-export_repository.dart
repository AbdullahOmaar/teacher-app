import 'package:mister/features/export/domain/csv_tables.dart';

/// أنواع جداول التصدير الستة — مرآة `CsvKind` في الويب.
enum CsvKind { students, invoices, payments, attendance, scores, expenses }

/// ملف CSV جاهز: اسمه ومحتواه (مع BOM) وعدد صفوفه.
class ExportFile {
  const ExportFile({
    required this.filename,
    required this.content,
    required this.rowCount,
  });

  final String filename;
  final String content;
  final int rowCount;
}

/// نتيجة الاستيراد السريع — مرآة `QuickImportResult` في الويب.
class QuickImportResult {
  const QuickImportResult({
    required this.created,
    required this.enrolled,
    required this.skippedLines,
    required this.errors,
  });

  final int created;
  final int enrolled;
  final int skippedLines;
  final List<String> errors;
}

/// التصدير والاستيراد السريع — مرآة `buildCsvFile` و`quickImportStudents`.
abstract class ExportRepository {
  /// يبني ملف CSV لنوع جدول واحد. النصوص تُمرَّر جاهزة حتى تبقى طبقة
  /// التشكيل نقية وقابلة للاختبار.
  Future<ExportFile> buildCsv({
    required String teacherId,
    required CsvKind kind,
    required ExportLabels labels,
    required String Function(String? method) methodLabel,
    required String Function(String? status) statusLabel,
    required DateTime now,
  });

  /// يستورد طلاباً من نص: كل سطر «الاسم, الموبايل, اسم المجموعة».
  Future<QuickImportResult> quickImport({
    required String teacherId,
    required String text,
    required String guardianDefaultPrefix,
  });
}
