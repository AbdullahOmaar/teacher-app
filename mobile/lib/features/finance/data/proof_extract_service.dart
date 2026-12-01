// خدمة استخراج إثباتات الدفع — عقود v3.10 §9-12 (G14).
// العقد الحرفي من §9-12: `extract(proofId)` ⇒ نتيجة استخراج عبر دالة
// الحافة `receipt-extract` بهوية المدرس (JWT) — النتيجة تُعرض
// للتأكيد في تدفق المراجعة، لا تُحفظ صامتًا أبدًا.
import 'package:mister/core/data/services.dart';
import 'package:mister/features/finance/domain/models/receipt_extraction.dart';

abstract interface class ProofExtractService {
  /// طلب استخراج واحد لإثبات معلّق. لا يرمي أبدًا: كل المصائر
  /// حالات معلنة في `ExtractRequestResult` (مرآة `extract.ts`).
  Future<ExtractRequestResult> extract(String proofId);
}

/// التنفيذ الحقيقي فوق `SupabaseService.invokeFunction` — خريطة
/// HTTP حرفية من الويب (v3.10): 503 ⇒ unavailable؛ 404 بلا مظروفنا
/// ⇒ unavailable؛ فشل النقل (رمز 0 في الويب) ⇒ unavailable؛
/// 422 ⇒ no_key؛ 2xx بجسم سجل ⇒ ok مصفّى؛ ما عدا ذلك ⇒ failed.
class ProofExtractServiceImpl implements ProofExtractService {
  ProofExtractServiceImpl(this._supabase);

  final SupabaseService _supabase;

  @override
  Future<ExtractRequestResult> extract(String proofId) async {
    final FunctionInvokeResult result;
    try {
      result = await _supabase.invokeFunction(
        'receipt-extract',
        {'proof_id': proofId},
      );
    } catch (_) {
      // فشل النقل وحده يصل هنا (الخدمة لا ترمي على رموز HTTP) —
      // نظير «الرمز 0» في الويب ⇒ unavailable.
      return const ExtractUnavailable();
    }
    final status = result.status;
    if (status >= 200 && status < 300) {
      final data = result.data;
      if (data is! Map) return const ExtractFailed();
      return ExtractOk(
        extraction: sanitizeExtraction(data['extracted']),
        comparison: sanitizeComparison(data['matches_declared']),
      );
    }
    if (status == 503) return const ExtractUnavailable();
    if (status == 404 && !hasOurErrorEnvelope(result.data)) {
      return const ExtractUnavailable();
    }
    if (status == 0) return const ExtractUnavailable();
    if (status == 422) return const ExtractNoKey();
    return const ExtractFailed();
  }
}
