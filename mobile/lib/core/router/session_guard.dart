import 'package:flutter/foundation.dart';

/// حارس الجلسة للملاحة (F1-T5) — يربط حالة مصادقة GoTrue ببوابة
/// go_router: غير مسجّل ← `/login` (مع `from` للرجوع بعد الدخول)،
/// ومسجّل يفتح `/login` ← وجهته أو `/home`.
///
/// الحالة ثلاثية: `null` = لسه مش معروفة (أول إقلاع قبل أول حدث
/// جلسة) — لا إعادة توجيه وقتها أبدًا؛ والشاشات نفسها عندها حالاتها
/// المصممة لغياب الجلسة. وبلا عميل Supabase أصلًا (بناء دخاني —
/// bootstrap يقلع بلا عميل) يفضل الحارس صامتًا على طول: المزوّد
/// لا يصله أي حدث فلا يوجّه أبدًا، وسلوك التطبيق يبقى كما كان.
///
/// الأسطح العامة (لا يلمسها الحارس أبدًا): `/splash` و`/login`
/// و`/reset-password` (جلسة الاستعادة تُبنى داخله — مرآة الويب)
/// وبوابات التوكن — `/portal-mode` و`/exam/:token`، وأشكال روابط
/// الويب العامة (`/portal`، `/portal/:studentId`، `/student-portal`،
/// `/exam`، `/reset-password`) — جلسات بوابة منفصلة عن GoTrue بعقد F2-T5.
class SessionGuard extends ChangeNotifier {
  bool? _signedIn;

  /// آخر حالة جلسة معروفة — null = غير معروفة بعد.
  bool? get signedIn => _signedIn;

  /// تغذية من تيار أحداث المصادقة (قيمة = وجود جلسة).
  void update(bool value) {
    if (_signedIn == value) return;
    _signedIn = value;
    notifyListeners();
  }

  static bool _isPublic(String location) {
    final path = Uri.parse(location).path;
    return path == '/splash' ||
        path == '/login' ||
        path == '/reset-password' ||
        path == '/portal-mode' ||
        path == '/portal' ||
        path.startsWith('/portal/') ||
        path == '/student-portal' ||
        path == '/exam' ||
        path.startsWith('/exam/');
  }

  /// قرار التوجيه لمسار حالي — null = بلا توجيه.
  /// دالة نقية على الحالة الحالية (قابلة للاختبار بلا إطار).
  String? redirect(String location) {
    final known = _signedIn;
    if (known == null) return null;
    final uri = Uri.parse(location);
    if (!known) {
      if (_isPublic(location)) return null;
      return Uri(
        path: '/login',
        queryParameters: {'from': location},
      ).toString();
    }
    if (uri.path == '/login') {
      final from = uri.queryParameters['from'];
      // رجوع للوجهة المطلوبة أصلًا — بشرط ألا تكون سطحًا عامًا
      // (دورة) وأن تكون مسارًا داخليًا معروفًا الشكل.
      if (from != null && from.startsWith('/') && !_isPublic(from)) {
        return from;
      }
      return '/home';
    }
    return null;
  }
}
