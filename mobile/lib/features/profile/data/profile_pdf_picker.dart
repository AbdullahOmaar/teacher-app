// اختيار ملف PDF كتاب/درس من الجهاز — مزامنة 2026-12-10 (0105/0113).
// عزل `file_picker` خلف واجهة ضيقة (نمط BackupFilePicker القائم)
// حتى تُختبَر الواجهة بوهمي، ولا تعرف الـView/ViewModel مكتبة المنصة.
import 'package:file_picker/file_picker.dart';

/// ملف PDF مختار جاهز للرفع: البايتات + الاسم + نوع المحتوى.
class PickedPdfFile {
  const PickedPdfFile({
    required this.bytes,
    required this.name,
    required this.contentType,
  });

  final List<int> bytes;
  final String name;
  final String? contentType;
}

abstract interface class ProfilePdfPicker {
  /// يفتح منتقي ملفات الجهاز (PDF) — null عند إلغاء المستخدم.
  Future<PickedPdfFile?> pick();
}

class DeviceProfilePdfPicker implements ProfilePdfPicker {
  @override
  Future<PickedPdfFile?> pick() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
      withData: true,
    );
    final file = result?.files.single;
    final bytes = file?.bytes;
    if (file == null || bytes == null) return null;
    return PickedPdfFile(
      bytes: bytes,
      name: file.name,
      contentType: 'application/pdf',
    );
  }
}

/// وهمي للاختبارات: يعيد ملفًا مضبوطًا مسبقًا (أو null = إلغاء).
class FakeProfilePdfPicker implements ProfilePdfPicker {
  FakeProfilePdfPicker([this.result]);

  PickedPdfFile? result;
  int calls = 0;

  @override
  Future<PickedPdfFile?> pick() async {
    calls++;
    return result;
  }
}
