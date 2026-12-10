/// تحليل رابط استعادة ملصوق — مرآة `adoptRecoveryLink` في الويب
/// (features/auth/api.ts — OS-19): قالب الاستعادة الحي يبعت رابطًا
/// لا كودًا، فلو لصق المستخدم الرابط نستخرج منه جلسة الاستعادة
/// نفسها التي كان سينشئها فتح الرابط. نقبل الشكلين: implicit
/// ‏(#access_token&refresh_token) وPKCE ‏(?code)، ونرفض رابطًا
/// منتهيًا أو غير صالح — التحليل نقي هنا، والتبنّي الفعلي
/// (setSession/exchangeCode) عند طبقة البيانات.
sealed class RecoveryLinkTarget {
  const RecoveryLinkTarget();
}

/// جلسة implicit كاملة في مقطع الرابط.
class RecoveryLinkSession extends RecoveryLinkTarget {
  const RecoveryLinkSession({
    required this.accessToken,
    required this.refreshToken,
  });

  final String accessToken;
  final String refreshToken;
}

/// كود PKCE يُستبدل بجلسة.
class RecoveryLinkCode extends RecoveryLinkTarget {
  const RecoveryLinkCode(this.code);

  final String code;
}

/// رابط غير صالح أو منتهٍ أو بلا اعتماد — رسالة مصممة واحدة.
class RecoveryLinkInvalid extends RecoveryLinkTarget {
  const RecoveryLinkInvalid();
}

/// تحليل نص ملصوق إلى هدف تبنٍّ — نفس ترتيب فحوص الويب حرفيًا:
/// خطأ صريح في الرابط أولًا، ثم زوج التوكنات، ثم كود PKCE.
RecoveryLinkTarget parseRecoveryLink(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return const RecoveryLinkInvalid();
  final withScheme =
      RegExp(r'^https?://', caseSensitive: false).hasMatch(text)
          ? text
          : 'https://$text';
  final Uri url;
  try {
    url = Uri.parse(withScheme);
  } catch (_) {
    return const RecoveryLinkInvalid();
  }
  // Uri.parse متسامح جدًا (لا يرمي على نص بلا مضيف) — بلا مضيف
  // لا رابط أصلًا، فنرفض كما يرفض `new URL` في الويب.
  if (url.host.isEmpty) return const RecoveryLinkInvalid();
  final hash = Uri.splitQueryString(url.fragment);
  final query = url.queryParameters;
  final errText = hash['error_description'] ?? query['error_description'];
  final errCode = hash['error'] ?? query['error'];
  if (errText != null || errCode != null) {
    return const RecoveryLinkInvalid();
  }
  final accessToken = hash['access_token'] ?? query['access_token'];
  final refreshToken = hash['refresh_token'] ?? query['refresh_token'];
  if (accessToken != null &&
      accessToken.isNotEmpty &&
      refreshToken != null &&
      refreshToken.isNotEmpty) {
    return RecoveryLinkSession(
      accessToken: accessToken,
      refreshToken: refreshToken,
    );
  }
  final code = query['code'] ?? hash['code'];
  if (code != null && code.isNotEmpty) return RecoveryLinkCode(code);
  return const RecoveryLinkInvalid();
}

/// فحص حقل البريد — مرآة `validateEmailField` في الويب: يعيد
/// مفتاح ARB للخطأ أو null عند السلامة (نفس تعبير INVITE_EMAIL_RE).
String? validateEmailFieldKey(String raw) {
  final email = raw.trim();
  if (email.isEmpty) return 'auth_err_email_required';
  if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
    return 'auth_auth_api_invalid_email';
  }
  return null;
}
