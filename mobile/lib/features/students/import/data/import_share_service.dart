import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

/// نتيجة مشاركة ملف قالب — مرآة `ShareOutcome` في النسخ الاحتياطي.
enum ImportShareOutcome { shared, dismissed, unavailable }

/// مشاركة ملف بايتات (قالب xlsx/csv) عبر ورقة المشاركة الأصلية —
/// بديل التنزيل المباشر في المتصفح. قابلة للحقن في الفيوموديل
/// حتى تُختبَر بلا قنوات منصة (مرآة `BackupShareService`).
abstract class ImportShareService {
  Future<ImportShareOutcome> shareBytesFile({
    required String filename,
    required Uint8List bytes,
    required String mimeType,
  });
}

/// التنفيذ الحقيقي عبر `share_plus` (البيانات في الذاكرة — لا
/// كتابة ملف مؤقت على القرص).
class SharePlusImportShareService implements ImportShareService {
  @override
  Future<ImportShareOutcome> shareBytesFile({
    required String filename,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    try {
      final result = await Share.shareXFiles([
        XFile.fromData(bytes, name: filename, mimeType: mimeType),
      ]);
      return switch (result.status) {
        ShareResultStatus.success => ImportShareOutcome.shared,
        ShareResultStatus.dismissed => ImportShareOutcome.dismissed,
        ShareResultStatus.unavailable => ImportShareOutcome.unavailable,
      };
    } catch (_) {
      return ImportShareOutcome.unavailable;
    }
  }
}
