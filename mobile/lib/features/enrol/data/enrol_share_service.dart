import 'package:share_plus/share_plus.dart';

/// نتيجة مشاركة نص — ما يقرر إن كان الرابط «وصل للمستخدم»:
/// نجاح المشاركة فقط يُسجَّل؛ الإلغاء من المستخدم لا يُظهر خطأ.
/// قابلة للحقن في الفيوموديل حتى تُختبَر بلا قنوات منصة.
abstract class EnrolShareService {
  Future<bool> shareText(String text);
}

/// التنفيذ الحقيقي عبر `share_plus` (ورقة المشاركة الأصلية).
class SharePlusEnrolShareService implements EnrolShareService {
  @override
  Future<bool> shareText(String text) async {
    try {
      final result = await SharePlus.instance.share(
        ShareParams(text: text),
      );
      return result.status == ShareResultStatus.success;
    } catch (_) {
      return false;
    }
  }
}
