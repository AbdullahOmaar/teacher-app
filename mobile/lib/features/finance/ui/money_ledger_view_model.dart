import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/finance/domain/models/money.dart';
import 'package:mister/features/finance/domain/money_calc.dart';
import 'package:mister/features/finance/ui/money_shared.dart';
import 'package:mister/features/students/domain/models/student.dart';

enum MoneyLedgerTab { purchases, sales, suppliers }

/// حالة دفتر السنتر `/money/ledger` — مشتريات/مبيعات/موردون كما
/// الويب، وبوابة مالك قبل أي قراءة مالية.
class MoneyLedgerState {
  const MoneyLedgerState({
    this.loading = true,
    this.isOwner = false,
    this.error,
    this.teacherId = '',
    this.today = '',
    this.currentMonth = '',
    this.tab = MoneyLedgerTab.purchases,
    this.purchases = const [],
    this.sales = const [],
    this.suppliers = const [],
    this.payables = const [],
    this.finance = const [],
    this.students = const [],
    this.expandedPurchases = const {},
    this.expandedSales = const {},
    this.purchaseDetails = const {},
    this.saleLines = const {},
    this.detailLoading = const {},
    this.detailFailed = const {},
  });

  final bool loading;
  final bool isOwner;
  final AppError? error;
  final String teacherId;
  final String today;
  final String currentMonth;
  final MoneyLedgerTab tab;
  final List<PurchaseListItem> purchases;
  final List<SaleListItem> sales;
  final List<Supplier> suppliers;
  final List<SupplierPayable> payables;
  final List<MonthlyCentreFinance> finance;
  final List<Student> students;
  final Set<String> expandedPurchases;
  final Set<String> expandedSales;
  final Map<String, PurchaseDetail> purchaseDetails;
  final Map<String, List<LedgerLineRow>> saleLines;
  final Set<String> detailLoading;
  final Set<String> detailFailed;

  MonthlyCentreFinance? get currentFinance {
    for (final row in finance) {
      if (row.month == currentMonth) return row;
    }
    return null;
  }

  MoneyLedgerState copyWith({
    bool? loading,
    bool? isOwner,
    AppError? error,
    bool clearError = false,
    String? teacherId,
    String? today,
    String? currentMonth,
    MoneyLedgerTab? tab,
    List<PurchaseListItem>? purchases,
    List<SaleListItem>? sales,
    List<Supplier>? suppliers,
    List<SupplierPayable>? payables,
    List<MonthlyCentreFinance>? finance,
    List<Student>? students,
    Set<String>? expandedPurchases,
    Set<String>? expandedSales,
    Map<String, PurchaseDetail>? purchaseDetails,
    Map<String, List<LedgerLineRow>>? saleLines,
    Set<String>? detailLoading,
    Set<String>? detailFailed,
  }) => MoneyLedgerState(
    loading: loading ?? this.loading,
    isOwner: isOwner ?? this.isOwner,
    error: clearError ? null : (error ?? this.error),
    teacherId: teacherId ?? this.teacherId,
    today: today ?? this.today,
    currentMonth: currentMonth ?? this.currentMonth,
    tab: tab ?? this.tab,
    purchases: purchases ?? this.purchases,
    sales: sales ?? this.sales,
    suppliers: suppliers ?? this.suppliers,
    payables: payables ?? this.payables,
    finance: finance ?? this.finance,
    students: students ?? this.students,
    expandedPurchases: expandedPurchases ?? this.expandedPurchases,
    expandedSales: expandedSales ?? this.expandedSales,
    purchaseDetails: purchaseDetails ?? this.purchaseDetails,
    saleLines: saleLines ?? this.saleLines,
    detailLoading: detailLoading ?? this.detailLoading,
    detailFailed: detailFailed ?? this.detailFailed,
  );
}

class MoneyLedgerViewModel extends Notifier<MoneyLedgerState> {
  @override
  MoneyLedgerState build() {
    Future.microtask(load);
    return const MoneyLedgerState();
  }

  Future<void> load() async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final gate = await resolveMoneyGate(ref);
      final today = dateStrOf(ref.read(nowProvider)());
      if (!gate.isOwner) {
        state = state.copyWith(
          loading: false,
          isOwner: false,
          teacherId: gate.teacherId,
          today: today,
          currentMonth: monthStartOf(today),
        );
        return;
      }
      final repo = ref.read(moneyRepositoryProvider);
      final results = await Future.wait<dynamic>([
        repo.purchases(gate.teacherId),
        repo.sales(gate.teacherId),
        repo.suppliers(gate.teacherId),
        repo.supplierPayables(gate.teacherId),
        repo.monthlyCentreFinance(gate.teacherId),
        ref.read(studentsRepositoryProvider).list(gate.teacherId),
      ]);
      state = state.copyWith(
        loading: false,
        isOwner: true,
        teacherId: gate.teacherId,
        today: today,
        currentMonth: monthStartOf(today),
        purchases: results[0] as List<PurchaseListItem>,
        sales: results[1] as List<SaleListItem>,
        suppliers: results[2] as List<Supplier>,
        payables: results[3] as List<SupplierPayable>,
        finance: results[4] as List<MonthlyCentreFinance>,
        students: results[5] as List<Student>,
      );
    } on AppError catch (e) {
      state = state.copyWith(loading: false, error: e);
    } catch (_) {
      state = state.copyWith(loading: false, error: AppError.unknown());
    }
  }

  void selectTab(MoneyLedgerTab tab) => state = state.copyWith(tab: tab);

  Future<void> togglePurchase(String purchaseId) async {
    final expanded = {...state.expandedPurchases};
    if (expanded.contains(purchaseId)) {
      expanded.remove(purchaseId);
      state = state.copyWith(expandedPurchases: expanded);
      return;
    }
    expanded.add(purchaseId);
    state = state.copyWith(expandedPurchases: expanded);
    if (state.purchaseDetails.containsKey(purchaseId)) return;
    await _loadPurchaseDetail(purchaseId);
  }

  Future<void> retryPurchaseDetail(String purchaseId) =>
      _loadPurchaseDetail(purchaseId);

  Future<void> _loadPurchaseDetail(String purchaseId) async {
    state = state.copyWith(
      detailLoading: {...state.detailLoading, purchaseId},
      detailFailed: {...state.detailFailed}..remove(purchaseId),
    );
    try {
      final detail = await ref
          .read(moneyRepositoryProvider)
          .purchaseDetail(purchaseId);
      state = state.copyWith(
        purchaseDetails: {...state.purchaseDetails, purchaseId: detail},
        detailLoading: {...state.detailLoading}..remove(purchaseId),
      );
    } catch (_) {
      state = state.copyWith(
        detailLoading: {...state.detailLoading}..remove(purchaseId),
        detailFailed: {...state.detailFailed, purchaseId},
      );
    }
  }

  Future<void> toggleSale(String saleId) async {
    final expanded = {...state.expandedSales};
    if (expanded.contains(saleId)) {
      expanded.remove(saleId);
      state = state.copyWith(expandedSales: expanded);
      return;
    }
    expanded.add(saleId);
    state = state.copyWith(expandedSales: expanded);
    if (state.saleLines.containsKey(saleId)) return;
    await _loadSaleLines(saleId);
  }

  Future<void> retrySaleLines(String saleId) => _loadSaleLines(saleId);

  Future<void> _loadSaleLines(String saleId) async {
    state = state.copyWith(
      detailLoading: {...state.detailLoading, saleId},
      detailFailed: {...state.detailFailed}..remove(saleId),
    );
    try {
      final lines = await ref.read(moneyRepositoryProvider).saleLines(saleId);
      state = state.copyWith(
        saleLines: {...state.saleLines, saleId: lines},
        detailLoading: {...state.detailLoading}..remove(saleId),
      );
    } catch (_) {
      state = state.copyWith(
        detailLoading: {...state.detailLoading}..remove(saleId),
        detailFailed: {...state.detailFailed, saleId},
      );
    }
  }

  Future<void> deletePurchase(String purchaseId) async {
    await ref
        .read(moneyRepositoryProvider)
        .deletePurchase(state.teacherId, purchaseId);
    await load();
  }

  Future<void> deleteSale(String saleId) async {
    await ref.read(moneyRepositoryProvider).deleteSale(saleId);
    await load();
  }

  Future<void> deleteSupplier(String supplierId) async {
    await ref.read(moneyRepositoryProvider).deleteSupplier(supplierId);
    await load();
  }
}

final moneyLedgerViewModelProvider =
    NotifierProvider<MoneyLedgerViewModel, MoneyLedgerState>(
      MoneyLedgerViewModel.new,
    );
