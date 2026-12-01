import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/finance/domain/models/invoice.dart';
import 'package:mister/features/finance/domain/models/payment_proof.dart';
import 'package:mister/features/finance/domain/models/receipt_extraction.dart';

/// مرحلة الاستخراج في شيت المراجعة — حالات الويب الأربع حرفيًا:
/// الخامل، والجاري، والناجح (قيم تُعبّأ في الحقول)، والإشعار
/// (unavailable/no_key/failed — رسالة صادقة لا خطأ قاتل).
sealed class ExtractPhase {
  const ExtractPhase();
}

class ExtractIdle extends ExtractPhase {
  const ExtractIdle();
}

class ExtractRunning extends ExtractPhase {
  const ExtractRunning();
}

class ExtractDone extends ExtractPhase {
  const ExtractDone(this.result);
  final ExtractOk result;
}

class ExtractNotice extends ExtractPhase {
  const ExtractNotice(this.arbKey);
  final String arbKey;
}

/// حالة شيت مراجعة إثبات واحد — قيم الحقول (المبلغ/الطريقة/السبب)
/// حالة View كما في بقية الشاشات؛ والفيوموديل يملك التحميل
/// والاستخراج والاعتماد/الرفض.
class ProofReviewState {
  const ProofReviewState({
    this.loading = true,
    this.imageUrl,
    this.imageFailed = false,
    this.dueInvoices = const [],
    this.extractPhase = const ExtractIdle(),
    this.busy = false,
    this.errorKey,
    this.approvedReceiptNo,
    this.rejected = false,
  });

  final bool loading;
  final String? imageUrl;
  final bool imageFailed;
  final List<InvoiceListItem> dueInvoices;
  final ExtractPhase extractPhase;
  final bool busy;

  /// مفتاح ARB لخطأ الاعتماد/الرفض — يُعرض inline في الشيت.
  final String? errorKey;

  /// رقم إيصال الدفعة المسجلة عند نجاح الاعتماد (إشارة إغلاق).
  final String? approvedReceiptNo;
  final bool rejected;

  ProofReviewState copyWith({
    bool? loading,
    String? imageUrl,
    bool? imageFailed,
    List<InvoiceListItem>? dueInvoices,
    ExtractPhase? extractPhase,
    bool? busy,
    String? errorKey,
    bool clearError = false,
    String? approvedReceiptNo,
    bool? rejected,
  }) =>
      ProofReviewState(
        loading: loading ?? this.loading,
        imageUrl: imageUrl ?? this.imageUrl,
        imageFailed: imageFailed ?? this.imageFailed,
        dueInvoices: dueInvoices ?? this.dueInvoices,
        extractPhase: extractPhase ?? this.extractPhase,
        busy: busy ?? this.busy,
        errorKey: clearError ? null : (errorKey ?? this.errorKey),
        approvedReceiptNo: approvedReceiptNo ?? this.approvedReceiptNo,
        rejected: rejected ?? this.rejected,
      );
}

class ProofReviewViewModel extends AutoDisposeNotifier<ProofReviewState> {
  @override
  ProofReviewState build() => const ProofReviewState();

  Future<void> init(PendingProofItem proof) async {
    state = state.copyWith(loading: true, clearError: true);
    String? imageUrl;
    var imageFailed = false;
    try {
      imageUrl =
          await ref.read(paymentProofsRepositoryProvider).imageUrl(
                proof.storagePath,
              );
    } catch (_) {
      // فشل تجهيز رابط الصورة لا يكسر المراجعة — تلميح مصمم في الشيت.
      imageFailed = true;
    }
    var due = const <InvoiceListItem>[];
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      if (proof.studentId != null) {
        final all = await ref
            .read(invoicesRepositoryProvider)
            .listForStudent(teacherId, proof.studentId!);
        // فواتير مستحقة فقط (رصيد > 0 من الـview) — مرآة الويب.
        due = all.where((i) => i.balance > 0).toList();
      }
    } on AppError catch (e) {
      state = state.copyWith(
        loading: false,
        imageUrl: imageUrl,
        imageFailed: imageFailed,
        errorKey: e.arbKey,
      );
      return;
    } catch (_) {
      state = state.copyWith(
        loading: false,
        imageUrl: imageUrl,
        imageFailed: imageFailed,
        errorKey: AppError.unknown().arbKey,
      );
      return;
    }
    state = state.copyWith(
      loading: false,
      imageUrl: imageUrl,
      imageFailed: imageFailed,
      dueInvoices: due,
    );
  }

  /// الاستخراج: النتيجة تُعرض للتأكيد — لا حفظ صامت أبدًا. الحالات
  /// غير الناجحة إشعارات بمفاتيح ARB (لا أخطاء قاتلة).
  Future<void> runExtract(String proofId) async {
    state = state.copyWith(extractPhase: const ExtractRunning());
    final result = await ref.read(proofExtractServiceProvider).extract(proofId);
    state = state.copyWith(
      extractPhase: switch (result) {
        ExtractOk ok => ExtractDone(ok),
        ExtractUnavailable() =>
          const ExtractNotice('payment_proofs_extract_unavailable'),
        ExtractNoKey() => const ExtractNotice('payment_proofs_extract_no_key'),
        ExtractFailed() =>
          const ExtractNotice('payment_proofs_extract_failed'),
      },
    );
  }

  Future<void> approve(PaymentProof proof, ApproveProofInput input) async {
    state = state.copyWith(busy: true, clearError: true);
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final reviewerId = ref.read(authGatewayProvider).currentUserId ?? '';
      final result = await ref.read(paymentProofsRepositoryProvider).approve(
            teacherId,
            reviewerId,
            proof,
            input,
          );
      state = state.copyWith(
        busy: false,
        approvedReceiptNo: result.receiptNo,
      );
    } on AppError catch (e) {
      state = state.copyWith(busy: false, errorKey: e.arbKey);
    } catch (_) {
      state = state.copyWith(
        busy: false,
        errorKey: AppError.unknown().arbKey,
      );
    }
  }

  Future<void> reject(PaymentProof proof, {String? reason}) async {
    state = state.copyWith(busy: true, clearError: true);
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final reviewerId = ref.read(authGatewayProvider).currentUserId ?? '';
      await ref.read(paymentProofsRepositoryProvider).reject(
            teacherId,
            reviewerId,
            proof.id,
            reason: reason,
          );
      state = state.copyWith(busy: false, rejected: true);
    } on AppError catch (e) {
      state = state.copyWith(busy: false, errorKey: e.arbKey);
    } catch (_) {
      state = state.copyWith(
        busy: false,
        errorKey: AppError.unknown().arbKey,
      );
    }
  }
}

final proofReviewViewModelProvider =
    AutoDisposeNotifierProvider<ProofReviewViewModel, ProofReviewState>(
  ProofReviewViewModel.new,
);
