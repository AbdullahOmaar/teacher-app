import 'dart:convert';

import 'package:share_plus/share_plus.dart';

/// نتيجة مشاركة ملف — ما يقرر إن كان التصدير «وصل للمستخدم»:
/// نجاح المشاركة فقط يحدّث `last_export_at` (عقد الويب: التحديث
/// بعد نجاح التنزيل فقط)؛ الإلغاء من المستخدم لا يحدّث شيئًا ولا
/// يُظهر خطأ؛ تعذّر المشاركة يُظهر `settings_backup_share_failed`.
enum ShareOutcome { shared, dismissed, unavailable }

/// مشاركة ملف نصي (JSON/CSV) عبر ورقة المشاركة الأصلية — بديل
/// التنزيل المباشر في المتصفح (بلا مشاركة = ملف لا يصل للمستخدم).
/// قابلة للحقن في الفيوموديل حتى تُختبَر بلا قنوات منصة.
abstract class BackupShareService {
  Future<ShareOutcome> shareTextFile({
    required String filename,
    required String content,
    required String mimeType,
  });
}

/// التنفيذ الحقيقي عبر `share_plus` (الملف يُمرَّر كبيانات في الذاكرة
/// — لا كتابة ملف مؤقت على القرص).
class SharePlusBackupShareService implements BackupShareService {
  @override
  Future<ShareOutcome> shareTextFile({
    required String filename,
    required String content,
    required String mimeType,
  }) async {
    try {
      final result = await Share.shareXFiles([
        XFile.fromData(
          utf8.encode(content),
          name: filename,
          mimeType: mimeType,
        ),
      ]);
      return switch (result.status) {
        ShareResultStatus.success => ShareOutcome.shared,
        ShareResultStatus.dismissed => ShareOutcome.dismissed,
        ShareResultStatus.unavailable => ShareOutcome.unavailable,
      };
    } catch (_) {
      return ShareOutcome.unavailable;
    }
  }
}
