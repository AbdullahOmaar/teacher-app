// تنفيذ وهمي لـ ProofExtractService — لوضع تطوير الواجهة
// (USE_FAKE_DATA) فقط. الافتراضي هو الحالة الحية الصادقة اليوم:
// الدالة غير منشورة على المنصة ⇒ `ExtractUnavailable` مصممة.
// النتيجة قابلة للضبط من الاختبارات لعرض الحالات الأربع كلها.
import 'package:mister/features/finance/data/proof_extract_service.dart';
import 'package:mister/features/finance/domain/models/receipt_extraction.dart';

class FakeProofExtractService implements ProofExtractService {
  FakeProofExtractService([this.result = const ExtractUnavailable()]);

  /// النتيجة الثابتة التي ترجع لكل طلب في الوضع الوهمي.
  ExtractRequestResult result;

  @override
  Future<ExtractRequestResult> extract(String proofId) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    return result;
  }
}
