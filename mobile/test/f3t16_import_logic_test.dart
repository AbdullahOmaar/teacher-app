import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mister/features/students/import/domain/import_file_parser.dart';
import 'package:mister/features/students/import/domain/import_logic.dart';

/// F3-T16 — منطق الاستيراد النقي (عقود v3.10 §9-12 هـ — مرآة
/// `logic.ts`): تخطيط الترويسات + التطبيع + التصنيف بترتيبه +
/// تحذير الحدّ + محلّل الملفات (CSV/XLSX).
void main() {
  group('autoMapHeaders', () {
    test('ترويسات القالب العربية تُخطَّط كلها', () {
      final map = autoMapHeaders(templateHeaders);
      expect(map[0], ImportField.code);
      expect(map[1], ImportField.name);
      expect(map[5], ImportField.guardianName);
      expect(map[9], ImportField.priceOverride);
    });

    test('ترويسة مجهولة بلا حقل، والتكرار للأول', () {
      final map = autoMapHeaders(['الاسم', 'عمود غريب', 'الاسم']);
      expect(map[0], ImportField.name);
      expect(map[1], isNull);
      expect(map[2], isNull);
    });
  });

  group('normalizePhone', () {
    test('الصيغ المصرية الشائعة', () {
      expect(normalizePhone('01012345678'), '01012345678');
      expect(normalizePhone('+20 101 234 5678'), '01012345678');
      expect(normalizePhone('00201012345678'), '01012345678');
      expect(normalizePhone('1012345678'), '01012345678');
      expect(normalizePhone('0101-234-5678'), '01012345678');
    });
  });

  group('rowsToStudents', () {
    test('يسقط الصفوف الفارغة تمامًا ويرقّم من أول صف بيانات', () {
      final rows = rowsToStudents(
        [
          ['أحمد', 'الأول'],
          ['', ''],
          ['سارة', 'الثاني'],
        ],
        const [ImportField.name, ImportField.grade],
      );
      expect(rows.length, 2);
      expect(rows[0].rowNumber, 1);
      expect(rows[0].name, 'أحمد');
      expect(rows[1].rowNumber, 3);
      expect(rows[1].grade, 'الثاني');
    });
  });

  group('classifyRows', () {
    ParsedStudentRow row(
      Map<ImportField, String> values, {
      int n = 1,
    }) =>
        ParsedStudentRow(
          rowNumber: n,
          name: values[ImportField.name] ?? '',
          code: values[ImportField.code],
          grade: values[ImportField.grade],
          school: values[ImportField.school],
          phone: values[ImportField.phone],
          guardianName: values[ImportField.guardianName],
          guardianPhone: values[ImportField.guardianPhone],
          groupName: values[ImportField.groupName],
          levelNote: values[ImportField.levelNote],
          priceRaw: values[ImportField.priceOverride],
        );

    ClassifiedRow classify(
      ParsedStudentRow r, {
      List<ExistingStudentKey> existing = const [],
    }) =>
        classifyRows([r], existing).single;

    test('صف سليم ⇒ جاهز', () {
      final c = classify(row({ImportField.name: 'أحمد علي'}));
      expect(c.status, ImportRowStatus.ready);
      expect(c.reason, isNull);
    });

    test('خلية صيغة في أي حقل ⇒ خطأ صيغة', () {
      final c = classify(row({
        ImportField.name: 'أحمد',
        ImportField.priceOverride: '=SUM(A1:A2)',
      }),);
      expect(c.status, ImportRowStatus.error);
      expect(c.reason?.arbKey, 'students_imp_reason_formula_cell');
      expect(c.reason?.args['field'], ImportField.priceOverride);
    });

    test('اسم فارغ ⇒ خطأ الاسم الفارغ', () {
      final c = classify(row({ImportField.phone: '01012345678'}));
      expect(c.reason?.arbKey, 'students_imp_reason_name_empty');
    });

    test('أرقام عربية مشرقية في الموبايل ⇒ سبب الأرقام العربية', () {
      final c = classify(row({
        ImportField.name: 'أحمد',
        ImportField.phone: '٠١٠١٢٣٤٥٦٧٨',
      }),);
      expect(c.reason?.arbKey, 'students_imp_reason_phone_arabic_digits');
    });

    test('سعر غير رقمي أو سالب ⇒ price_invalid (فحص الويب الواحد)', () {
      final bad = classify(row({
        ImportField.name: 'أحمد',
        ImportField.priceOverride: 'abc',
      }),);
      expect(bad.reason?.arbKey, 'students_imp_reason_price_invalid');
      final neg = classify(row({
        ImportField.name: 'أحمد',
        ImportField.priceOverride: '-5',
      }),);
      expect(neg.reason?.arbKey, 'students_imp_reason_price_invalid');
    });

    test('موبايل غير معقول الطول ⇒ phone_implausible', () {
      final c = classify(row({
        ImportField.name: 'أحمد',
        ImportField.phone: '123',
      }),);
      expect(c.reason?.arbKey, 'students_imp_reason_phone_invalid');
    });

    test('تكرار قاعدة البيانات بالكود ثم بالموبايل', () {
      const existing = [
        ExistingStudentKey(name: 'قديم', publicCode: 'ST-9', phone: '01099998888'),
      ];
      final byCode = classify(
        row({ImportField.name: 'جديد', ImportField.code: 'st-9'}),
        existing: existing,
      );
      expect(byCode.status, ImportRowStatus.duplicate);
      expect(byCode.reason?.arbKey, 'students_imp_reason_code_exists');
      final byPhone = classify(
        row({ImportField.name: 'جديد', ImportField.phone: '01099998888'}),
        existing: existing,
      );
      expect(byPhone.reason?.arbKey, 'students_imp_reason_phone_exists');
    });

    test('تكرار داخل الملف بالموبايل ⇒ dup_phone_in_file برقم الصف', () {
      final rows = classifyRows([
        row({ImportField.name: 'أول', ImportField.phone: '01012345678'}),
        row(
          {ImportField.name: 'ثانٍ', ImportField.phone: '01012345678'},
          n: 2,
        ),
      ], const [],);
      expect(rows[1].status, ImportRowStatus.duplicate);
      expect(rows[1].reason?.arbKey, 'students_imp_reason_dup_phone_in_file');
      expect(rows[1].reason?.args['row'], '1');
    });

    test('قاعدة ٤: بلا مفتاح — الاسم يطابق القاعدة ثم صفًا سابقًا', () {
      const existing = [
        ExistingStudentKey(name: 'أحمد علي', publicCode: '', phone: null),
      ];
      final vsDb = classify(
        row({ImportField.name: 'أحمد  علي'}),
        existing: existing,
      );
      expect(vsDb.reason?.arbKey, 'students_imp_reason_name_exists');
      final vsFile = classifyRows([
        row({ImportField.name: 'سارة سمير'}),
        row({ImportField.name: 'سارة سمير'}, n: 5),
      ], const [],);
      expect(vsFile[1].reason?.arbKey, 'students_imp_reason_dup_name_in_file');
      expect(vsFile[1].reason?.args['row'], '1');
    });

    test('صف المثال القالبي يُكتشف ببادئة الاسم', () {
      final r = row({
        ImportField.name: templateExampleRow[1],
        ImportField.code: templateExampleRow[0],
      });
      expect(isTemplateExampleRow(r), isTrue);
    });
  });

  group('planLimitWarning', () {
    test('بلا حدّ أو داخل الحدّ ⇒ لا تحذير', () {
      expect(planLimitWarning(limit: null, used: 10, importCount: 5), isNull);
      expect(planLimitWarning(limit: 50, used: 10, importCount: 5), isNull);
    });

    test('عند الحدّ ⇒ Reached، وتجاوز جزئي ⇒ Exceeds بعدد القابل', () {
      expect(
        planLimitWarning(limit: 50, used: 50, importCount: 3),
        isA<PlanLimitReached>(),
      );
      final w = planLimitWarning(limit: 50, used: 48, importCount: 5);
      expect(w, isA<PlanLimitExceeds>());
      expect((w as PlanLimitExceeds).saveable, 2);
    });
  });

  group('parseStudentFileBytes', () {
    test('CSV بـBOM وفواصل مقتبسة وCRLF', () {
      const csv = 'الاسم,المدرسة\r\n"أحمد, علي","مدرسة ""النور"""\r\n';
      final parsed = parseStudentFileBytes(
        'x.csv',
        Uint8List.fromList(utf8.encode('﻿$csv')),
      );
      expect(parsed.headers, ['الاسم', 'المدرسة']);
      expect(parsed.rawRows[0], ['أحمد, علي', 'مدرسة "النور"']);
    });

    test('امتداد مرفوض ⇒ students_imp_file_ext', () {
      expect(
        () => parseStudentFileBytes(
          'x.txt',
          Uint8List.fromList(utf8.encode('a,b')),
        ),
        throwsA(
          isA<ImportFileError>().having(
            (e) => e.arbKey,
            'arbKey',
            'students_imp_file_unsupported',
          ),
        ),
      );
    });

    test('أكثر من 1000 صف بيانات ⇒ too_many_rows', () {
      final big = StringBuffer('الاسم\r\n');
      for (var i = 0; i < 1001; i++) {
        big.write('طالب $i\r\n');
      }
      expect(
        () => parseStudentFileBytes(
          'x.csv',
          Uint8List.fromList(utf8.encode(big.toString())),
        ),
        throwsA(
          isA<ImportFileError>().having(
            (e) => e.arbKey,
            'arbKey',
            'students_imp_file_too_many_rows',
          ),
        ),
      );
    });

    test('قالب XLSX يُبنى ويُقرأ راجعًا بنفس الترويسات', () {
      final bytes = buildTemplateXlsx();
      final parsed = parseStudentFileBytes('قالب.xlsx', bytes);
      expect(parsed.headers, templateHeaders);
      expect(parsed.rawRows.length, 1); // صف المثال فقط بعد الترويسات
    });

    test('قالب CSV يبدأ بـBOM وسطر الترويسات', () {
      final csv = buildTemplateCsv();
      expect(csv.startsWith('﻿'), isTrue);
      expect(csv.split('\r\n').first.replaceFirst('﻿', ''), templateHeaders.join(','));
    });
  });
}
