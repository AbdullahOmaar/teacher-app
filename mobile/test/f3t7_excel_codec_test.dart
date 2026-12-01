import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mister/features/platform_admin/data/admin_excel_file_service.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_excel.dart';

/// اختبارات محلّل/باني xlsx الداخلي (F3-T7 — قرار التبعية
/// الموثّق في الخدمة: `archive` + `xml` بدل حزمة excel
/// المتعارضة) + قارئ CSV + حدود العقد (5MB/1000 صف).
void main() {
  group('xlsx: بناء ثم قراءة (round-trip)', () {
    test('الشبكة ترجع كما هي — عربي وفراغات وخلايا فارغة', () {
      final rows = [
        ['email', 'phone', 'note'],
        ['a@x.com', '01001234567', 'ملاحظة عربية'],
        ['b@x.com', '', ''],
      ];
      final bytes = buildXlsxBytes(sheetName: 'مساحات العمل', rows: rows);
      final grid = parseXlsxGrid(bytes);
      expect(grid, rows);
    });

    test('parseAllowlistFileBytes: ترويسات + صفوف بمحاذاة الترويسات', () {
      final bytes = buildXlsxBytes(
        sheetName: 'Sheet1',
        rows: [
          ['email', 'phone'],
          ['a@x.com', '01001234567'],
          ['b@x.com'],
        ],
      );
      final parsed = parseAllowlistFileBytes(
        fileName: 'list.xlsx',
        bytes: bytes,
      );
      expect(parsed.headers, ['email', 'phone']);
      expect(parsed.rawRows, [
        ['a@x.com', '01001234567'],
        ['b@x.com', ''],
      ]);
    });
  });

  group('CSV', () {
    test('فواصل واقتباسات وأسطر CRLF', () {
      final grid = parseCsvGrid(
        'email,phone,note\r\n"a@x.com","0100","قال ""مرحبا"""\r\nb@x.com,,',
      );
      expect(grid, [
        ['email', 'phone', 'note'],
        ['a@x.com', '0100', 'قال "مرحبا"'],
        ['b@x.com', '', ''],
      ]);
    });

    test('parseAllowlistFileBytes يقبل csv', () {
      final parsed = parseAllowlistFileBytes(
        fileName: 'list.csv',
        bytes: Uint8List.fromList(
          utf8.encode('email\na@x.com'),
        ),
      );
      expect(parsed.headers, ['email']);
      expect(parsed.rawRows, [
        ['a@x.com'],
      ]);
    });
  });

  group('حدود وأخطاء مصممة (بلا خطأ خام)', () {
    test('أكبر من 5MB ⇒ too_large', () {
      expect(
        () => parseAllowlistFileBytes(
          fileName: 'big.csv',
          bytes: Uint8List(excelMaxFileBytes + 1),
        ),
        throwsA(
          isA<AdminExcelFileError>().having(
            (e) => e.arbKey,
            'arbKey',
            'platform_admin_excel_file_too_large',
          ),
        ),
      );
    });

    test('أكثر من 1000 صف ⇒ too_many_rows بالعدد والحد', () {
      final csv = StringBuffer('email\n');
      for (var i = 0; i <= excelMaxDataRows; i++) {
        csv.writeln('a$i@x.com');
      }
      expect(
        () => parseAllowlistFileBytes(
          fileName: 'many.csv',
          bytes: Uint8List.fromList(utf8.encode(csv.toString())),
        ),
        throwsA(
          isA<AdminExcelFileError>()
              .having(
                (e) => e.arbKey,
                'arbKey',
                'platform_admin_excel_file_too_many_rows',
              )
              .having((e) => e.max, 'max', excelMaxDataRows),
        ),
      );
    });

    test('امتداد غير مدعوم ⇒ unsupported', () {
      expect(
        () => parseAllowlistFileBytes(
          fileName: 'list.txt',
          bytes: Uint8List.fromList(utf8.encode('email')),
        ),
        throwsA(
          isA<AdminExcelFileError>().having(
            (e) => e.arbKey,
            'arbKey',
            'platform_admin_excel_file_unsupported',
          ),
        ),
      );
    });

    test('xlsx فاسد ⇒ unreadable (لا رمي خام)', () {
      expect(
        () => parseAllowlistFileBytes(
          fileName: 'broken.xlsx',
          bytes: Uint8List.fromList([1, 2, 3, 4]),
        ),
        throwsA(
          isA<AdminExcelFileError>().having(
            (e) => e.arbKey,
            'arbKey',
            'platform_admin_excel_file_unreadable',
          ),
        ),
      );
    });
  });
}
