import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/error_log/domain/error_report.dart';
import 'package:mister/features/error_log/ui/error_log_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// صفحة «سجل أخطاء التطبيق» (عقود v3.10 ‏§9-12 و — مرآة بطاقة
/// `ErrorLogCard` في الويب): عدّاد اليوم + تنبيه العتبة + عدّادات
/// آخر 7 أيام + أحدث رسالة + زر بلاغ تجريبي. للمالك فقط.
/// ⚠️ مدخل التنقّل إليها من الإعدادات مخفي في v1 (أمر مالك
/// 2026-11-30 — نمط #182): الصفحة والمسار والطبقة كاملة، والإخفاء
/// عرض فقط.
class ErrorLogView extends ConsumerWidget {
  const ErrorLogView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(errorLogViewModelProvider);
    final vm = ref.read(errorLogViewModelProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settings_section_errors)),
      body: switch (state.status) {
        UiLoading<ErrorLogSnapshot>() ||
        UiInitial<ErrorLogSnapshot>() =>
          const LoadingState(),
        UiError<ErrorLogSnapshot>(:final error) => Center(
            child: ErrorState(
              message: localizeAppError(l10n, error),
              onRetry: vm.load,
            ),
          ),
        UiData<ErrorLogSnapshot>(:final value) => !state.isOwner
            ? EmptyState(
                icon: Icons.lock_outline,
                title: l10n.settings_team_owner_only_title,
                hint: l10n.settings_team_owner_only_body,
              )
            : _body(context, ref, value),
      },
    );
  }

  Widget _body(BuildContext context, WidgetRef ref, ErrorLogSnapshot snapshot) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final vm = ref.read(errorLogViewModelProvider.notifier);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          l10n.error_log_intro,
          style: TextStyle(color: colors.muted, fontSize: 13.5, height: 1.8),
        ),
        const SizedBox(height: 16),
        switch (snapshot) {
          ErrorLogNotActive() => Text(
              l10n.error_log_not_active_yet,
              style:
                  TextStyle(color: colors.muted, fontSize: 13.5, height: 1.8),
            ),
          ErrorLogData data => _dataCard(context, data),
        },
        const SizedBox(height: 16),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppButton(
            label: l10n.error_log_test_button,
            variant: AppButtonVariant.soft,
            onPressed: () async {
              await vm.sendTestReport(l10n.error_log_test_message);
              if (context.mounted) {
                showAppSuccessToast(context, l10n.error_log_test_sent);
              }
            },
          ),
        ),
      ],
    );
  }

  Widget _dataCard(BuildContext context, ErrorLogData data) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                l10n.error_log_today_label,
                style: TextStyle(
                  color: colors.muted,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 8),
              AppBadge(
                label: '${data.todayCount}',
                tone: data.alerting ? AppBadgeTone.bad : AppBadgeTone.neutral,
              ),
            ],
          ),
          if (data.alerting) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: colors.badSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.warning_amber_outlined,
                      size: 17, color: colors.badText,),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.error_log_alert(data.todayCount),
                      style: TextStyle(
                        color: colors.badText,
                        fontSize: 13.5,
                        height: 1.8,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (data.isEmpty)
            Text(
              l10n.error_log_none,
              style:
                  TextStyle(color: colors.muted, fontSize: 13.5, height: 1.8),
            )
          else ...[
            Text(
              l10n.error_log_last7_title,
              style:
                  const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            for (final bucket in data.buckets)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Text(
                      formatFullDate(l10n, DateTime.parse(bucket.date)),
                      style: TextStyle(color: colors.muted, fontSize: 13.5),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              color: colors.border,
                              style: BorderStyle.solid,
                              width: 0.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${bucket.count}',
                      style: const TextStyle(
                          fontSize: 13.5, fontWeight: FontWeight.bold,),
                    ),
                  ],
                ),
              ),
            if (data.latestMessage != null) ...[
              const SizedBox(height: 12),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '${l10n.error_log_latest_label}: ',
                      style: TextStyle(
                        color: colors.muted,
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                        height: 1.8,
                      ),
                    ),
                    TextSpan(
                      text: data.latestMessage,
                      style: const TextStyle(fontSize: 13.5, height: 1.8),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
