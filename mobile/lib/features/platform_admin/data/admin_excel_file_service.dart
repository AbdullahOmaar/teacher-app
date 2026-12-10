import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_excel_models.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_excel.dart';
import 'package:mister/features/students/import/domain/import_file_parser.dart';
import 'package:share_plus/share_plus.dart';
import 'package:xml/xml.dart';

/// خدمة ملفات Excel لقسم الأدمن (عقود §9-4 v3.9 — F3-T7):
/// اختيار ملف (xlsx/csv) + قراءة بايتاته + بناء ملف xlsx
/// وتصديره عبر ورقة المشاركة (نمط ملف النسخة الاحتياطية).
///
/// قرار تبعية موثّق: حزمة `excel` (٤.٠.٦ — آخر إصدار منشور)
/// تطلب `archive ^3` بينما شجرة المشروع على `archive ^4`
/// (عبر flutter_native_splash/image) — فالمحلّل/الباني هنا
/// داخلي صغير فوق `archive` + `xml` (زوج التبعيات المتوافق
/// مع الشجرة): ورقة واحدة وخلايا نصية/رقمية — وهو كل ما
/// يحتاجه استيراد/تصدير الأدمن. منطق الاستيراد النقي
/// (التحقق/التلخيص) في طبقة المجال
/// (`platform_admin_excel.dart`) بلا أي I/O.
abstract interface class AdminExcelFileService {
  /// يفتح منتقي الملفات ويحلّل المختار؛ null عند الإلغاء؛
  /// أخطاء التحليل [AdminExcelFileError] بمفتاح ARB مصمم.
  Future<ParsedAllowlistFile?> pickAndParseAllowlistFile();

  /// يبني ملف xlsx (ترويسات + صفوف) ويشاركه؛ أي فشل يرمي
  /// [AdminExcelFileError] بمفتاح `export_error`.
  Future<void> shareXlsx({
    required String fileName,
    required String sheetName,
    required List<String> headers,
    required List<List<Object>> rows,
  });

  /// يفتح منتقي الملفات ويحلّل ملف طلاب (نفس محرك استيراد
  /// المدرس وحدوده)؛ null عند الإلغاء؛ أخطاء التحليل
  /// [ImportFileError] بمفتاح ARB مصمم.
  Future<ParsedImportFile?> pickAndParseStudentFile();

  /// يشارك محتوى CSV جاهزًا (مع BOM) عبر ورقة المشاركة؛ أي فشل
  /// يرمي [AdminExcelFileError] بمفتاح `export_error`.
  Future<void> shareCsv({
    required String fileName,
    required String content,
  });
}

/// خطأ ملف بمفتاح ARB جاهز للعرض (بلا نص خام أبدًا).
class AdminExcelFileError implements Exception {
  const AdminExcelFileError(this.arbKey, {this.count, this.max});

  /// أحد مفاتيح `platform_admin_excel_file_*`.
  final String arbKey;
  final int? count;
  final int? max;
}

class FileAdminExcelFileService implements AdminExcelFileService {
  const FileAdminExcelFileService();

  @override
  Future<ParsedAllowlistFile?> pickAndParseAllowlistFile() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['xlsx', 'csv'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return null;
    final file = result.files.single;
    final bytes = file.bytes;
    if (bytes == null) return null;
    return parseAllowlistFileBytes(fileName: file.name, bytes: bytes);
  }

  @override
  Future<void> shareXlsx({
    required String fileName,
    required String sheetName,
    required List<String> headers,
    required List<List<Object>> rows,
  }) async {
    final Uint8List bytes;
    try {
      bytes = buildXlsxBytes(
        sheetName: sheetName,
        rows: [
          headers,
          for (final row in rows)
            [for (final cell in row) cell.toString()],
        ],
      );
    } on Object {
      throw const AdminExcelFileError(
        'platform_admin_excel_file_export_error',
      );
    }
    await Share.shareXFiles([
      XFile.fromData(
        bytes,
        name: fileName,
        mimeType:
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      ),
    ]);
  }

  @override
  Future<ParsedImportFile?> pickAndParseStudentFile() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['xlsx', 'csv'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return null;
    final file = result.files.single;
    final bytes = file.bytes;
    if (bytes == null) return null;
    return parseStudentFileBytes(file.name, bytes);
  }

  @override
  Future<void> shareCsv({
    required String fileName,
    required String content,
  }) async {
    try {
      await Share.shareXFiles([
        XFile.fromData(
          Uint8List.fromList(utf8.encode(content)),
          name: fileName,
          mimeType: 'text/csv;charset=utf-8',
        ),
      ]);
    } on Object {
      throw const AdminExcelFileError(
        'platform_admin_excel_file_export_error',
      );
    }
  }
}

/// يحوّل بايتات ملف مختار إلى [ParsedAllowlistFile] — يرمي
/// [AdminExcelFileError] بمفتاح مصمم لكل فشل (حجم/ترويسات/
/// ورقة/صفوف/صيغة) — بلا أي خطأ خام يصل للواجهة أبدًا.
ParsedAllowlistFile parseAllowlistFileBytes({
  required String fileName,
  required Uint8List bytes,
}) {
  if (bytes.length > excelMaxFileBytes) {
    throw const AdminExcelFileError(
      'platform_admin_excel_file_too_large',
    );
  }
  final lower = fileName.toLowerCase();
  final List<List<String>> grid;
  try {
    if (lower.endsWith('.csv')) {
      grid = parseCsvGrid(utf8.decode(bytes, allowMalformed: true));
    } else if (lower.endsWith('.xlsx')) {
      grid = parseXlsxGrid(bytes);
    } else {
      throw const AdminExcelFileError(
        'platform_admin_excel_file_unsupported',
      );
    }
  } on AdminExcelFileError {
    rethrow;
  } on Object {
    throw const AdminExcelFileError(
      'platform_admin_excel_file_unreadable',
    );
  }
  if (grid.isEmpty || grid.first.isEmpty) {
    throw const AdminExcelFileError('platform_admin_excel_file_no_headers');
  }
  final headers = [for (final cell in grid.first) cell.trim()];
  if (headers.every((header) => header.isEmpty)) {
    throw const AdminExcelFileError('platform_admin_excel_file_no_headers');
  }
  final dataRows = grid.skip(1).toList();
  if (dataRows.length > excelMaxDataRows) {
    throw AdminExcelFileError(
      'platform_admin_excel_file_too_many_rows',
      count: dataRows.length,
      max: excelMaxDataRows,
    );
  }
  return ParsedAllowlistFile(
    fileName: fileName,
    headers: headers,
    rawRows: [
      for (final row in dataRows)
        [
          for (var i = 0; i < headers.length; i++)
            i < row.length ? row[i] : '',
        ],
    ],
  );
}

/// قارئ CSV صغير (فواصل + اقتباسات مزدوجة + أسطر CRLF/LF) —
/// يكفي لملفات القوالب والتصديرات البسيطة.
List<List<String>> parseCsvGrid(String text) {
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var inQuotes = false;
  var i = 0;
  void endCell() {
    row.add(cell.toString());
    cell.clear();
  }

  void endRow() {
    endCell();
    rows.add(row);
    row = <String>[];
  }

  while (i < text.length) {
    final char = text[i];
    if (inQuotes) {
      if (char == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          cell.write('"');
          i += 2;
          continue;
        }
        inQuotes = false;
        i++;
        continue;
      }
      cell.write(char);
      i++;
      continue;
    }
    switch (char) {
      case '"':
        inQuotes = true;
        i++;
      case ',':
        endCell();
        i++;
      case '\r':
        i++;
      case '\n':
        endRow();
        i++;
      default:
        cell.write(char);
        i++;
    }
  }
  if (cell.isNotEmpty || row.isNotEmpty) endRow();
  return rows;
}

/// قارئ xlsx: أول ورقة + السلاسل المشتركة — الخلايا كنص خام
/// (المنطق النقي في طبقة المجال يطبعها ويتحقق منها بعد ذلك).
List<List<String>> parseXlsxGrid(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  if (archive.files.isEmpty) {
    throw const AdminExcelFileError(
      'platform_admin_excel_file_unreadable',
    );
  }
  ArchiveFile? sheetFile;
  ArchiveFile? stringsFile;
  for (final file in archive.files) {
    if (file.name == 'xl/sharedStrings.xml') stringsFile = file;
    if (file.name.startsWith('xl/worksheets/') &&
        file.name.endsWith('.xml')) {
      if (sheetFile == null || file.name.endsWith('sheet1.xml')) {
        sheetFile = file;
      }
    }
  }
  final sheet = sheetFile;
  if (sheet == null) {
    throw const AdminExcelFileError('platform_admin_excel_file_no_sheet');
  }
  final sharedStrings = <String>[];
  final strings = stringsFile;
  if (strings != null) {
    final doc = XmlDocument.parse(utf8.decode(strings.content));
    for (final si in doc.findAllElements('si')) {
      sharedStrings.add(
        si.findAllElements('t').map((t) => t.innerText).join(),
      );
    }
  }
  final doc = XmlDocument.parse(utf8.decode(sheet.content));
  final grid = <List<String>>[];
  for (final rowElement in doc.findAllElements('row')) {
    final cells = <String>[];
    var nextIndex = 0;
    for (final cellElement in rowElement.findElements('c')) {
      var index = nextIndex;
      final ref = cellElement.getAttribute('r');
      if (ref != null) {
        final letters = ref.replaceAll(RegExp(r'[^A-Z]'), '');
        if (letters.isNotEmpty) index = _columnIndex(letters);
      }
      while (cells.length < index) {
        cells.add('');
      }
      cells.add(_cellText(cellElement, sharedStrings));
      nextIndex = index + 1;
    }
    grid.add(cells);
  }
  // حشو الصفوف لعرض موحّد (الخلايا الفارغة الطرفية لا تُكتب
  // في الملف أصلًا — معناها فارغ على أي حال).
  final width = grid.fold(0, (max, row) => row.length > max ? row.length : max);
  for (final row in grid) {
    while (row.length < width) {
      row.add('');
    }
  }
  return grid;
}

String _cellText(XmlElement cell, List<String> sharedStrings) {
  final type = cell.getAttribute('t');
  if (type == 'inlineStr') {
    final isElement = cell.getElement('is');
    if (isElement == null) return '';
    return isElement.findAllElements('t').map((t) => t.innerText).join();
  }
  final value = cell.getElement('v')?.innerText ?? '';
  if (type == 's') {
    final index = int.tryParse(value);
    if (index != null && index >= 0 && index < sharedStrings.length) {
      return sharedStrings[index];
    }
  }
  return value;
}

int _columnIndex(String letters) {
  var index = 0;
  for (final unit in letters.codeUnits) {
    index = index * 26 + (unit - 64);
  }
  return index - 1;
}

String _columnLetters(int index) {
  var n = index + 1;
  var letters = '';
  while (n > 0) {
    final rem = (n - 1) % 26;
    letters = String.fromCharCode(65 + rem) + letters;
    n = (n - 1) ~/ 26;
  }
  return letters;
}

String _escapeXml(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// يبني بايتات xlsx صالحة (ورقة واحدة بخلايا نصية inline) —
/// تُفتح في Excel/Sheets؛ قيم التصدير نصوص أصلًا في شبكتنا.
Uint8List buildXlsxBytes({
  required String sheetName,
  required List<List<String>> rows,
}) {
  final sheetBuffer = StringBuffer()
    ..write(
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<sheetData>',
    );
  for (var r = 0; r < rows.length; r++) {
    sheetBuffer.write('<row r="${r + 1}">');
    for (var c = 0; c < rows[r].length; c++) {
      final value = rows[r][c];
      if (value.isEmpty) continue;
      sheetBuffer.write(
        '<c r="${_columnLetters(c)}${r + 1}" t="inlineStr">'
        '<is><t xml:space="preserve">${_escapeXml(value)}</t></is></c>',
      );
    }
    sheetBuffer.write('</row>');
  }
  sheetBuffer.write('</sheetData></worksheet>');

  const contentTypes =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
      '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
      '</Types>';
  const rootRels =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
      '</Relationships>';
  final workbook =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
      '<sheets><sheet name="${_escapeXml(sheetName)}" sheetId="1" r:id="rId1"/></sheets>'
      '</workbook>';
  const workbookRels =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
      '</Relationships>';

  final archive = Archive();
  void add(String name, String content) {
    final bytes = utf8.encode(content);
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  }

  add('[Content_Types].xml', contentTypes);
  add('_rels/.rels', rootRels);
  add('xl/workbook.xml', workbook);
  add('xl/_rels/workbook.xml.rels', workbookRels);
  add('xl/worksheets/sheet1.xml', sheetBuffer.toString());
  // archive 3.6.1 (قيد excel — حسم دمج #230): ‏encode بلا تيار
  // إخراج مخصّص يرجّع البايتات دائمًا (null محفوظة لتيار مخصّص
  // غير OutputStream — لا تُستخدم هنا).
  final encoded = ZipEncoder().encode(archive) ?? const <int>[];
  return Uint8List.fromList(encoded);
}
