// واجهة إثباتات الدفع — عقود F2-T1 v2.0 (§8-1). تنفذها
// PaymentProofsRepositoryImpl (Supabase) و FakePaymentProofsRepository.
// الاعتماد ملحمة (saga): حجز ← دفعة حقيقية ← ربط؛ والتعويض عكس الدفعة.
import 'package:mister/features/finance/domain/models/payment_proof.dart';

class ApprovedProofResult {
  const ApprovedProofResult({
    required this.paymentId,
    required this.receiptNo,
  });

  final String paymentId;
  final String receiptNo;
}

abstract class PaymentProofsRepository {
  /// المعلّقة المكتملة الرفع فقط (uploaded_at != null)، الأقدم أولًا.
  Future<List<PendingProofItem>> pending(String teacherId);

  /// رابط موقّع قصير (600 ثانية) لعرض صورة الإثبات (bucket خاص).
  Future<String> imageUrl(String storagePath);

  /// اعتماد إثبات: حجز (claim) ← دفعة حقيقية عبر InvoicesRepository ←
  /// ربط payment_id + status=approved. أي فشل بعد إنشاء الدفعة
  /// يُعوَّض بعكسها. يعيد معرّف الدفعة ورقم إيصالها.
  Future<ApprovedProofResult> approve(
      String teacherId, String reviewerId, PaymentProof proof,
      ApproveProofInput input,);

  /// رفض إثبات: تحديث مشروط واحد — سبب الرفض اختياري ويصل لولي الأمر
  /// في البوابة.
  Future<void> reject(
      String teacherId, String reviewerId, String proofId,
      {String? reason,});
}
