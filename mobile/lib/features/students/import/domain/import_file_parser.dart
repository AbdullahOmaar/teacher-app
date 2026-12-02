/// قراءة ملفات Excel/CSV وكتابة القالب — مرآة `students/import/
/// parseFile.ts` في الويب بنفس الحدود والدلالات:
/// • xlsx عبر حزمة `excel` (أول ورقة فقط) — خلايا التاريخ نص ISO.
/// • csv بمحلّل RFC-4180 مدمج، وفك ترميز: BOM/UTF-8 أولًا وبديل
///   windows-1256 لملفات Excel العربي القديم.
/// • حدود حماية: ملف ≤5MB و≤1000 صف بيانات.
/// أخطاء القراءة `ImportFileError` بمفتاح ARB — لا نص خام للمستخدم.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:mister/features/students/import/domain/import_logic.dart';
import 'package:mister/features/students/import/domain/windows1256.dart';

/// ملف مُحلَّل: ترويسات + صفوف بيانات خام (بعد الترويسات).
class ParsedImportFile {
  const ParsedImportFile({
    required this.fileName,
    required this.headers,
    required this.rawRows,
  });

  final String fileName;
  final List<String> headers;
  final List<List<Object?>> rawRows;
}

/// خطأ قراءة ملف بمفتاح ARB + وسائط (لا يُعرَض نصه الخام أبدًا).
class ImportFileError implements Exception {
  const ImportFileError(this.arbKey, [this.args = const {}]);

  final String arbKey;
  final Map<String, Object> args;

  @override
  String toString() => 'ImportFileError($arbKey)';
}

/// حدود حماية: ملف ≤ 5MB و≤ 1000 صف بيانات — فوق ذلك رسالة واضحة.
const maxImportFileBytes = 5 * 1024 * 1024;
const maxImportDataRows = 1000;

/// تحليل ملف طالب من بايتاته — نقطة الدخول الوحيدة للقراءة.
ParsedImportFile parseStudentFileBytes(String fileName, List<int> bytes) {
  if (bytes.length > maxImportFileBytes) {
    throw const ImportFileError('students_imp_file_too_large');
  }
  final lower = fileName.toLowerCase();
  final isCsv = lower.endsWith('.csv');
  if (!isCsv && !lower.endsWith('.xlsx')) {
    throw const ImportFileError('students_imp_file_unsupported');
  }
  final aoa = isCsv ? _readCsvRows(bytes) : _readXlsxRows(bytes);
  if (aoa.isEmpty) {
    throw const ImportFileError('students_imp_file_no_headers');
  }
  final headers = (aoa.first).map((h) => (h?.toString() ?? '').trim()).toList();
  final rawRows = aoa.sublist(1);
  if (rawRows.length > maxImportDataRows) {
    throw ImportFileError('students_imp_file_too_many_rows', {
      'count': rawRows.length,
      'max': maxImportDataRows,
    });
  }
  return ParsedImportFile(
    fileName: fileName,
    headers: headers,
    rawRows: rawRows,
  );
}

/// خلية xlsx لقيمة خام: نص/رقم/منطقي/تاريخ ISO — وخلية الصيغة تعود
/// نصًا يبدأ بـ«=» حتى يكتشفها تصنيف المنطق كما في الويب.
Object? _cellValue(CellValue? v) {
  return switch (v) {
    null => null,
    TextCellValue t => t.value.toString(),
    IntCellValue i => i.value,
    DoubleCellValue d => d.value,
    BoolCellValue b => b.value,
    DateCellValue d =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}',
    FormulaCellValue f => '=${f.formula}',
    _ => v.toString(),
  };
}

/// قراءة أول ورقة في ملف xlsx لقيم خام.
List<List<Object?>> _readXlsxRows(List<int> bytes) {
  final Excel book;
  try {
    book = Excel.decodeBytes(bytes);
  } catch (_) {
    throw const ImportFileError('students_imp_file_unreadable');
  }
  if (book.tables.isEmpty) {
    throw const ImportFileError('students_imp_file_no_sheet');
  }
  final sheet = book.tables.values.first;
  return sheet.rows
      .map((row) => row.map((cell) => _cellValue(cell?.value)).toList())
      .toList();
}

/// فك ترميز نص CSV: ‏BOM/UTF-8 أولًا، وبديل windows-1256.
String decodeCsvText(List<int> bytes) {
  if (bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF) {
    return utf8.decode(bytes.sublist(3));
  }
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return decodeWindows1256(bytes);
  }
}

/// محلّل CSV بصيغة RFC-4180: فواصل، اقتباس مزدوج، أسطر CRLF/LF،
/// وفواصل داخل الاقتباس — بلا تخطي أسطر فارغة (دلالة الويب:
/// `skipEmptyLines: false`؛ الصفوف الفارغة تُتخطى لاحقًا في المنطق).
List<List<Object?>> parseCsvRows(String text) {
  final rows = <List<Object?>>[];
  var row = <Object?>[];
  final cell = StringBuffer();
  var inQuotes = false;
  var i = 0;
  var cellStarted = false;

  void endCell() {
    row.add(cell.toString());
    cell.clear();
    cellStarted = false;
  }

  void endRow() {
    endCell();
    rows.add(row);
    row = <Object?>[];
  }

  while (i < text.length) {
    final ch = text[i];
    if (inQuotes) {
      if (ch == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          cell.write('"');
          i += 2;
          continue;
        }
        inQuotes = false;
        i++;
        continue;
      }
      cell.write(ch);
      i++;
      continue;
    }
    if (ch == '"' && !cellStarted && cell.isEmpty) {
      inQuotes = true;
      cellStarted = true;
      i++;
      continue;
    }
    if (ch == ',') {
      endCell();
      i++;
      continue;
    }
    if (ch == '\r') {
      endRow();
      i += (i + 1 < text.length && text[i + 1] == '\n') ? 2 : 1;
      continue;
    }
    if (ch == '\n') {
      endRow();
      i++;
      continue;
    }
    cell.write(ch);
    cellStarted = true;
    i++;
  }
  // آخر صف بلا فاصل سطر ختامي — يُحفظ إن كان فيه أي محتوى/خلايا.
  if (cell.isNotEmpty || cellStarted || row.isNotEmpty) endRow();
  return rows;
}

List<List<Object?>> _readCsvRows(List<int> bytes) {
  final text = decodeCsvText(bytes);
  if (text.isEmpty) return const [];
  return parseCsvRows(text);
}

/// هروب خلية CSV (مرآة `csvEsc` في الويب).
String csvEsc(String value) {
  if (value.contains(',') || value.contains('"') || value.contains('\n')) {
    return '"${value.replaceAll('"', '""')}"';
  }
  return value;
}

/// قالب CSV كنص: ‏BOM + CRLF — يفتح عربيًا سليمًا في Excel.
String buildTemplateCsv() {
  final rows = [templateHeaders, templateExampleRow];
  return '\uFEFF${rows.map((r) => r.map(csvEsc).join(',')).join('\r\n')}';
}

/// قالب Excel ك بايتات: ورقة «الطلاب» بالترويسات + صف المثال.
Uint8List buildTemplateXlsx() {
  final book = Excel.createExcel();
  final defaultSheet = book.getDefaultSheet();
  if (defaultSheet != null && defaultSheet != 'الطلاب') {
    book.rename(defaultSheet, 'الطلاب');
  }
  final sheet = book['الطلاب'];
  sheet.appendRow(templateHeaders.map(TextCellValue.new).toList());
  sheet.appendRow(templateExampleRow.map(TextCellValue.new).toList());
  final encoded = book.encode();
  return Uint8List.fromList(encoded ?? const []);
}
