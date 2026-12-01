// اختيار صورة الشعار من الجهاز — F3-T15 (§9-12). عزل `image_picker`
// خلف واجهة ضيقة (نمط `BackupFilePicker` القائم) حتى تُختبَر
// الواجهة بوهمي، ولا تعرف الـView/ViewModel مكتبة المنصة.
import 'package:image_picker/image_picker.dart';

/// صورة مختارة جاهزة للرفع: البايتات + نوع المحتوى كما رجعا من الجهاز.
class PickedLogoImage {
  const PickedLogoImage({required this.bytes, required this.contentType});

  final List<int> bytes;
  final String? contentType;
}

abstract interface class LogoImagePicker {
  /// يفتح منتقي صور الجهاز — null عند إلغاء المستخدم.
  Future<PickedLogoImage?> pick();
}

class DeviceLogoImagePicker implements LogoImagePicker {
  DeviceLogoImagePicker([ImagePicker? picker])
      : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<PickedLogoImage?> pick() async {
    final file = await _picker.pickImage(source: ImageSource.gallery);
    if (file == null) return null;
    return PickedLogoImage(
      bytes: await file.readAsBytes(),
      // نوع المحتوى من المنصة، ويسقط لامتداد اسم الملف عند غيابه
      // (بعض المنصات لا ترجع mimeType) — والتحقق النهائي في الريبو.
      contentType: file.mimeType ?? _mimeFromName(file.name),
    );
  }

  static String? _mimeFromName(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
      return 'image/jpeg';
    }
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    return null;
  }
}

/// وهمي للاختبارات: يعيد صورة مضبوطة مسبقًا (أو null = إلغاء).
class FakeLogoImagePicker implements LogoImagePicker {
  FakeLogoImagePicker([this.result]);

  PickedLogoImage? result;
  int calls = 0;

  @override
  Future<PickedLogoImage?> pick() async {
    calls++;
    return result;
  }
}
