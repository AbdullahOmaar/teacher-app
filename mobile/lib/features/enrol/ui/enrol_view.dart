import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/enrol/ui/enrol_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شاشة إدارة رابط التسجيل/الحجز (F3-T9 — عقود v3.0 §9-7).
///
/// مرآة `EnrolLinkCard.tsx`: تحميل / بلا رابط (زر إنشاء) /
/// رابط (تسمية مفعّل/موقوف + آخر زيارة + مبدّل + صندوق الرابط
/// الخام LTR + نسخ + مشاركة + صندوق رابط المركز + نسخ +
/// تجديد بتأكيد خطوتين). الرابط الكامل ظاهر دائمًا من
/// token_plain المحفوظ (0111/D3)؛ وصف ما قبل 0111 يعرض
/// الملاحظة الداعية لتجديد واحد بدل الرابط.
/// **مشاركة واتساب مخفية في v1 بأمر مالك** — الدالة باقية في
/// الـViewModel للتفعيل لاحقًا، بلا زر في هذه الشاشة.
/// الصفحتان العامتان (الحجز + المركز) تبقيان ويب.
class EnrolView extends ConsumerWidget {
  const EnrolView({this.embedded = false, super.key});

  /// داخل صفحة إعدادات (مرآة `/settings/booking-link`): بلا Scaffold
  /// ولا AppBar — العنوان يأتي من صفحة الإعدادات.
  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(enrolViewModelProvider);
    final vm = ref.read(enrolViewModelProvider.notifier);
    final Widget content = switch (state.status) {
        UiInitial() => const LoadingState(),
        UiLoading() => const LoadingState(),
        UiError(error: final e) => Center(
            child: ErrorState(
              message: localizeAppError(l10n, e),
              onRetry: vm.load,
            ),
          ),
        UiData() => ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                l10n.enrol_card_intro,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              if (!state.isOwner)
                // غير المالك: المقدمة فقط — مرآة بطاقة الويب
                // (`EnrolLinkCard` تعيد null لغير المالك).
                const SizedBox.shrink()
              else if (state.link == null)
                _NoLinkCard(state: state, vm: vm)
              else
                _LinkCard(state: state, vm: vm),
            ],
          ),
      };
    if (embedded) return content;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.enrol_card_title)),
      body: content,
    );
  }
}

/// بعد أي أمر: توست النجاح أو الخطأ من مفاتيح الحالة
/// (نمط التقييمات — SnackBar بعد الـawait).
Future<void> _runAndToast(
  BuildContext context,
  WidgetRef ref,
  Future<void> Function() action,
) async {
  await action();
  if (!context.mounted) return;
  final l10n = AppLocalizations.of(context);
  final after = ref.read(enrolViewModelProvider);
  final message = after.messageKey;
  final error = after.errorKey;
  if (message != null) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(_messageText(l10n, message))),
    );
  } else if (error != null) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(localizeErrorKey(l10n, error))),
    );
  }
}

String _messageText(AppLocalizations l10n, String key) => switch (key) {
      'enrol_card_created_toast' => l10n.enrol_card_created_toast,
      'enrol_card_regenerated_toast' => l10n.enrol_card_regenerated_toast,
      'enrol_card_enabled_toast' => l10n.enrol_card_enabled_toast,
      'enrol_card_disabled_toast' => l10n.enrol_card_disabled_toast,
      _ => l10n.common_unexpected_error,
    };

class _NoLinkCard extends ConsumerWidget {
  const _NoLinkCard({required this.state, required this.vm});

  final EnrolState state;
  final EnrolViewModel vm;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.enrol_card_no_link,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          AppButton(
            label: state.busy
                ? l10n.enrol_card_creating
                : l10n.enrol_card_create_action,
            loading: state.busy,
            onPressed: state.busy
                ? null
                : () => _runAndToast(
                      context,
                      ref,
                      () => vm.generate(isRegen: false),
                    ),
          ),
        ],
      ),
    );
  }
}

class _LinkCard extends ConsumerWidget {
  const _LinkCard({required this.state, required this.vm});

  final EnrolState state;
  final EnrolViewModel vm;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final link = state.link!;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppBadge(
                label: link.enabled
                    ? l10n.enrol_card_enabled
                    : l10n.enrol_card_disabled,
                tone: link.enabled
                    ? AppBadgeTone.ok
                    : AppBadgeTone.bad,
              ),
              const Spacer(),
              Text(
                link.lastUsedAt == null
                    ? l10n.enrol_card_never_opened
                    : l10n.enrol_card_last_visit(
                        formatFullDate(l10n, link.lastUsedAt!),
                      ),
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.enrol_card_toggle_aria,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              Switch(
                value: link.enabled,
                onChanged: state.busy
                    ? null
                    : (value) => _runAndToast(
                          context,
                          ref,
                          () => vm.setEnabled(value),
                        ),
              ),
            ],
          ),
          if (state.rawLink != null) ...[
            const SizedBox(height: 16),
            Directionality(
              textDirection: TextDirection.ltr,
              child: SelectableText(
                state.rawLink!,
                style: theme.textTheme.bodyMedium,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                AppButton(
                  label: state.copiedLink
                      ? l10n.enrol_card_copied
                      : l10n.enrol_card_copy_link,
                  variant: AppButtonVariant.soft,
                  onPressed: () => _copyLink(context, ref, state.rawLink!),
                ),
                AppButton(
                  label: l10n.profile_share,
                  variant: AppButtonVariant.soft,
                  // مشاركة عامة عبر ورقة المشاركة الأصلية — زر
                  // واتساب نفسه مخفي في v1 بأمر مالك.
                  onPressed: () => vm.share(state.rawLink!),
                ),
              ],
            ),
          ],
          // رابط ما قبل 0111: شغال لكن نصّه غير قابل للعرض —
          // الملاحظة هنا فقط، لا مع الرابط الظاهر (D3).
          if (state.hasUnshowableLink) ...[
            const SizedBox(height: 16),
            Text(
              l10n.enrol_card_raw_link_note,
              style: theme.textTheme.bodySmall,
            ),
          ],
          // الرمز محفوظ لكن أصل الويب غير مضبوط في هذا البناء:
          // حالة مصممة صادقة بدل ادعاء أن الرابط ظاهر.
          if (state.originMissing) ...[
            const SizedBox(height: 16),
            Text(
              l10n.enrol_no_origin,
              style: theme.textTheme.bodySmall,
            ),
          ],
          if (state.centreLink != null) ...[
            const SizedBox(height: 16),
            Text(
              l10n.enrol_card_centre_link_note,
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Directionality(
              textDirection: TextDirection.ltr,
              child: SelectableText(
                state.centreLink!,
                style: theme.textTheme.bodyMedium,
              ),
            ),
            const SizedBox(height: 12),
            AppButton(
              label: state.copiedCentre
                  ? l10n.enrol_card_copied
                  : l10n.enrol_card_copy_centre_link,
              variant: AppButtonVariant.soft,
              onPressed: () =>
                  _copyCentreLink(context, ref, state.centreLink!),
            ),
          ],
          const SizedBox(height: 16),
          if (!state.confirmRegen)
            AppButton(
              label: l10n.enrol_card_regen_action,
              variant: AppButtonVariant.soft,
              onPressed:
                  state.busy ? null : () => vm.requestRegen(),
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.enrol_card_regen_warning,
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    AppButton(
                      label: state.busy
                          ? l10n.enrol_card_regenerating
                          : l10n.enrol_card_regen_confirm,
                      variant: AppButtonVariant.danger,
                      loading: state.busy,
                      onPressed: state.busy
                          ? null
                          : () => _runAndToast(
                                context,
                                ref,
                                () => vm.generate(isRegen: true),
                              ),
                    ),
                    AppButton(
                      label: l10n.enrol_card_cancel,
                      variant: AppButtonVariant.ghost,
                      onPressed:
                          state.busy ? null : () => vm.cancelRegen(),
                    ),
                  ],
                ),
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _copyLink(
    BuildContext context,
    WidgetRef ref,
    String text,
  ) async {
    final l10n = AppLocalizations.of(context);
    try {
      await Clipboard.setData(ClipboardData(text: text));
      vm.markCopiedLink();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.enrol_card_copy_error)),
        );
      }
    }
  }

  Future<void> _copyCentreLink(
    BuildContext context,
    WidgetRef ref,
    String text,
  ) async {
    final l10n = AppLocalizations.of(context);
    try {
      await Clipboard.setData(ClipboardData(text: text));
      vm.markCopiedCentre();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.enrol_card_copy_error)),
        );
      }
    }
  }
}
