import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/finance/domain/models/invoice.dart';
import 'package:mister/features/finance/domain/models/payment_proof.dart';

/// حالة شاشة الفواتير — F3-T15 (§9-12): قسم مراجعة الإثباتات فوق
/// القائمة (موضع الويب حرفيًا: `ProofsReviewSection` داخل صفحة
/// الفواتير)، والمالية للمالك فقط (RLS + واجهة — مرآة الويب).
class InvoicesState {
  const InvoicesState({
    this.loading = true,
    this.isOwner = false,
    this.error,
    this.pendingProofs = const [],
    this.invoices = const [],
  });

  final bool loading;

  /// المالية محجوبة عن المساعد — الواجهة تعرض بطاقة «للمالك فقط».
  final bool isOwner;
  final AppError? error;
  final List<PendingProofItem> pendingProofs;
  final List<InvoiceListItem> invoices;

  InvoicesState copyWith({
    bool? loading,
    bool? isOwner,
    AppError? error,
    bool clearError = false,
    List<PendingProofItem>? pendingProofs,
    List<InvoiceListItem>? invoices,
  }) =>
      InvoicesState(
        loading: loading ?? this.loading,
        isOwner: isOwner ?? this.isOwner,
        error: clearError ? null : (error ?? this.error),
        pendingProofs: pendingProofs ?? this.pendingProofs,
        invoices: invoices ?? this.invoices,
      );
}

class InvoicesViewModel extends Notifier<InvoicesState> {
  @override
  InvoicesState build() {
    Future.microtask(load);
    return const InvoicesState();
  }

  Future<void> load() async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final workspace =
          await ref.read(teacherRepositoryProvider).currentWorkspace();
      final uid = ref.read(authGatewayProvider).currentUserId;
      final isOwner = uid != null && workspace.ownerUserId == uid;
      if (!isOwner) {
        state = state.copyWith(loading: false, isOwner: false);
        return;
      }
      final proofs =
          await ref.read(paymentProofsRepositoryProvider).pending(teacherId);
      final invoices =
          await ref.read(invoicesRepositoryProvider).list(teacherId);
      state = state.copyWith(
        loading: false,
        isOwner: true,
        pendingProofs: proofs,
        invoices: invoices,
      );
    } on AppError catch (e) {
      state = state.copyWith(loading: false, error: e);
    } catch (_) {
      state = state.copyWith(loading: false, error: AppError.unknown());
    }
  }

  /// بعد اعتماد/رفض إثبات: تحديث القائمتين (الدفعة الجديدة تظهر في
  /// تفاصيل فاتورتها، والإثبات يغادر الطابور).
  Future<void> refreshAfterReview() => load();
}

final invoicesViewModelProvider =
    NotifierProvider<InvoicesViewModel, InvoicesState>(InvoicesViewModel.new);
