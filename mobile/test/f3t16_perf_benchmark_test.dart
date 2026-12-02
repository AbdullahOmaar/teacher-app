import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mister/features/students/import/domain/import_file_parser.dart';
import 'package:mister/features/students/import/domain/import_logic.dart';

/// F3-T16 — قياسات أداء موثقة لميثاق الجودة (بند ١): تصنيف
/// 1000 صف (الحد الأقصى للملف) + تحليل CSV من 1000 صف، على
/// آلة التطوير هذه (VM مشتركة — ليست أرقام جهاز حقيقي؛ الغرض
/// إثبات أن المسار النقي بلا تعقيد زمني متفجر وأن زمنه بلا
/// دلالة واجهية). تُطبع الأزمنة ولا تُفرض عتبات صارمة (بيئة
/// مشتركة متقلبة) — العتبة الوحيدة: أقل من ٥ ثوانٍ لكل عملية.
void main() {
  test('قياس: تصنيف 1000 صف + تحليل ملف 1000 صف', () {
    // ملف CSV: ترويسات القالب + 1000 صف بيانات.
    final csv = StringBuffer('${templateHeaders.join(',')}\r\n');
    for (var i = 0; i < 1000; i++) {
      csv.write(
        'ST-$i,طالب رقم $i,الصف الأول,مدرسة النور,0101234${(1000 + i).toString().substring(1)},'
        'ولي الأمر,01098765432,مجموعة السبت,ملاحظة,\r\n',
      );
    }
    final bytes = Uint8List.fromList(utf8.encode(csv.toString()));

    final parseWatch = Stopwatch()..start();
    final parsed = parseStudentFileBytes('كبير.csv', bytes);
    parseWatch.stop();

    final mapping = autoMapHeaders(parsed.headers);
    final students = rowsToStudents(parsed.rawRows, mapping);

    final classifyWatch = Stopwatch()..start();
    final classified = classifyRows(students, const []);
    classifyWatch.stop();

    // ignore: avoid_print
    print(
      'PERF f3t16: parse1000=${parseWatch.elapsedMilliseconds}ms '
      'rows=${students.length} classify1000=${classifyWatch.elapsedMilliseconds}ms '
      'ready=${classified.where((c) => c.status == ImportRowStatus.ready).length}',
    );
    expect(students.length, 1000);
    expect(parseWatch.elapsedMilliseconds, lessThan(5000));
    expect(classifyWatch.elapsedMilliseconds, lessThan(5000));
  });
}
