import 'package:mister/features/students/domain/models/bulk_import.dart';

/// ترجمة علامة خطأ صف في الاستيراد الجماعي لسبب قاموسي — نقل
/// `mapBulkImportRowError` + `mapCreateStudentWithEnrollmentsError`
/// من الويب بنفس المفردات والترتيب. اختلافان شكليان بفعل قواعد
/// الموبايل: (١) الناتج `ImportReason` (مفتاح + وسائط) لا نص مترجم
/// — الترجمة عند العرض؛ (٢) علامة غير معروفة تعود null (المتصل
/// يسقط لرسالة الإضافة العامة) بدل تمرير النص الخام كما يفعل
/// الويب — القاعدة الحديدية: لا نص خام من الخادم يصل للواجهة.
/// العلامات الداخلية ببادئة `arb:` أخطاء عميل مُرّرت عبر
/// `AppError` (فشل مقطع/مسار قديم) ومفتاحها هو الرسالة نفسها.
ImportReason? mapBulkImportRowError(String? marker, {String? code}) {
  if (marker == null || marker.isEmpty) return null;
  if (marker.startsWith('arb:')) {
    return ImportReason(marker.substring(4));
  }
  if (marker == 'duplicate_code') {
    return ImportReason(
        'students_imp_reason_code_exists', {'code': code ?? ''},);
  }
  if (marker.contains('limit_reached')) {
    return const ImportReason('settings_usage_limit_students_reached');
  }
  if (RegExp(r'^(group_full|group_archived|invalid |forbidden|too_many_rows)')
      .hasMatch(marker)) {
    return _mapAtomicRowError(marker);
  }
  return null;
}

/// مفردات دالة 0082 (إنشاء ذرّي) — نفس ترتيب فحوص الويب.
ImportReason _mapAtomicRowError(String message) {
  final full = RegExp(r'group_full:(\d+)').firstMatch(message);
  if (full != null) {
    return ImportReason(
        'students_enroll_group_full', {'capacity': int.parse(full.group(1)!)},);
  }
  final archived = RegExp(r'group_archived:(.+)').firstMatch(message);
  if (archived != null) {
    return ImportReason(
        'students_enroll_group_archived', {'name': archived.group(1)!.trim()},);
  }
  if (message.contains('invalid phone')) {
    return const ImportReason('students_form_phone_error');
  }
  if (message.contains('invalid guardian phone')) {
    return const ImportReason('students_form_guardian_phone_error');
  }
  if (message.contains('invalid name')) {
    return const ImportReason('students_form_name_required');
  }
  if (message.contains('forbidden')) {
    return const ImportReason('assistant_err_forbidden');
  }
  // too_many_rows وأي علامة أخرى داخل البوابة: رسالة التسجيل العامة
  // (مصير friendlyDbError في الويب).
  return const ImportReason('students_enroll_error');
}
