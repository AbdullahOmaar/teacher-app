import 'package:mister/core/phone/egyptian_phone.dart';
import 'package:mister/features/students/domain/models/student.dart';

/// قواعد موبايلات الطالب عند الحفظ الفردي (إنشاء/تعديل) — مرآة
/// `normalizeStudentInput` (جزء الموبايلات) و`validateStudentPhones`
/// في `features/students/api.ts` على الويب حرفيًا (PAR-03):
/// الويب يطبّع ثم يتحقق في طبقة البيانات قبل أي كتابة، فتفعل
/// طبقة بيانات الموبايل الشيء نفسه في `StudentsRepositoryImpl`
/// والتنفيذ الوهمي معًا — لا مسار حفظ يفلت.

/// تطبيع موبايلات الإدخال لصيغة التخزين الموحدة 01xxxxxxxxx:
/// الفارغ يُترك كما هو (الحقلان اختياريان)، والصالح يُخزَّن
/// موحّدًا، وغير الصالح يُترك خامًا ليرفضه [studentPhoneErrorKey]
/// برسالة مصممة بدل أن يُكتب مشوّهًا (عائلة MR-D44).
StudentInput normalizeStudentInputPhones(StudentInput input) {
  return StudentInput(
    name: input.name,
    grade: input.grade,
    school: input.school,
    phone: normalizeStoredPhone(input.phone),
    guardianName: input.guardianName,
    guardianPhone: normalizeStoredPhone(input.guardianPhone),
    levelNote: input.levelNote,
  );
}

/// تحقق نقي من موبايلات الطالب: أي رقم غير فارغ لازم يكون موبايلًا
/// مصريًا صالحًا (010/011/012/015، 11 رقمًا بعد التطبيع) — والأرقام
/// العربية تُحوَّل للاتينية أولًا داخل المدقق نفسه. يعيد مفتاح ARB
/// لرسالة الخطأ أو null؛ طبقة الـdomain بلا نصوص عرض، والريبو
/// يرميه AppError والواجهة تترجمه (نفس مفاتيح الويب:
/// students.formPhoneError / students.formGuardianPhoneError).
String? studentPhoneErrorKey(StudentInput input) => studentPhonesErrorKey(
      phone: input.phone,
      guardianPhone: input.guardianPhone,
    );

/// نفس تحقق [studentPhoneErrorKey] بقيم خام — لمسارات الحفظ التي لا
/// تحمل [StudentInput] (الإنشاء الذرّي/الجماعي BulkStudentInput).
/// بديل موحّد عن `validateStudentPhones` القديمة في phone_validation
/// المحذوفة: نفس المفاتيح ونفس السماح بالفارغ، لكن بالقاعدة الكاملة
/// في core/phone (تحويل الأرقام العربية أولًا — نسخة الويب حرفيًا).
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
