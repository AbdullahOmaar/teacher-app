import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/widgets/app_avatar.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/atrisk/domain/models/at_risk.dart';
import 'package:mister/features/atrisk/ui/atrisk_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// قائمة «معرّضون للفقد» (F2-T2) — بطاقة لكل طالب بأسبابه المترجمة
/// محليًا من معطياتها (الويب يبني نص السبب جاهزًا؛ الموبايل يترجم
/// بمفاتيح ARB) + زر متابعة. أخطاء المتابعة توست (‏*_toast).
class AtRiskView extends ConsumerWidget {
  const AtRiskView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(atRiskViewModelProvider);
    final vm = ref.read(atRiskViewModelProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.shell_title_atrisk)),
      body: switch (state) {
        UiLoading<List<AtRiskStudent>>() ||
        UiInitial<List<AtRiskStudent>>() =>
          const LoadingState(),
        UiError<List<AtRiskStudent>>(:final error) => Center(
            child: ErrorState(
              message: localizeAppError(l10n, error),
              onRetry: vm.load,
            ),
          ),
        UiData<List<AtRiskStudent>>(:final value) => _body(context, ref, value),
      },
    );
  }

  Widget _body(BuildContext context, WidgetRef ref, List<AtRiskStudent> students) {
    final l10n = AppLocalizations.of(context);
    if (students.isEmpty) {
      return EmptyState(
        icon: Icons.verified_user_outlined,
        title: l10n.atrisk_page_empty_title,
        hint: l10n.atrisk_page_empty_hint,
      );
    }
    return RefreshIndicator(
      onRefresh: ref.read(atRiskViewModelProvider.notifier).load,
      child: ListView(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 24),
        children: [
          Text(
            l10n.atrisk_card_count(students.length),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          for (final student in students) ...[
            _card(context, ref, student),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }

  Widget _card(BuildContext context, WidgetRef ref, AtRiskStudent student) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppAvatar(name: student.studentName),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      student.studentName,
                      style: theme.textTheme.bodyLarge
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      student.studentCode,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final reason in student.reasons)
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    reason.kind == AtRiskReasonKind.absence
                        ? Icons.event_busy_outlined
                        : Icons.payments_outlined,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(_reasonText(l10n, reason))),
                ],
              ),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: l10n.atrisk_page_followed_up_btn,
                  onPressed: () async {
                    final error = await ref
                        .read(atRiskViewModelProvider.notifier)
                        .markFollowedUp(student.studentId);
                    if (!context.mounted) return;
                    if (error == null) {
                      showAppSuccessToast(
                        context,
                        l10n.atrisk_page_followed_up_toast,
                      );
                    } else {
                      showAppToast(
                        context,
                        l10n.atrisk_page_follow_up_error_toast,
                      );
                    }
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppButton(
                  label: l10n.atrisk_page_student_file_btn,
                  variant: AppButtonVariant.soft,
                  onPressed: () =>
                      context.push('/students/${student.studentId}'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// مبلغ بلا كسور زائدة (800 لا 800.0) — كتنسيق الويب.
  String _amountText(double amount) => amount == amount.roundToDouble()
      ? '${amount.toInt()}'
      : '$amount';

  /// نص السبب من معطياته بمفاتيح ARB — الويب يبنيه جاهزًا في
  /// buildAtRiskReasons؛ هنا الترجمة محلية بالكامل.
  String _reasonText(AppLocalizations l10n, AtRiskReason reason) {
    return switch (reason.kind) {
      AtRiskReasonKind.absence =>
        l10n.atrisk_reason_absence(
              l10n.atrisk_sessions(reason.streak ?? 0),
            ) +
            (reason.groupName == null
                ? ''
                : l10n.atrisk_page_reason_group(reason.groupName!)),
      AtRiskReasonKind.overdue => l10n.atrisk_reason_overdue(
          l10n.format_money_amount(_amountText(reason.amount ?? 0)),
          reason.monthsSpan == null
              ? ''
              : l10n.atrisk_months_span(reason.monthsSpan!),
        ),
    };
  }
}
