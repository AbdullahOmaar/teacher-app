/// منطق استيراد الطلاب من Excel/CSV — نقل حرفي لـ
/// `students/import/logic.ts` في الويب: دوال نقية بلا أي اعتماد على
/// الواجهة أو Supabase أو مكتبة القراءة. الفرق الشكلي الوحيد عن
/// الويب: أسباب التصنيف تعود `ImportReason` (مفتاح ARB + وسائط)
/// بدل نص مترجم — الترجمة عند طبقة العرض (قاعدة الموبايل: طبقة
/// البيانات بالمفاتيح فقط).
/// قواعد التكرار الموثقة (نفس ترتيب الويب):
/// 1) الكود: إن وُجد وطابق public_code لطالب حالي (بعد التطبيع:
///    قصّ + أحرف كبيرة + إزالة بادئة #) ⇒ تكرار.
/// 2) موبايل الطالب: إن وُجد وطابق — بعد تطبيع الرقم المصري —
///    موبايل طالب حالي ⇒ تكرار. موبايل ولي الأمر ليس مفتاح تكرار
///    وحده (إخوة يتشاركونه شرعيًا).
/// 3) داخل الملف: نفس الكود أو نفس موبايل الطالب لصف سابق ⇒ تكرار.
/// 4) الاسم بديلًا أخيرًا: صف بلا كود ولا موبايل يُقارن بالاسم
///    المُطبَّع وحده (ضد القاعدة ثم داخل الملف).
/// أخطاء تمنع الحفظ: خلية صيغة، غياب الاسم، أرقام عربية مشرقية في
/// الحقول الرقمية، سعر خاص غير رقمي/سالب، أو موبايل خارج 7–15 رقمًا.
library;

import 'package:mister/features/students/domain/models/bulk_import.dart';

/// حقول الاستيراد العشرة — ترتيبها هو ترتيب أعمدة القالب.
enum ImportField {
  name,
  code,
  grade,
  school,
  phone,
  guardianName,
  guardianPhone,
  groupName,
  levelNote,
  priceOverride,
}

/// مفتاح ARB لتسمية الحقل (لعرض خريطة الأعمدة وسبب خلية الصيغة).
extension ImportFieldLabelKey on ImportField {
  String get labelArbKey => switch (this) {
        ImportField.name => 'students_imp_field_name',
        ImportField.code => 'students_imp_field_code',
        ImportField.grade => 'students_imp_field_grade',
        ImportField.school => 'students_imp_field_school',
        ImportField.phone => 'students_imp_field_phone',
        ImportField.guardianName => 'students_imp_field_guardian_name',
        ImportField.guardianPhone => 'students_imp_field_guardian_phone',
        ImportField.groupName => 'students_imp_field_group_name',
        ImportField.levelNote => 'students_imp_field_level_note',
        ImportField.priceOverride => 'students_imp_field_price_override',
      };
}

/// ترويسات القالب بالترتيب — تطابق تصدير الطلاب + «سعر خاص» أخيرًا.
const templateHeaders = [
  'الكود',
  'الاسم',
  'الصف',
  'المدرسة',
  'موبايل الطالب',
  'ولي الأمر',
  'موبايل ولي الأمر',
  'المجموعة',
  'ملاحظة المستوى',
  'سعر خاص',
];

/// صف المثال الوحيد في القالب — واضح أنه مثال من الاسم نفسه.
const templateExampleRow = [
  '',
  'مثال: أحمد محمد علي',
  '3 ثانوي',
  'مدرسة النور الثانوية',
  '01001234567',
  'محمد علي',
  '01112223334',
  '',
  'مستواه كويس في الجبر',
  '',
];

/// أسماء بديلة شائعة لكل حقل (تُطبَّع قبل المقارنة بـ normalizeHeader).
const headerAliases = <ImportField, List<String>>{
  ImportField.name: [
    'الاسم',
    'اسم الطالب',
    'name',
    'student name',
    'student',
    'full name',
  ],
  ImportField.code: [
    'الكود',
    'كود الطالب',
    'code',
    'student code',
    'public code',
    'id',
  ],
  ImportField.grade: [
    'الصف',
    'المرحلة',
    'الصف الدراسي',
    'grade',
    'level',
    'class',
  ],
  ImportField.school: ['المدرسة', 'school'],
  ImportField.phone: [
    'موبايل الطالب',
    'هاتف الطالب',
    'رقم الطالب',
    'الموبايل',
    'الهاتف',
    'الرقم',
    'phone',
    'mobile',
    'student phone',
    'student mobile',
  ],
  ImportField.guardianName: [
    'ولي الأمر',
    'اسم ولي الأمر',
    'guardian',
    'guardian name',
    'parent',
    'parent name',
  ],
  ImportField.guardianPhone: [
    'موبايل ولي الأمر',
    'هاتف ولي الأمر',
    'رقم ولي الأمر',
    'guardian phone',
    'guardian mobile',
    'parent phone',
    'parent mobile',
  ],
  ImportField.groupName: [
    'المجموعة',
    'المجموعات',
    'اسم المجموعة',
    'group',
    'group name',
    'groups',
  ],
  ImportField.levelNote: [
    'ملاحظة المستوى',
    'ملاحظات',
    'ملاحظة',
    'notes',
    'note',
    'level note',
    'level notes',
    'remarks',
  ],
  ImportField.priceOverride: [
    'سعر خاص',
    'السعر الخاص',
    'السعر',
    'price',
    'price override',
    'custom price',
  ],
};

final _headerStripRe = RegExp(r'[#*_«»"]');
final _spacesRe = RegExp(r'\s+');

/// تطبيع ترويسة للمقارنة: قصّ، مسافات موحدة، لاتيني صغير، إزالة # و*
/// وعلامات ترقيم طرفية.
String normalizeHeader(Object? raw) {
  return (raw?.toString() ?? '')
      .trim()
      .toLowerCase()
      .replaceAll(_headerStripRe, '')
      .replaceAll(_spacesRe, ' ')
      .trim();
}

final _aliasIndex = <String, ImportField>{
  for (final entry in headerAliases.entries)
    for (final alias in entry.value) normalizeHeader(alias): entry.key,
};

/// رسم خريطة الأعمدة تلقائيًا: لكل عمود في الملف الحقل المطابق أو
/// null (يُتجاهل). أول عمود يفوز عند تنافس عمودين على نفس الحقل.
List<ImportField?> autoMapHeaders(List<Object?> headers) {
  final used = <ImportField>{};
  return headers.map((h) {
    final field = _aliasIndex[normalizeHeader(h)];
    if (field == null || used.contains(field)) return null;
    used.add(field);
    return field;
  }).toList();
}

final _nonDigitRe = RegExp(r'\D');

/// تطبيع رقم هاتف: أرقام فقط + فك الصيغة الدولية المصرية + استعادة
/// الصفر الأول المفقود (Excel/CSV يحوّل خلية الموبايل الرقمية لرقم
/// فتسقط الـ 0). يُستخدم للمقارنة وللتخزين معًا.
String normalizePhone(Object? raw) {
  var d = (raw?.toString() ?? '').replaceAll(_nonDigitRe, '');
  if (d.startsWith('0020')) {
    d = '0${d.substring(4)}';
  } else if (d.startsWith('20') && d.length == 12) {
    d = '0${d.substring(2)}';
  } else if (d.length == 10 && d.startsWith('1')) {
    d = '0$d';
  }
  return d;
}

final _leadingHashesRe = RegExp(r'^#+');

/// تطبيع كود طالب للمقارنة.
String normalizeCode(Object? raw) {
  return (raw?.toString() ?? '')
      .trim()
      .replaceAll(_leadingHashesRe, '')
      .toUpperCase();
}

/// تطبيع اسم للمقارنة (قاعدة 4): قصّ + مسافات داخلية موحدة + لاتيني صغير.
String normalizeName(String raw) =>
    raw.trim().replaceAll(_spacesRe, ' ').toLowerCase();

String _cellText(Object? v) {
  if (v == null) return '';
  return v.toString().trim();
}

/// سجل طالب مُستخرج من صف واحد بعد تطبيق خريطة الأعمدة.
class ParsedStudentRow {
  const ParsedStudentRow({
    required this.rowNumber,
    required this.name,
    this.code,
    this.grade,
    this.school,
    this.phone,
    this.guardianName,
    this.guardianPhone,
    this.groupName,
    this.levelNote,
    this.priceRaw,
  });

  /// رقم الصف في الملف (1 = أول صف بيانات بعد الترويسات).
  final int rowNumber;
  final String name;
  final String? code;
  final String? grade;
  final String? school;
  final String? phone;
  final String? guardianName;
  final String? guardianPhone;
  final String? groupName;
  final String? levelNote;

  /// نص السعر الخاص كما في الخلية (التحقق الرقمي في مرحلة التصنيف).
  final String? priceRaw;
}

/// تحويل صفوف خام (بعد صف الترويسات) لسجلات — الصفوف الفارغة
/// تمامًا تُتخطى.
List<ParsedStudentRow> rowsToStudents(
  List<List<Object?>> rawRows,
  List<ImportField?> mapping,
) {
  final out = <ParsedStudentRow>[];
  for (var idx = 0; idx < rawRows.length; idx++) {
    final cells = rawRows[idx];
    final values = <ImportField, String>{};
    for (var colIdx = 0; colIdx < mapping.length; colIdx++) {
      final field = mapping[colIdx];
      if (field == null) continue;
      if (colIdx >= cells.length) continue;
      final text = _cellText(cells[colIdx]);
      if (text.isNotEmpty) values[field] = text;
    }
    if (values.isEmpty) continue;
    String? get(ImportField f) => values[f];
    String? phoneNorm(ImportField f) {
      final v = get(f);
      if (v == null) return null;
      final n = normalizePhone(v);
      return n.isNotEmpty ? n : v;
    }

    out.add(ParsedStudentRow(
      rowNumber: idx + 1,
      name: get(ImportField.name) ?? '',
      code: get(ImportField.code),
      grade: get(ImportField.grade),
      school: get(ImportField.school),
      phone: phoneNorm(ImportField.phone),
      guardianName: get(ImportField.guardianName),
      guardianPhone: phoneNorm(ImportField.guardianPhone),
      groupName: get(ImportField.groupName),
      levelNote: get(ImportField.levelNote),
      priceRaw: get(ImportField.priceOverride),
    ),);
  }
  return out;
}

enum ImportRowStatus { ready, duplicate, error }

class ClassifiedRow {
  const ClassifiedRow({
    required this.row,
    required this.status,
    this.reason,
    this.priceOverride,
  });

  final ParsedStudentRow row;
  final ImportRowStatus status;

  /// سبب التكرار/الخطأ — null للجاهز.
  final ImportReason? reason;

  /// السعر الخاص المحلّل (null = سعر المجموعة الافتراضي).
  final double? priceOverride;
}

/// الحد الأدنى/الأقصى المقبول لأرقام هاتف موجودة في الصف.
bool isPlausiblePhone(String normalized) =>
    normalized.length >= 7 && normalized.length <= 15;

final _arabicIndicRe = RegExp(r'[٠-٩۰-۹]');

/// أرقام عربية مشرقية (٠-٩ ‏U+0660–U+0669) وممتدة (۰-۹ ‏U+06F0–U+06F9):
/// ليست أرقامًا ASCII فتُحذف صامتة عند أي تطبيع بـ \D — لذلك تُكتشف
/// صراحة قبل أي تطبيع، برسالة تسمّي المشكلة بدل «شكله غير صالح».
bool hasArabicIndicDigits(String value) => _arabicIndicRe.hasMatch(value);

/// خلية صيغة جدول (تبدأ بـ = بعد القصّ) — ليست قيمة مهما بدا محتواها.
bool isFormulaCell(String value) => value.trim().startsWith('=');

/// أول خلية صيغة في الصف (حقل + قيمة) — null إن لم توجد.
(ImportField, String)? _findFormulaCell(ParsedStudentRow row) {
  final values = <(ImportField, String?)>[
    (ImportField.name, row.name),
    (ImportField.code, row.code),
    (ImportField.grade, row.grade),
    (ImportField.school, row.school),
    (ImportField.phone, row.phone),
    (ImportField.guardianName, row.guardianName),
    (ImportField.guardianPhone, row.guardianPhone),
    (ImportField.groupName, row.groupName),
    (ImportField.levelNote, row.levelNote),
    (ImportField.priceOverride, row.priceRaw),
  ];
  for (final (field, value) in values) {
    if (value != null && value != '' && isFormulaCell(value)) {
      return (field, value);
    }
  }
  return null;
}

/// تحذير حد خطة الطلاب في المعاينة — تحذير فقط لا حظر: الحارس
/// الخادمي هو من يرفض عند الحفظ صفًا صفًا بعلامة `limit_reached`.
sealed class PlanLimitWarning {
  const PlanLimitWarning();
}

class PlanLimitReached extends PlanLimitWarning {
  const PlanLimitReached({required this.used, required this.limit});
  final int used;
  final int limit;
}

class PlanLimitExceeds extends PlanLimitWarning {
  const PlanLimitExceeds({
    required this.used,
    required this.limit,
    required this.importCount,
    required this.saveable,
  });
  final int used;
  final int limit;
  final int importCount;
  final int saveable;
}

/// limit ‏null = بلا حد معروف ⇒ بلا تحذير أبدًا.
PlanLimitWarning? planLimitWarning({
  required int? limit,
  required int used,
  required int importCount,
}) {
  if (limit == null || importCount <= 0) return null;
  final remaining = limit - used;
  if (remaining <= 0) return PlanLimitReached(used: used, limit: limit);
  if (importCount <= remaining) return null;
  return PlanLimitExceeds(
    used: used,
    limit: limit,
    importCount: importCount,
    saveable: remaining,
  );
}

/// طالب حالي بالحقول اللازمة للمقارنة فقط (اسم/كود/موبايل).
class ExistingStudentKey {
  const ExistingStudentKey({
    required this.name,
    required this.publicCode,
    this.phone,
  });

  final String name;
  final String publicCode;
  final String? phone;
}

final _priceStripRe = RegExp(r'[,،\s]');

/// تصنيف كل صف: خطأ ← تكرار (قاعدة بيانات ثم داخل الملف) ← جاهز.
List<ClassifiedRow> classifyRows(
  List<ParsedStudentRow> rows,
  List<ExistingStudentKey> existing,
) {
  final existingByCode = <String, String>{};
  final existingByPhone = <String, String>{};
  final existingByName = <String, String>{};
  for (final s in existing) {
    final code = normalizeCode(s.publicCode);
    if (code.isNotEmpty) existingByCode[code] = s.publicCode;
    final phone = normalizePhone(s.phone);
    if (phone.isNotEmpty) existingByPhone[phone] = phone;
    final name = normalizeName(s.name);
    if (name.isNotEmpty) existingByName[name] = s.name;
  }
  final seenCodes = <String, int>{};
  final seenPhones = <String, int>{};
  final seenNames = <String, int>{};

  ClassifiedRow error(ParsedStudentRow row, ImportReason reason,
          [double? price,]) =>
      ClassifiedRow(
        row: row,
        status: ImportRowStatus.error,
        reason: reason,
        priceOverride: price,
      );
  ClassifiedRow duplicate(
          ParsedStudentRow row, ImportReason reason, double? price,) =>
      ClassifiedRow(
        row: row,
        status: ImportRowStatus.duplicate,
        reason: reason,
        priceOverride: price,
      );

  return rows.map((row) {
    // — خلية صيغة أولًا: الصيغة ليست قيمة — تُرفض برسالة تسمّي الحقل
    final formula = _findFormulaCell(row);
    if (formula != null) {
      return error(
        row,
        ImportReason('students_imp_reason_formula_cell', {
          'field': formula.$1,
          'value': formula.$2,
        }),
      );
    }
    // — أخطاء بنيوية أولًا
    if (row.name.isEmpty) {
      return error(row, const ImportReason('students_imp_reason_name_empty'));
    }
    // — أرقام عربية في الحقول الرقمية: تُرفض برسالة تسمّي المشكلة
    if (row.phone != null && hasArabicIndicDigits(row.phone!)) {
      return error(
        row,
        ImportReason(
            'students_imp_reason_phone_arabic_digits', {'phone': row.phone!},),
      );
    }
    if (row.guardianPhone != null && hasArabicIndicDigits(row.guardianPhone!)) {
      return error(
        row,
        ImportReason('students_imp_reason_guardian_phone_arabic_digits',
            {'phone': row.guardianPhone!},),
      );
    }
    if (row.priceRaw != null &&
        row.priceRaw != '' &&
        hasArabicIndicDigits(row.priceRaw!)) {
      return error(
        row,
        ImportReason('students_imp_reason_price_arabic_digits',
            {'price': row.priceRaw!},),
      );
    }
    double? price;
    if (row.priceRaw != null && row.priceRaw != '') {
      final n = double.tryParse(row.priceRaw!.replaceAll(_priceStripRe, ''));
      if (n == null || !n.isFinite || n < 0) {
        return error(
          row,
          ImportReason(
              'students_imp_reason_price_invalid', {'price': row.priceRaw!},),
        );
      }
      price = n;
    }
    if (row.phone != null) {
      final np = normalizePhone(row.phone);
      if (!isPlausiblePhone(np)) {
        return error(
          row,
          ImportReason(
              'students_imp_reason_phone_invalid', {'phone': row.phone!},),
          price,
        );
      }
    }
    // — موبايل ولي الأمر بنفس قاعدة موبايل الطالب (7–15 رقمًا بعد التطبيع)
    if (row.guardianPhone != null) {
      final np = normalizePhone(row.guardianPhone);
      if (!isPlausiblePhone(np)) {
        return error(
          row,
          ImportReason('students_imp_reason_guardian_phone_invalid',
              {'phone': row.guardianPhone!},),
          price,
        );
      }
    }

    // — تكرار ضد قاعدة البيانات
    final code = normalizeCode(row.code);
    if (code.isNotEmpty && existingByCode.containsKey(code)) {
      return duplicate(
        row,
        ImportReason(
            'students_imp_reason_code_exists', {'code': row.code ?? ''},),
        price,
      );
    }
    final phone = normalizePhone(row.phone);
    if (phone.isNotEmpty && existingByPhone.containsKey(phone)) {
      return duplicate(
        row,
        ImportReason(
            'students_imp_reason_phone_exists', {'phone': row.phone ?? ''},),
        price,
      );
    }

    // — تكرار داخل الملف نفسه
    if (code.isNotEmpty && seenCodes.containsKey(code)) {
      return duplicate(
        row,
        ImportReason('students_imp_reason_dup_code_in_file',
            {'row': '${seenCodes[code] ?? 0}'},),
        price,
      );
    }
    if (phone.isNotEmpty && seenPhones.containsKey(phone)) {
      return duplicate(
        row,
        ImportReason('students_imp_reason_dup_phone_in_file',
            {'row': '${seenPhones[phone] ?? 0}'},),
        price,
      );
    }
    if (code.isNotEmpty) seenCodes[code] = row.rowNumber;
    if (phone.isNotEmpty) seenPhones[phone] = row.rowNumber;

    // — قاعدة 4: صف بلا كود ولا موبايل — الاسم وحده هو المفتاح.
    // ضد قاعدة البيانات أولًا، ثم ضد صف سابق بلا مفتاح بنفس الاسم.
    // صف بمفتاح لا يدخل هذه المقارنة إطلاقًا ولا يُسجَّل فيها.
    if (code.isEmpty && phone.isEmpty) {
      final name = normalizeName(row.name);
      if (name.isNotEmpty && existingByName.containsKey(name)) {
        return duplicate(
          row,
          ImportReason('students_imp_reason_name_exists', {'name': row.name}),
          price,
        );
      }
      if (name.isNotEmpty && seenNames.containsKey(name)) {
        return duplicate(
          row,
          ImportReason('students_imp_reason_dup_name_in_file',
              {'row': '${seenNames[name] ?? 0}'},),
          price,
        );
      }
      if (name.isNotEmpty) seenNames[name] = row.rowNumber;
    }

    return ClassifiedRow(
      row: row,
      status: ImportRowStatus.ready,
      priceOverride: price,
    );
  }).toList();
}

/// هل يبدو صف المثال في القالب؟ (حتى لا يُستورد لو رفعه المدرس كما هو)
bool isTemplateExampleRow(ParsedStudentRow row) => row.name.startsWith('مثال:');
