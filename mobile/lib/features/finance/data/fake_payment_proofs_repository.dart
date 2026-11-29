// تنفيذ وهمي لـ PaymentProofsRepository — لوضع تطوير الواجهة
// (USE_FAKE_DATA) فقط.
import 'package:mister/features/finance/data/payment_proofs_repository.dart';
import 'package:mister/features/finance/domain/models/payment_proof.dart';

class FakePaymentProofsRepository implements PaymentProofsRepository {
  FakePaymentProofsRepository() {
    _items = [
      PendingProofItem(
        id: 'proof-fake-1',
        teacherId: 't-1',
        guardianId: 'gu-1',
        studentId: 'st-1',
        invoiceId: 'inv-fake-1',
        amount: 300,
        method: 'vodafone_cash',
        storagePath: 'proofs/fake-1.jpg',
        status: PaymentProofStatus.pending,
        rejectionReason: null,
        reviewedBy: null,
        reviewedAt: null,
        paymentId: null,
        uploadedAt: DateTime.utc(2026, 11, 10),
        createdAt: DateTime.utc(2026, 11, 10),
        updatedAt: DateTime.utc(2026, 11, 10),
        studentName: 'طالب تجريبي',
        studentCode: 'T-001',
      ),
    ];
  }

  late final List<PendingProofItem> _items;

  Future<void> _delay() =>
      Future<void>.delayed(const Duration(milliseconds: 250));

  @override
  Future<List<PendingProofItem>> pending(String teacherId) async {
    await _delay();
    return List.of(_items);
  }

  @override
  Future<String> imageUrl(String storagePath) async {
    await _delay();
    return 'https://example.invalid/$storagePath';
  }

  @override
  Future<ApprovedProofResult> approve(
      String teacherId, String reviewerId, PaymentProof proof,
      ApproveProofInput input,) async {
    await _delay();
    _items.removeWhere((p) => p.id == proof.id);
    return const ApprovedProofResult(
      paymentId: 'pay-fake-approved',
      receiptNo: '2026-0004',
    );
  }

  @override
  Future<void> reject(
      String teacherId, String reviewerId, String proofId,
      {String? reason,}) async {
    await _delay();
    _items.removeWhere((p) => p.id == proofId);
  }
}
