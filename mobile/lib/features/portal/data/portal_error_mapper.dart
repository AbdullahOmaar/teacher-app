// ترجمة أخطاء عمل البوابات/الامتحانات — مرآة portalErrorInfo /
// examErrorInfo / proofErrorMessage في الويب، لكن إلى مفاتيح ARB.
// RPCs تعيد {error} داخل البيانات (لا استثناء) فالريبو يلتقطها هنا؛
// النص الخام لا يغادر هذه الطبقة أبدًا.
import 'package:mister/core/error/app_error.dart';

AppError _auth(String arbKey) =>
    AppError(kind: AppErrorKind.auth, arbKey: arbKey);

AppError _validation(String arbKey) =>
    AppError(kind: AppErrorKind.validation, arbKey: arbKey);

/// خطأ دخول/claim/تغيير كلمة سر بوابة — الرسالة الخادمية عامة عمدًا.
/// تعدد المطابقات (0099) له رسالته المصممة كما في showError بالويب.
AppError mapPortalAuthError(String? message, String fallbackKey) {
  final msg = (message ?? '').toLowerCase();
  if (msg.contains('multiple accounts match')) {
    return _auth('portal_login_multiple_error');
  }
  return _auth(fallbackKey);
}

/// خطأ رابط بوابة غير صالح/منتهٍ (overview / proofs / notifications).
bool _isInvalidLink(String message) =>
    message.contains('invalid or expired') ||
    message.contains('not authorized') ||
    message.contains('token not valid');

/// أخطاء إثباتات الدفع في البوابة (proofErrorMessage في الويب).
AppError mapPortalProofError(String? message) {
  final msg = (message ?? '').toLowerCase();
  if (_isInvalidLink(msg)) {
    return _auth('portal_link_invalid_error');
  }
  if (msg.contains('section disabled')) {
    return _validation('portal_proof_error_section_disabled');
  }
  if (msg.contains('too many pending proofs')) {
    return _validation('portal_proof_error_too_many');
  }
  if (msg.contains('invalid amount')) {
    return _validation('portal_proof_error_invalid_amount');
  }
  if (msg.contains('invalid file type')) {
    return _validation('portal_proof_error_invalid_file_type');
  }
  if (msg.contains('file too large')) {
    return _validation('portal_proof_error_too_large');
  }
  return _validation('portal_proof_error_generic');
}

/// أخطاء تنبيهات البوابة — الرابط غير الصالح له مفتاحه، والباقي عام.
AppError mapPortalNotificationsError(String? message) {
  final msg = (message ?? '').toLowerCase();
  if (_isInvalidLink(msg)) {
    return _auth('portal_link_invalid_error');
  }
  return AppError.unknown();
}

/// أخطاء عمل الامتحانات (examErrorInfo في الويب — مطابقة بالنص).
AppError mapExamError(String? message) {
  final msg = (message ?? '').toLowerCase();
  if (_isInvalidLink(msg)) {
    return _auth('exam_error_invalid');
  }
  if (msg.contains('exam not published')) {
    return _validation('exam_error_not_published');
  }
  if (msg.contains('exam not started yet')) {
    return _validation('exam_error_not_started');
  }
  if (msg.contains('exam window closed')) {
    return _validation('exam_error_window_closed');
  }
  if (msg.contains('too many attempts')) {
    return _validation('exam_error_too_many_attempts');
  }
  if (msg.contains('student code not found')) {
    return _validation('exam_error_code_not_found');
  }
  if (msg.contains('student not in exam group')) {
    return _validation('exam_error_not_in_group');
  }
  if (msg.contains('student is paused')) {
    return _validation('exam_error_paused');
  }
  if (msg.contains('attempt limit reached')) {
    return _validation('exam_error_attempt_limit');
  }
  if (msg.contains('exam has no gradable questions')) {
    return _validation('exam_error_no_questions');
  }
  if (msg.contains('time expired')) {
    return _validation('exam_error_time_expired');
  }
  if (msg.contains('portal session invalid')) {
    return _auth('exam_error_session_invalid');
  }
  if (msg.contains('student account required')) {
    return _auth('exam_error_student_account_required');
  }
  return _validation('exam_error_generic');
}
