import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/finance/domain/ledger_calc.dart';
import 'package:mister/features/finance/domain/models/money.dart';

/// حالة شاشة دفتر السنتر والخزنة — العقد/الريبو أولًا (نقطة ربط
/// شاشات المال في PR #383): ملخص شهري موحّد، مستحقات موردين بأعمارها،
/// سجل إغلاقات، وتدقيق يوم رباعي. المالية للمالك فقط (RLS + واجهة).
class LedgerAuditState {
  const LedgerAuditState({
    this.loading = true,
    this.isOwner = false,
    this.error,
    this.finance,
    this.payables = const [],
    this.aging = const {},
    this.purchases = const [],
    this.sales = const [],
    this.suppliers = const [],
    this.closings = const [],
    this.audit,
    this.auditRunning = false,
    this.auditFailed = false,
  });

  final bool loading;
  final bool isOwner;
  final AppError? error;
  final MonthlyCentreFinance? finance;
  final List<SupplierPayable> payables;
  final Map<AgingBucket, double> aging;
  final List<PurchaseListItem> purchases;
  final List<SaleListItem> sales;
  final List<Supplier> suppliers;
  final List<DailyClosing> closings;
  final DailyAuditData? audit;
  final bool auditRunning;
  final bool auditFailed;

  double get payablesRemaining =>
      payables.fold<double>(0, (s, p) => s + p.remaining);

  LedgerAuditState copyWith({
    bool? loading,
    bool? isOwner,
    AppError? error,
    bool clearError = false,
    MonthlyCentreFinance? finance,
    List<SupplierPayable>? payables,
    Map<AgingBucket, double>? aging,
    List<PurchaseListItem>? purchases,
    List<SaleListItem>? sales,
    List<Supplier>? suppliers,
    List<DailyClosing>? closings,
    DailyAuditData? audit,
    bool? auditRunning,
    bool? auditFailed,
  }) =>
      LedgerAuditState(
        loading: loading ?? this.loading,
        isOwner: isOwner ?? this.isOwner,
        error: clearError ? null : (error ?? this.error),
        finance: finance ?? this.finance,
        payables: payables ?? this.payables,
        aging: aging ?? this.aging,
        purchases: purchases ?? this.purchases,
        sales: sales ?? this.sales,
        suppliers: suppliers ?? this.suppliers,
        closings: closings ?? this.closings,
        audit: audit ?? this.audit,
        auditRunning: auditRunning ?? this.auditRunning,
        auditFailed: auditFailed ?? this.auditFailed,
      );
}

class LedgerAuditViewModel extends Notifier<LedgerAuditState> {
  @override
  LedgerAuditState build() {
    Future.microtask(load);
    return const LedgerAuditState();
  }

  String _today() {
    final now = ref.read(nowProvider)();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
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
      final repo = ref.read(moneyRepositoryProvider);
      final finance = await repo.monthlyCentreFinance(teacherId);
      final payables = await repo.supplierPayables(teacherId);
      final purchases = await repo.purchases(teacherId);
      final sales = await repo.sales(teacherId);
      final suppliers = await repo.suppliers(teacherId);
      final closings = await repo.closings(teacherId);
      state = state.copyWith(
        loading: false,
        isOwner: true,
        finance: finance.firstOrNull,
        payables: payables,
        aging: summarizePayables(
          [
            for (final p in purchases)
              (purchaseDate: p.purchaseDate, remaining: p.remaining),
          ],
          _today(),
        ),
        purchases: purchases,
        sales: sales,
        suppliers: suppliers,
        closings: closings,
      );
    } on AppError catch (e) {
      state = state.copyWith(loading: false, error: e);
    } catch (_) {
      state = state.copyWith(loading: false, error: AppError.unknown());
    }
  }

  /// تشغيل تدقيق اليوم — قراءة فقط كما الويب (DailyAuditCard).
  Future<void> runAudit() async {
    state = state.copyWith(auditRunning: true, auditFailed: false);
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final audit =
          await ref.read(moneyRepositoryProvider).dailyAudit(teacherId, _today());
      state = state.copyWith(auditRunning: false, audit: audit);
    } catch (_) {
      state = state.copyWith(auditRunning: false, auditFailed: true);
    }
  }
}

final ledgerAuditViewModelProvider =
    NotifierProvider<LedgerAuditViewModel, LedgerAuditState>(
  LedgerAuditViewModel.new,
);
