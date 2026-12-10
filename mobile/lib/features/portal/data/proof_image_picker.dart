// اختيار لقطة إثبات الدفع من الجهاز — مزامنة الويب (PortalPage:
// ‏accept="image/jpeg,image/png,image/webp" + prepareProofImage في
// ‏portal/api.ts: الأكبر من 2MB يُعاد مقاسه لأقصى بُعد 1600px ويُصدَّر
// ‏JPEG بجودة 0.85 حتى يحترم حد الـ bucket ‏5MB). هنا يعزل
// ‏`image_picker` خلف واجهة ضيقة (نمط LogoImagePicker) وتُطلب
// إعادة المقاس/الجودة من المنصة نفسها عند الاختيار — النتيجة
// المرئية واحدة: لقطة ≤1600px بجودة 85 جاهزة للرفع، والتحقق
// النهائي من النوع والحجم في الريبو/الواجهة.
import 'package:image_picker/image_picker.dart';

/// لقطة مختارة جاهزة للإرسال: البايتات + الامتداد + اسم الملف للعرض.
class PickedProofImage {
  const PickedProofImage({
    required this.bytes,
    required this.ext,
    required this.name,
  });

  final List<int> bytes;

  /// 'jpg' | 'png' | 'webp' — كما يقبلها الخادم (p_file_ext).
  final String ext;
  final String name;
}

/// امتداد صورة الإثبات من نوع المحتوى أو اسم الملف — مرآة
/// ‏PROOF_MIME_EXT في الويب؛ null لأي نوع آخر (رسالة نوع غير صالح).
String? proofImageExt({String? mimeType, required String name}) {
  switch (mimeType) {
    case 'image/jpeg':
      return 'jpg';
    case 'image/png':
      return 'png';
    case 'image/webp':
      return 'webp';
  }
  final lower = name.toLowerCase();
  if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'jpg';
  if (lower.endsWith('.png')) return 'png';
  if (lower.endsWith('.webp')) return 'webp';
  return null;
}

abstract interface class ProofImagePicker {
  /// يفتح منتقي صور الجهاز — null عند إلغاء المستخدم.
  /// يرمي [FormatException] عند نوع صورة غير مقبول (غير JPG/PNG/WebP).
  Future<PickedProofImage?> pick();
}

class DeviceProofImagePicker implements ProofImagePicker {
  DeviceProofImagePicker([ImagePicker? picker])
      : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<PickedProofImage?> pick() async {
    final file = await _picker.pickImage(
      source: ImageSource.gallery,
      // مرآة prepareProofImage: أقصى بُعد 1600px وجودة JPEG ‏0.85.
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 85,
    );
    if (file == null) return null;
    final ext = proofImageExt(mimeType: file.mimeType, name: file.name);
    if (ext == null) throw const FormatException('invalid proof image type');
    return PickedProofImage(
      bytes: await file.readAsBytes(),
      ext: ext,
      name: file.name,
    );
  }
}

/// وهمي للاختبارات: يعيد لقطة مضبوطة مسبقًا (أو null = إلغاء).
class FakeProofImagePicker implements ProofImagePicker {
  FakeProofImagePicker([this.result]);

  PickedProofImage? result;
  int calls = 0;

  @override
  Future<PickedProofImage?> pick() async {
    calls++;
    return result;
  }
}
