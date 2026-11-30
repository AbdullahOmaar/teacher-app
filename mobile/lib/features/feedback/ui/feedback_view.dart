import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_chip.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/feedback/data/feedback_models.dart';
import 'package:mister/features/feedback/ui/feedback_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شاشة الملاحظات الواردة (F3-T9 — عقود v3.0 §9-6 +
/// بطاقة الإرسال بعقود v3.8 §9-6).
///
/// مرآة `FeedbackSection.tsx` + `FeedbackPage.tsx`: المقدمة +
/// بطاقة الإرسال (للمالك والمساعد معًا — نوع + جسم ≤4000) +
/// قائمة المالك (شارة نوع + شارة حالة + التاريخ + الجسم +
/// الكاتب «أنت»/«عضو بالفريق» + زرّا «تحديد كمقروءة» لجديدة
/// و«إغلاق» لغير المغلقة)؛ غير المالك يرى المقدمة + بطاقة
/// الإرسال + ملاحظة `feedback_list_owner_only` فقط.
class FeedbackView extends ConsumerWidget {
  const FeedbackView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(feedbackViewModelProvider);
    final vm = ref.read(feedbackViewModelProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.feedback_page_title)),
      body: switch (state.status) {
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
                l10n.feedback_intro,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              const _ComposeCard(),
              const SizedBox(height: 16),
              if (!state.isOwner)
                Text(
                  l10n.feedback_list_owner_only,
                  style: Theme.of(context).textTheme.bodySmall,
                )
              else if (state.items.isEmpty)
                Center(
                  child: EmptyState(
                    icon: Icons.feedback_outlined,
                    title: l10n.feedback_empty_title,
                    hint: l10n.feedback_empty_hint,
                  ),
                )
              else ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.feedback_list_title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    if (state.unreadCount > 0)
                      AppBadge(
                        label: l10n.feedback_unread_title(
                          state.unreadCount,
                        ),
                        tone: AppBadgeTone.primary,
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                for (final row in state.items) ...[
                  _FeedbackCard(row: row, state: state, vm: vm),
                  const SizedBox(height: 12),
                ],
              ],
            ],
          ),
      },
    );
  }
}

/// بطاقة إرسال ملاحظة جديدة (عقود v3.8 §9-6 — مرآة بطاقة
/// الإرسال في `FeedbackSection.tsx`): رقائق النوع الأربعة
/// (الافتراضي `suggestion`) + حقل الجسم (إجباري ≤4000) +
/// زر الإرسال؛ تظهر للمالك والمساعد معًا.
///
/// النجاح ⇒ مسح الحقل + توست `feedback_sent_toast`؛ الفشل ⇒
/// توست `feedback_send_error` (أو مفتاح الخطأ المحدد)؛
/// الجسم الفارغ ⇒ خطأ الحقل `feedback_body_required`
/// (كما في الويب — بلا نداء شبكة).
class _ComposeCard extends ConsumerStatefulWidget {
  const _ComposeCard();

  @override
  ConsumerState<_ComposeCard> createState() => _ComposeCardState();
}

class _ComposeCardState extends ConsumerState<_ComposeCard> {
  final _controller = TextEditingController();
  FeedbackKind _kind = FeedbackKind.suggestion;
  bool _bodyError = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() => _bodyError = true);
      return;
    }
    final vm = ref.read(feedbackViewModelProvider.notifier);
    final ok = await vm.submit(_kind, text);
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    if (ok) {
      _controller.clear();
      setState(() => _bodyError = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.feedback_sent_toast)),
      );
    } else {
      final errorKey = ref.read(feedbackViewModelProvider).errorKey;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            localizeErrorKey(l10n, errorKey ?? 'feedback_send_error'),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final submitting = ref.watch(
      feedbackViewModelProvider.select((s) => s.submitting),
    );
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.add_comment_outlined, size: 19),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.feedback_compose_title,
                  style: theme.textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          AppChipRow(
            children: [
              for (final kind in FeedbackKind.values)
                AppChip(
                  label: _kindLabel(l10n, kind),
                  selected: _kind == kind,
                  onSelected: (_) => setState(() => _kind = kind),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            decoration: InputDecoration(
              labelText: l10n.feedback_body_label,
              hintText: l10n.feedback_body_placeholder,
              errorText: _bodyError ? l10n.feedback_body_required : null,
              counterText: '',
              border: const OutlineInputBorder(),
            ),
            maxLength: 4000,
            maxLines: 4,
            minLines: 3,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _send(),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              AppButton(
                label: l10n.feedback_send,
                loading: submitting,
                onPressed: submitting ? null : _send,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FeedbackCard extends ConsumerWidget {
  const _FeedbackCard({
    required this.row,
    required this.state,
    required this.vm,
  });

  final TeacherFeedbackRow row;
  final FeedbackState state;
  final FeedbackViewModel vm;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final busy = state.busyIds.contains(row.id);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppBadge(label: _kindLabel(l10n, row.kind)),
              const SizedBox(width: 8),
              AppBadge(
                label: _statusLabel(l10n, row.status),
                tone: _statusTone(row.status),
              ),
              const Spacer(),
              Text(
                formatFullDate(l10n, row.createdAt),
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(row.body, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 8),
          Text(
            state.isOwnRow(row)
                ? l10n.feedback_author_you
                : l10n.feedback_author_member,
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (row.status == FeedbackStatus.new_)
                AppButton(
                  label: l10n.feedback_mark_read,
                  variant: AppButtonVariant.soft,
                  onPressed: busy
                      ? null
                      : () async {
                          await vm.setStatus(row, FeedbackStatus.read);
                          if (context.mounted) {
                            _showError(context, ref);
                          }
                        },
                ),
              if (row.status != FeedbackStatus.closed) ...[
                if (row.status == FeedbackStatus.new_)
                  const SizedBox(width: 8),
                AppButton(
                  label: l10n.feedback_close_item,
                  variant: AppButtonVariant.danger,
                  onPressed: busy
                      ? null
                      : () async {
                          await vm.setStatus(row, FeedbackStatus.closed);
                          if (context.mounted) {
                            _showError(context, ref);
                          }
                        },
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  void _showError(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final error = ref.read(feedbackViewModelProvider).errorKey;
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(localizeErrorKey(l10n, error))),
      );
    }
  }
}

String _kindLabel(AppLocalizations l10n, FeedbackKind kind) =>
    switch (kind) {
      FeedbackKind.suggestion => l10n.feedback_kind_suggestion,
      FeedbackKind.problem => l10n.feedback_kind_problem,
      FeedbackKind.praise => l10n.feedback_kind_praise,
      FeedbackKind.other => l10n.feedback_kind_other,
    };

String _statusLabel(AppLocalizations l10n, FeedbackStatus status) =>
    switch (status) {
      FeedbackStatus.new_ => l10n.feedback_status_new,
      FeedbackStatus.read => l10n.feedback_status_read,
      FeedbackStatus.closed => l10n.feedback_status_closed,
    };

AppBadgeTone _statusTone(FeedbackStatus status) => switch (status) {
      FeedbackStatus.new_ => AppBadgeTone.primary,
      FeedbackStatus.read => AppBadgeTone.neutral,
      FeedbackStatus.closed => AppBadgeTone.ok,
    };
