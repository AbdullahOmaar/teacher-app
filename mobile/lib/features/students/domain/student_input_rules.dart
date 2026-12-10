import 'package:mister/core/phone/egyptian_phone.dart';
import 'package:mister/core/text/text_cleaning.dart';
import 'package:mister/features/students/domain/models/bulk_import.dart';
import 'package:mister/features/students/domain/models/student.dart';

/// قواعد إدخال الطالب عند الحفظ — مرآة `normalizeStudentInput`
/// و`validateStudentPhones` في `features/students/api.ts` على
/// الويب حرفيًا (PAR-03 + D6): الويب يطبّع ثم يتحقق في طبقة
/// البيانات قبل أي كتابة، فتفعل طبقة بيانات الموبايل الشيء نفسه
/// في `StudentsRepositoryImpl` والتنفيذ الوهمي معًا — لا مسار
/// حفظ يفلت (إنشاء/تعديل/إنشاء ذرّي/استيراد جماعي، وقبول قائمة
/// الانتظار يمر عبر create فيُغطى تلقائيًا).

String? _cleanNullable(String? v) => v == null ? null : cleanText(v);

/// (D6): الأسماء تُنزع وسوم HTML منها قبل التنظيف — اسم ملصوق
/// فيه وسوم كان يُخزَّن حرفيًا ويظهر مشوّهًا في القوائم.
String _cleanName(String v) => cleanText(stripHtmlTags(v));

/// تطبيع إدخال طالب قبل أي حفظ (دفعة 11 + D6): أسماء منزوعة
/// الوسوم ومنظفة، نصوص حرة منظفة (قصّ + دمج مسافات)، وموبايلات
/// بصيغة التخزين الموحدة 01xxxxxxxxx (الفارغ يُترك كما هو —
/// الحقلان اختياريان، وغير الصالح يُترك خامًا ليرفضه
/// [studentPhoneErrorKey] برسالة مصممة بدل أن يُكتب مشوّهًا).
StudentInput normalizeStudentInput(StudentInput input) {
  return StudentInput(
    name: _cleanName(input.name),
    grade: _cleanNullable(input.grade),
    school: _cleanNullable(input.school),
    phone: normalizeStoredPhone(input.phone),
    guardianName:
        input.guardianName == null ? null : _cleanName(input.guardianName!),
    guardianPhone: normalizeStoredPhone(input.guardianPhone),
    levelNote: _cleanNullable(input.levelNote),
  );
}

/// نفس تطبيع [normalizeStudentInput] لحقول الاستيراد/الإنشاء
/// الذرّي (مرآة `bulkRowPayload` في الويب — MR-D82: حمولة
/// الاستيراد كانت ترسل القيم خامًا بينما كل مسار آخر يطبّعها).
BulkStudentInput normalizeBulkStudentInput(BulkStudentInput input) {
  return BulkStudentInput(
    name: _cleanName(input.name),
    grade: _cleanNullable(input.grade),
    school: _cleanNullable(input.school),
    phone: normalizeStoredPhone(input.phone),
    guardianName:
        input.guardianName == null ? null : _cleanName(input.guardianName!),
    guardianPhone: normalizeStoredPhone(input.guardianPhone),
    levelNote: _cleanNullable(input.levelNote),
    paused: input.paused,
  );
}

/// تحقق نقي من موبايلات الطالب: أي رقم غير فارغ لازم يكون
/// موبايلًا مصريًا صالحًا (010/011/012/015، 11 رقمًا بعد
/// التطبيع) — والأرقام العربية تُحوَّل للاتينية أولًا داخل
/// المدقق نفسه. يعيد مفتاح ARB لرسالة الخطأ أو null؛ طبقة
/// الـdomain بلا نصوص عرض، والريبو يرميه AppError والواجهة
/// تترجمه (نفس مفاتيح الويب: students.formPhoneError /
/// students.formGuardianPhoneError).
String? studentPhoneErrorKey(StudentInput input) => studentPhonesErrorKey(
      phone: input.phone,
      guardianPhone: input.guardianPhone,
    );

/// نفس تحقق [studentPhoneErrorKey] بقيم خام — لمسارات الحفظ
/// التي لا تحمل [StudentInput] (الإنشاء الذرّي/الجماعي
/// BulkStudentInput).
String? studentPhonesErrorKey({String? phone, String? guardianPhone}) {
  if (phone != null &&
      phone.trim() != '' &&
      validateEgyptianMobile(phone) == null) {
    return 'students_form_phone_error';
  }
  if (guardianPhone != null &&
      guardianPhone.trim() != '' &&
      validateEgyptianMobile(guardianPhone) == null) {
    return 'students_form_guardian_phone_error';
  }
  return null;
}
