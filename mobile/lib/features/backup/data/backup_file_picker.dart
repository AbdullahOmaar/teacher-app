import 'dart:convert';

import 'package:file_picker/file_picker.dart';

/// تجريد اختيار ملف نسخة — قابل للاستبدال في الاختبارات.
/// يقرأ نص الملف مباشرة (الملفات قد تكون كبيرة؛ `withData` حتى لا
/// نحتاج إذن قراءة مسار على أندرويد).
abstract class BackupFilePicker {
  /// اختيار ملف JSON واحد من الجهاز — null = ألغى المستخدم.
  Future<String?> pickJsonText();
}

/// تنفيذ `file_picker` الحقيقي.
class FilePickerBackupFilePicker implements BackupFilePicker {
  @override
  Future<String?> pickJsonText() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['json'],
      withData: true,
    );
    final bytes = result?.files.single.bytes;
    if (bytes == null) return null;
    return utf8.decode(bytes, allowMalformed: true);
  }
}
