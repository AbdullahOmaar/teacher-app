import 'package:mister/features/enrol/data/enrol_share_service.dart';

/// وهمية خدمة مشاركة نص الرابط — تسجّل النصوص المشارَكة
/// للفحص في اختبارات F3-T9 (بلا قنوات منصة).
class FakeEnrolShareService implements EnrolShareService {
  final List<String> shared = [];

  @override
  Future<bool> shareText(String text) async {
    shared.add(text);
    return true;
  }
}
