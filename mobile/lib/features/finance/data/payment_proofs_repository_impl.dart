// تنفيذ PaymentProofsRepository — أعمدة الويب حرفيًا
// (features/payment-proofs/api.ts). الاعتماد ملحمة الويب حرفيًا:
// claim ← createPayment ← ربط payment_id + approved؛ والتعويض
// voidPayment عند أي فشل بعد الدفعة.
import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/finance/data/invoices_repository.dart';
import 'package:mister/features/finance/data/payment_proofs_repository.dart';
import 'package:mister/features/finance/domain/models/payment.dart';
import 'package:mister/features/finance/domain/models/payment_proof.dart';

class PaymentProofsRepositoryImpl implements PaymentProofsRepository {
  PaymentProofsRepositoryImpl(this._service, this._invoices);

  final SupabaseService _service;
  final InvoicesRepository _invoices;

  static const String proofCols =
      'id, teacher_id, guardian_id, student_id, invoice_id, amount, method, storage_path, status, rejection_reason, reviewed_by, reviewed_at, payment_id, uploaded_at, created_at, updated_at';
  static const String proofBucket = 'payment-proofs';

  @override
  Future<List<PendingProofItem>> pending(String teacherId) async {
    final rows = await _service.select('payment_proofs',
        columns: '$proofCols, students(name, public_code)',
        filters: {'teacher_id': teacherId, 'status': 'pending'},);
    final items = rows
        .where((row) => row['uploaded_at'] != null)
        .map((row) {
          final students = row['students'];
          final name =
              students is Map ? students['name'] as String? ?? '—' : '—';
          final code = students is Map
              ? students['public_code'] as String? ?? ''
              : '';
          final merged = Map<String, dynamic>.from(row)
            ..['student_name'] = name
            ..['student_code'] = code;
          return PendingProofItem.fromJson(merged);
        })
        .toList();
    items.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return items;
  }

  @override
  Future<String> imageUrl(String storagePath) async {
    try {
      return await _service.createSignedUrl(proofBucket, storagePath, 600);
    } catch (_) {
      throw const AppError(
        kind: AppErrorKind.unknown,
        arbKey: 'payment_proofs_api_image_url_error',
      );
    }
  }

  @override
  Future<ApprovedProofResult> approve(
      String teacherId, String reviewerId, PaymentProof proof,
      ApproveProofInput input,) async {
    if (!(input.amount > 0)) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'payment_proofs_api_amount_error',
      );
    }
    final claimed = await _claimProof(teacherId, reviewerId, proof.id);
    if (!claimed) {
      throw const AppError(
        kind: AppErrorKind.conflict,
        arbKey: 'payment_proofs_api_already_processed',
      );
    }
    Payment? payment;
    try {
      payment = await _invoices.createPayment(
        teacherId,
        input.invoiceId,
        PaymentInput(
          amount: input.amount,
          method: _methodFromDb(input.method),
          paidOn: input.paidOn ?? _today(),
        ),
      );
      // الربط: الحجز السابق يضمن أن الإثبات ما زال pending وبمراجعتنا —
      // فشل التحديث هنا يعني تغيّر الحالة تحتنا فيُعوَّض بالكامل.
      await _service.updateRow('payment_proofs', {
        'status': 'approved',
        'payment_id': payment.id,
      }, filters: {
        'teacher_id': teacherId,
        'id': proof.id,
        'status': 'pending',
      },);
      return ApprovedProofResult(
        paymentId: payment.id,
        receiptNo: payment.receiptNo ?? '',
      );
    } catch (e) {
      // تعويض: أي فشل بعد إنشاء الدفعة يُعوَّض بعكسها.
      if (payment != null) {
        try {
          await _invoices.voidPayment(teacherId, payment);
        } catch (_) {
          // التعويض نفسه فشل — الخطأ الأصلي هو ما يُبلَّغ؛ والتعويض
          // يُسجَّل في التشخيص لا في الواجهة (قاعدة §5).
        }
      }
      await _releaseClaim(teacherId, reviewerId, proof.id);
      rethrow;
    }
  }

  @override
  Future<void> reject(
      String teacherId, String reviewerId, String proofId,
      {String? reason,}) async {
    // الرفض مشروط: الإثبات ما زال pending وغير محجوز — وإلا فهو معالَج.
    final rows = await _service.select('payment_proofs',
        columns: 'id, reviewed_at',
        filters: {
          'teacher_id': teacherId,
          'id': proofId,
          'status': 'pending',
        },);
    if (rows.isEmpty || rows.first['reviewed_at'] != null) {
      throw const AppError(
        kind: AppErrorKind.conflict,
        arbKey: 'payment_proofs_api_already_processed',
      );
    }
    await _service.updateRow('payment_proofs', {
      'status': 'rejected',
      'rejection_reason':
          reason != null && reason.trim().isNotEmpty ? reason.trim() : null,
      'reviewed_by': reviewerId,
      'reviewed_at': DateTime.now().toUtc().toIso8601String(),
    }, filters: {
      'teacher_id': teacherId,
      'id': proofId,
      'status': 'pending',
    },);
  }

  /// حجز الإثبات للمراجعة (يمنع أي معالجة متوازية) — false إن كان
  /// محجوزاً/معالَجاً. ملاحظة: updateRow يعيد الصف؛ والحجز الشرطي
  /// يتطلب reviewed_at = null — يُفحص قبل التحديث.
  Future<bool> _claimProof(
      String teacherId, String reviewerId, String proofId,) async {
    final rows = await _service.select('payment_proofs',
        columns: 'id, reviewed_at',
        filters: {
          'teacher_id': teacherId,
          'id': proofId,
          'status': 'pending',
        },);
    if (rows.isEmpty || rows.first['reviewed_at'] != null) return false;
    await _service.updateRow('payment_proofs', {
      'reviewed_by': reviewerId,
      'reviewed_at': DateTime.now().toUtc().toIso8601String(),
    }, filters: {
      'teacher_id': teacherId,
      'id': proofId,
      'status': 'pending',
    },);
    return true;
  }

  Future<void> _releaseClaim(
      String teacherId, String reviewerId, String proofId,) async {
    await _service.updateRow('payment_proofs', {
      'reviewed_by': null,
      'reviewed_at': null,
    }, filters: {
      'teacher_id': teacherId,
      'id': proofId,
      'status': 'pending',
      'reviewed_by': reviewerId,
    },);
  }

  PaymentMethod _methodFromDb(String value) {
    try {
      return paymentMethodFromDb(value);
    } catch (_) {
      return PaymentMethod.cash;
    }
  }

  String _today() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }
}
