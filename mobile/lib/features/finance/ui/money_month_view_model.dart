import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/finance/data/money_repository.dart';
import 'package:mister/features/finance/domain/models/money.dart';
import 'package:mister/features/finance/domain/money_calc.dart';
import 'package:mister/features/finance/ui/money_shared.dart';

enum MoneyMonthTab { profits, expenses }

/// حالة مال الشهر `/money/month` — أرباح/مصروفات كما الويب،
/// وبوابة مالك قبل أي قراءة مالية.
class MoneyMonthState {
  const MoneyMonthState({
    this.loading = true,
    this.isOwner = false,
    this.error,
    this.teacherId = '',
    this.currentMonth = '',
    this.selectedMonth = '',
    this.today = '',
    this.tab = MoneyMonthTab.profits,
    this.profits = const [],
    this.centerSharePercent = 0,
    this.expenses = const [],
    this.recurring = const [],
    this.applying = false,
  });

  final bool loading;
  final bool isOwner;
  final AppError? error;
  final String teacherId;
  final String currentMonth;
  final String selectedMonth;
  final String today;
  final MoneyMonthTab tab;
  final List<MonthlyProfit> profits;
  final double centerSharePercent;
  final List<Expense> expenses;
  final List<RecurringExpense> recurring;
  final bool applying;

  MonthlyProfit get summary => summaryOf(profits, selectedMonth);
  List<MonthlyProfit> get lastSix => lastSixMonths(profits, currentMonth);

  MoneyMonthState copyWith({
    bool? loading,
    bool? isOwner,
    AppError? error,
    bool clearError = false,
    String? teacherId,
    String? currentMonth,
    String? selectedMonth,
    String? today,
    MoneyMonthTab? tab,
    List<MonthlyProfit>? profits,
    double? centerSharePercent,
    List<Expense>? expenses,
    List<RecurringExpense>? recurring,
    bool? applying,
  }) => MoneyMonthState(
    loading: loading ?? this.loading,
    isOwner: isOwner ?? this.isOwner,
    error: clearError ? null : (error ?? this.error),
    teacherId: teacherId ?? this.teacherId,
    currentMonth: currentMonth ?? this.currentMonth,
    selectedMonth: selectedMonth ?? this.selectedMonth,
    today: today ?? this.today,
    tab: tab ?? this.tab,
    profits: profits ?? this.profits,
    centerSharePercent: centerSharePercent ?? this.centerSharePercent,
    expenses: expenses ?? this.expenses,
    recurring: recurring ?? this.recurring,
    applying: applying ?? this.applying,
  );
}

class MoneyMonthViewModel extends Notifier<MoneyMonthState> {
  @override
  MoneyMonthState build() {
    Future.microtask(load);
    return const MoneyMonthState();
  }

  Future<void> load() async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final gate = await resolveMoneyGate(ref);
      final today = dateStrOf(ref.read(nowProvider)());
      final currentMonth = monthStartOf(today);
      final selected = state.selectedMonth.isEmpty
          ? currentMonth
          : state.selectedMonth;
      if (!gate.isOwner) {
        state = state.copyWith(
          loading: false,
          isOwner: false,
          teacherId: gate.teacherId,
          currentMonth: currentMonth,
          selectedMonth: selected,
          today: today,
        );
        return;
      }
      final repo = ref.read(moneyRepositoryProvider);
      final results = await Future.wait<dynamic>([
        repo.monthlyProfit(gate.teacherId),
        repo.centerSharePercent(gate.teacherId),
        repo.monthExpenses(gate.teacherId, selected),
        repo.recurring(gate.teacherId),
      ]);
      state = state.copyWith(
        loading: false,
        isOwner: true,
        teacherId: gate.teacherId,
        currentMonth: currentMonth,
        selectedMonth: selected,
        today: today,
        profits: results[0] as List<MonthlyProfit>,
        centerSharePercent: results[1] as double,
        expenses: results[2] as List<Expense>,
        recurring: results[3] as List<RecurringExpense>,
      );
    } on AppError catch (e) {
      state = state.copyWith(loading: false, error: e);
    } catch (_) {
      state = state.copyWith(loading: false, error: AppError.unknown());
    }
  }

  void selectTab(MoneyMonthTab tab) => state = state.copyWith(tab: tab);

  Future<void> selectMonth(String monthStart) async {
    if (monthStart == state.selectedMonth) return;
    state = state.copyWith(selectedMonth: monthStart, loading: true);
    try {
      final expenses = await ref
          .read(moneyRepositoryProvider)
          .monthExpenses(state.teacherId, monthStart);
      state = state.copyWith(loading: false, expenses: expenses);
    } on AppError catch (e) {
      state = state.copyWith(loading: false, error: e);
    } catch (_) {
      state = state.copyWith(loading: false, error: AppError.unknown());
    }
  }

  Future<ApplyRecurringResult> applyRecurring() async {
    state = state.copyWith(applying: true);
    try {
      final result = await ref
          .read(moneyRepositoryProvider)
          .applyRecurring(state.teacherId, state.selectedMonth);
      await load();
      return result;
    } finally {
      state = state.copyWith(applying: false);
    }
  }

  Future<void> deleteExpense(String expenseId) async {
    await ref
        .read(moneyRepositoryProvider)
        .deleteExpense(state.teacherId, expenseId);
    await load();
  }

  Future<void> deleteRecurring(String id) async {
    await ref
        .read(moneyRepositoryProvider)
        .deleteRecurring(state.teacherId, id);
    await load();
  }
}

final moneyMonthViewModelProvider =
    NotifierProvider<MoneyMonthViewModel, MoneyMonthState>(
      MoneyMonthViewModel.new,
    );
