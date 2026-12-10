/// تحليل الروابط العميقة والملصوقة — مرآة أشكال روابط الويب العامة:
/// بوابة ولي أمر `/portal?student=<uuid>&t=<token>` (ويُقبل
/// `/portal/<uuid>?t=` و`token=` بدل `t=`)، بوابة طالب
/// `/student-portal?t=`، امتحان `/exam?t=`، وتعيين كلمة سر
/// `/reset-password`. تُقبل الروابط كاملة (https لأي مضيف — التحقق
/// من المضيف مسؤولية App Links على أندرويد، والاعتماد الحقيقي هو
/// التوكن الموقّع خادميًا) وبمخطط التطبيق `mister://` وكمسار عارٍ،
/// وتُقبل أيضًا المواقع الداخلية نفسها (`/portal-mode`، `/exam/<t>`).
/// أي شكل آخر = `null` (رابط ميت — حالة مصممة عند المستدعي،
/// مرآة D147: لا خطأ خام أبدًا).
enum DeepLinkKind { guardianPortal, studentPortal, exam, resetPassword }

/// رابط محلَّل: نوعه + موقعه الداخلي الجاهز لـ go_router.
class DeepLink {
  const DeepLink(this.kind, this.location);

  final DeepLinkKind kind;
  final String location;
}

/// يحلّل نصًا ملصوقًا أو رابطًا عميقًا واردًا من المنصة.
/// النص المحيط (رسالة واتساب فيها الرابط) مقبول: يُستخرج أول
/// مقطع يبدأ بـ `http://`/`https://`/`mister://` أو `/`.
DeepLink? parseDeepLink(String input) {
  final uri = _extractUri(input.trim());
  if (uri == null) return null;
  final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  final params = uri.queryParameters;
  final token = _firstNonEmpty([params['t'], params['token']]);

  if (segments.isEmpty) return null;
  switch (segments.first) {
    case 'portal':
      final studentId = _firstNonEmpty([
        params['student'],
        if (segments.length > 1) segments[1],
      ]);
      return DeepLink(
        DeepLinkKind.guardianPortal,
        Uri(
          path: '/portal-mode',
          queryParameters: {
            'role': 'guardian',
            if (studentId != null) 'student': studentId,
            if (token != null) 't': token,
          },
        ).toString(),
      );
    case 'student-portal':
      return DeepLink(
        DeepLinkKind.studentPortal,
        Uri(
          path: '/portal-mode',
          queryParameters: {
            'role': 'student',
            if (token != null) 't': token,
          },
        ).toString(),
      );
    case 'portal-mode':
      final role = params['role'] == 'student'
          ? DeepLinkKind.studentPortal
          : DeepLinkKind.guardianPortal;
      return DeepLink(role, uri.toString());
    case 'exam':
      final pathToken = segments.length > 1 ? segments[1] : null;
      final examToken = _firstNonEmpty([token, pathToken]);
      // بلا توكن: الموقع نفسه يفتح حالة الامتحان المصممة
      // («رابط الامتحان غير صالح أو منتهي») لا خطأ خام.
      return DeepLink(
        DeepLinkKind.exam,
        examToken == null ? '/exam' : '/exam/${Uri.encodeComponent(examToken)}',
      );
    case 'reset-password':
      // نقطة ربط #377: الشاشة الكاملة هناك؛ هنا يمرّ الرابط
      // بمعاملاته كما هو لمسار مصمم بلا خطأ خام.
      return DeepLink(
        DeepLinkKind.resetPassword,
        Uri(
          path: '/reset-password',
          queryParameters: params.isEmpty ? null : params,
        ).toString(),
      );
    default:
      return null;
  }
}

String? _firstNonEmpty(List<String?> values) {
  for (final value in values) {
    if (value != null && value.trim().isNotEmpty) return value.trim();
  }
  return null;
}

Uri? _extractUri(String text) {
  if (text.isEmpty) return null;
  // مقطع الرابط داخل نص محيط: أول بداية معروفة حتى أول مسافة.
  final match = RegExp(r'(https?://|mister://|/)\S*').firstMatch(text);
  if (match == null) return null;
  var candidate = match.group(0)!;
  // علامات ترقيم لاصقة بنهاية الرابط داخل جملة عربية/إنجليزية.
  candidate = candidate.replaceAll(RegExp(r'[.,;:!?؟،)\]]+$'), '');
  final uri = Uri.tryParse(candidate);
  if (uri == null) return null;
  if (uri.scheme.isNotEmpty &&
      uri.scheme != 'http' &&
      uri.scheme != 'https' &&
      uri.scheme != 'mister') {
    return null;
  }
  // mister://portal?... — المضيف هنا هو أول مقطع مسار فعليًا.
  if (uri.scheme == 'mister' && uri.host.isNotEmpty) {
    return uri.replace(
      scheme: '',
      host: '',
      path: '/${uri.host}${uri.path}',
    );
  }
  return uri;
}
