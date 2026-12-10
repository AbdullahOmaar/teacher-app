// تحققات مصادقة صافية — مرآة دوال الويب في
// `src/features/auth/api.ts` (validateEmailField / signUpNextStep /
// onboardingPrefill). كل خطأ يرجع مفتاح ARB — الواجهة تعرض ترجمته
// فقط (عقود §5).

/// صيغة بريد مقبولة — نفس نمط قيد القاعدة في 0006 تقريبًا
/// (مرآة `INVITE_EMAIL_RE` في الويب).
final RegExp inviteEmailRe = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

/// فحص حقل البريد في نماذج المصادقة (3A-911): يرجع مفتاح ARB
/// لرسالة جاهزة للعرض أو null عند السلامة.
String? validateEmailFieldKey(String raw) {
  final email = raw.trim();
  if (email.isEmpty) return 'auth_err_email_required';
  if (!inviteEmailRe.hasMatch(email)) return 'auth_auth_api_invalid_email';
  return null;
}

/// قرار شاشة ما بعد التسجيل (3A-904): جلسة فورية أو دخول فوري
/// ناجح بنفس البيانات ← دخول؛ غير ذلك شاشة إدخال الكود إلزامية
/// بلا أي تخطٍّ. لا طريق مسدود في أي حالة.
enum SignUpNextStep { enter, code }

SignUpNextStep signUpNextStep({
  required bool hasSession,
  required bool instantSignInOk,
}) =>
    hasSession || instantSignInOk ? SignUpNextStep.enter : SignUpNextStep.code;

/// تعبئة شاشة إكمال الحساب (Onboarding) من بيانات الحساب (3A-931):
/// مسجّل الإيميل يحمل display_name من نموذج التسجيل، بينما يضع
/// GoTrue اسم حساب جوجل في full_name/name بلا display_name.
/// الأولوية: display_name ثم full_name ثم name، والهاتف من
/// البيانات الوصفية أو رقم الحساب نفسه (حسابات الهاتف P5-3).
({String displayName, String phone}) onboardingPrefill({
  Map<String, dynamic>? userMetadata,
  String? userPhone,
}) {
  final meta = userMetadata ?? const {};
  String str(Object? v) => v is String ? v : '';
  final name = str(meta['display_name']).isNotEmpty
      ? str(meta['display_name'])
      : str(meta['full_name']).isNotEmpty
          ? str(meta['full_name'])
          : str(meta['name']);
  final phone =
      str(meta['phone']).isNotEmpty ? str(meta['phone']) : (userPhone ?? '');
  return (displayName: name, phone: phone);
}
