import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/finance/domain/invoice_list_logic.dart';
import 'package:mister/features/finance/domain/models/payment.dart';
import 'package:mister/features/finance/domain/payment_input.dart';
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
    this.query = '',
    this.statusFilter = InvoiceStatusFilter.all,
    this.monthFilter,
    this.page = 1,
    this.selectMode = false,
    this.selected = const {},
    this.bulkSummary,
    this.overdueExpanded = false,
    this.now,
  });

  final bool loading;

  /// المالية محجوبة عن المساعد — الواجهة تعرض بطاقة «للمالك فقط».
  final bool isOwner;
  final AppError? error;
  final List<PendingProofItem> pendingProofs;
  final List<InvoiceListItem> invoices;

  // مطابقة قائمة الويب (2026-12-10): بحث/فلاتر/دفع جماعي/ترقيم.
  final String query;
  final InvoiceStatusFilter statusFilter;

  /// null = الافتراضي (الشهر الجاري إن وُجد وإلا الكل).
  final String? monthFilter;
  final int page;
  final bool selectMode;
  final Set<String> selected;
  final BulkPaySummary? bulkSummary;
  final bool overdueExpanded;

  /// ساعة محقونة (nowProvider) — لقطات ذهبية مثبّتة.
  final DateTime? now;

  String get currentMonth {
    final n = now ?? DateTime.now();
    return '${n.year}-${n.month.toString().padLeft(2, '0')}';
  }

  List<String> get months => invoiceMonthOptions(invoices);
  String get resolvedMonth => resolveInvoiceMonthFilter(
      monthFilter, months, '$currentMonth-01',);
  bool get showMonthFilter => months.length > 1;

  List<InvoiceListItem> filteredWith(
          String Function(String periodMonth) periodLabelOf,) =>
      filterInvoiceList(
        invoices,
        query: query,
        status: statusFilter,
        month: resolvedMonth,
        periodLabelOf: periodLabelOf,
      );

  List<InvoiceListItem> get filtered => filteredWith((p) => p);

  int get totalPages => filtered.isEmpty ? 1 : (filtered.length + 24) ~/ 25;
  int get safePage => page.clamp(1, totalPages);

  List<InvoiceListItem> get paged =>
      filtered.skip((safePage - 1) * 25).take(25).toList();

  List<({String period, List<InvoiceListItem> rows})> get sections {
    final result = <({String period, List<InvoiceListItem> rows})>[];
    for (final item in paged) {
      final period = item.periodMonth.substring(0, 7);
      if (result.isEmpty || result.last.period != period) {
        result.add((period: period, rows: [item]));
      } else {
        result.last.rows.add(item);
      }
    }
    return result;
  }

  List<InvoiceListItem> get selectedItems =>
      invoices.where((i) => selected.contains(i.invoiceId)).toList();

  double get selectedTotal =>
      selectedItems.fold(0.0, (sum, i) => sum + i.balance);

  ({UnpaidStudentSummary overdue, UnpaidStudentSummary currentDue})
      get unpaid => summarizeUnpaidByStudent(invoices, currentMonth);

  InvoicesState copyWith({
    bool? loading,
    bool? isOwner,
    AppError? error,
    bool clearError = false,
    List<PendingProofItem>? pendingProofs,
    List<InvoiceListItem>? invoices,
    String? query,
    InvoiceStatusFilter? statusFilter,
    String? monthFilter,
    bool clearMonthFilter = false,
    int? page,
    bool? selectMode,
    Set<String>? selected,
    BulkPaySummary? bulkSummary,
    bool clearBulkSummary = false,
    bool? overdueExpanded,
    DateTime? now,
  }) =>
      InvoicesState(
        loading: loading ?? this.loading,
        isOwner: isOwner ?? this.isOwner,
        error: clearError ? null : (error ?? this.error),
        pendingProofs: pendingProofs ?? this.pendingProofs,
        invoices: invoices ?? this.invoices,
        query: query ?? this.query,
        statusFilter: statusFilter ?? this.statusFilter,
        monthFilter:
            clearMonthFilter ? null : (monthFilter ?? this.monthFilter),
        page: page ?? this.page,
        selectMode: selectMode ?? this.selectMode,
        selected: selected ?? this.selected,
        bulkSummary:
            clearBulkSummary ? null : (bulkSummary ?? this.bulkSummary),
        overdueExpanded: overdueExpanded ?? this.overdueExpanded,
        now: now ?? this.now,
      );
}

class InvoicesViewModel extends Notifier<InvoicesState> {
  @override
  InvoicesState build() {
    Future.microtask(load);
    return const InvoicesState();
  }

  Future<void> load() async {
    state = state.copyWith(
        loading: true, clearError: true, now: ref.read(nowProvider)(),);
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

  void setQuery(String query) => state = state.copyWith(query: query, page: 1);

  void setStatusFilter(InvoiceStatusFilter filter) =>
      state = state.copyWith(statusFilter: filter, page: 1);

  void setMonthFilter(String month) =>
      state = state.copyWith(monthFilter: month, page: 1);

  void setPage(int page) => state = state.copyWith(page: page);

  void toggleSelectMode() {
    state = state.copyWith(
      selectMode: !state.selectMode,
      selected: state.selectMode ? const {} : state.selected,
    );
  }

  void toggleSelected(InvoiceListItem item) {
    if (!(item.balance > 0)) return;
    final next = {...state.selected};
    if (!next.remove(item.invoiceId)) next.add(item.invoiceId);
    state = state.copyWith(selected: next);
  }

  void selectAllVisible() {
    state = state.copyWith(
      selected: addVisiblePayableToSelection(state.selected, state.filtered),
    );
  }

  void clearSelection() => state = state.copyWith(selected: const {});

  void toggleOverdue() =>
      state = state.copyWith(overdueExpanded: !state.overdueExpanded);

  void dismissBulkSummary() => state = state.copyWith(clearBulkSummary: true);

  /// دفع جماعي — تسلسلي بقراءة حية للمتبقي لكل فاتورة (مرآة الويب).
  Future<BulkPaySummary> runBulk({
    required PaymentMethod method,
    required String paidOn,
  }) async {
    final teacherId = await ref.read(currentTeacherIdProvider.future);
    final repo = ref.read(invoicesRepositoryProvider);
    final result = await runBulkPayments(
      state.selectedItems.map((i) => i.invoiceId).toList(),
      fetchBalance: (invoiceId) async {
        final detail = await repo.get(teacherId, invoiceId);
        return detail?.balance;
      },
      pay: (invoiceId, amount) async {
        final payment = await repo.createPayment(
          teacherId,
          invoiceId,
          PaymentInput(
            amount: amount,
            method: method,
            paidOn: paidOn,
            idempotencyKey: newIdempotencyKey(),
          ),
        );
        return payment.receiptNo;
      },
      reasonKeyOf: (error) =>
          error is AppError ? error.arbKey : 'common_unexpected_error',
    );
    state = state.copyWith(
      bulkSummary: result,
      selectMode: false,
      selected: const {},
    );
    await load();
    return result;
  }
}

final invoicesViewModelProvider =
    NotifierProvider<InvoicesViewModel, InvoicesState>(InvoicesViewModel.new);
