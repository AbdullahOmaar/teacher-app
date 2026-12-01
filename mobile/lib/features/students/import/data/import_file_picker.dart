import 'package:file_picker/file_picker.dart';

/// ملف مختار للاستيراد: اسم + بايتات (بلا مسارات — أندرويد لا
/// يمنح مسارًا حقيقيًا دائمًا).
class PickedImportFile {
  const PickedImportFile({required this.name, required this.bytes});

  final String name;
  final List<int> bytes;
}

/// تجريد اختيار ملف استيراد — قابل للاستبدال في الاختبارات
/// (مرآة نمط `BackupFilePicker`).
abstract class ImportFilePicker {
  /// اختيار ملف xlsx/csv واحد — null = ألغى المستخدم.
  Future<PickedImportFile?> pickImportFile();
}

/// تنفيذ `file_picker` الحقيقي (withData حتى لا نحتاج إذن مسار).
class FilePickerImportFilePicker implements ImportFilePicker {
  @override
  Future<PickedImportFile?> pickImportFile() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['xlsx', 'csv'],
      withData: true,
    );
    final file = result?.files.single;
    final bytes = file?.bytes;
    if (file == null || bytes == null) return null;
    return PickedImportFile(name: file.name, bytes: bytes);
  }
}
