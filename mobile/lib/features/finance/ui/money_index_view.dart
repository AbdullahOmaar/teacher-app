import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/list_row.dart';
import 'package:mister/core/widgets/page_tool_bar.dart';
import 'package:mister/features/finance/ui/money_index_view_model.dart';
import 'package:mister/features/finance/ui/money_shared.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

/// فهرس المال `/money` — مرآة MoneyPage في الويب: مجموعتا
/// «الشهر» و«اليوم والسنتر» بصفوف تنقّل، وبوابة مالك فقط.
class MoneyIndexView extends ConsumerWidget {
  const MoneyIndexView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(moneyIndexViewModelProvider);
    final vm = ref.read(moneyIndexViewModelProvider.notifier);
    return MoneyScaffold(
      title: l10n.shell_title_money,
      loading: state.loading,
      isOwner: state.isOwner,
      error: state.error,
      onRetry: vm.load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          PageToolBar(title: l10n.money_index_group_month),
          const SizedBox(height: 8),
          AppCard(
            padding: EdgeInsets.zero,
            child: AppListRow(
              leading: const _MoneyIconChip(
                icon: LucideIcons.wallet,
              ),
              title: l10n.money_index_month,
              subtitle: state.currentMonth.isEmpty
                  ? null
                  : periodLabel(l10n, state.currentMonth),
              trailing: const Icon(LucideIcons.chevron_left, size: 16),
              onTap: () => context.push('/money/month'),
            ),
          ),
          const SizedBox(height: 20),
          PageToolBar(title: l10n.money_index_group_day),
          const SizedBox(height: 8),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                AppListRow(
                  leading: const _MoneyIconChip(
                    icon: LucideIcons.clipboard_check,
                  ),
                  title: l10n.money_index_day,
                  trailing: const Icon(LucideIcons.chevron_left, size: 16),
                  onTap: () => context.push('/money/day'),
                ),
                const Divider(height: 1),
                AppListRow(
                  leading: const _MoneyIconChip(icon: LucideIcons.book_open),
                  title: l10n.money_index_ledger,
                  trailing: const Icon(LucideIcons.chevron_left, size: 16),
                  onTap: () => context.push('/money/ledger'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MoneyIconChip extends StatelessWidget {
  const _MoneyIconChip({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: colors.soft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, size: 22, color: colors.primary),
    );
  }
}
