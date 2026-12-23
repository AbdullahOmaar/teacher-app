// صفحة الدعم — عقود v3.0 §9-5 (F3-T8).
// مرآة `SupportPage.tsx`: بطاقة تعريف (`support-tickets`) أعلى
// الصفحة، ثم بطاقة تذكرة جديدة (عنوان ≤ 200 + نص ≤ 4000 + تحقق
// عميل + توست نجاح/فشل ثابتين)، ثم قائمة التذاكر (بطاقات قابلة
// للتوسيع: رسائل + رد؛ المغلقة بلا حقل رد). الدالة غائبة (0065)
// ⇒ «قريبًا» مصممة؛ أما قسم الملاحظات المضمّن في الويب أسفل
// التذاكر فـF3-T9 (صفحة الملاحظات الكاملة) — لا نسخة ثانية هنا.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/new_features/ui/feature_intro_view.dart';
import 'package:mister/features/support/domain/models/support.dart';
import 'package:mister/features/support/ui/support_l10n.dart';
import 'package:mister/features/support/ui/support_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

AppBadgeTone _statusTone(TicketStatus status) => switch (status) {
      TicketStatus.newTicket => AppBadgeTone.warn,
      TicketStatus.waitingTeacher => AppBadgeTone.warn,
      TicketStatus.inProgress => AppBadgeTone.neutral,
      TicketStatus.closed => AppBadgeTone.ok,
    };

class SupportView extends ConsumerStatefulWidget {
  const SupportView({super.key});

  @override
  ConsumerState<SupportView> createState() => _SupportViewState();
}

class _SupportViewState extends ConsumerState<SupportView> {
  final _subjectController = TextEditingController();
  final _bodyController = TextEditingController();
  final _replyController = TextEditingController();
  String? _subjectError;
  String? _bodyError;
  String? _replyError;
  bool _submitting = false;
  bool _replying = false;

  @override
  void dispose() {
    _subjectController.dispose();
    _bodyController.dispose();
    _replyController.dispose();
    super.dispose();
  }

  /// مرآة `maxLength` في الويب — `AppTextField` بلا hook لمحدّدات
  /// الإدخال، فالقصّ يتم هنا عند الكتابة.
  void _limit(TextEditingController controller, String value, int max) {
    if (value.length > max) {
      controller.value = TextEditingValue(
        text: value.substring(0, max),
        selection: TextSelection.collapsed(offset: max),
      );
    }
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    final subject = _subjectController.text.trim();
    final body = _bodyController.text.trim();
    setState(() {
      _subjectError = subject.isEmpty ? l10n.support_subject_required : null;
      _bodyError = body.isEmpty ? l10n.support_body_required : null;
    });
    if (_subjectError != null || _bodyError != null) return;
    setState(() => _submitting = true);
    try {
      await ref
          .read(supportViewModelProvider.notifier)
          .submitTicket(subject, body);
      if (!mounted) return;
      _subjectController.clear();
      _bodyController.clear();
      showAppToast(context, l10n.support_ticket_sent_toast);
    } catch (_) {
      if (!mounted) return;
      showAppToast(context, l10n.support_ticket_send_error);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _reply(String ticketId) async {
    final l10n = AppLocalizations.of(context);
    final body = _replyController.text.trim();
    setState(() {
      _replyError = body.isEmpty ? l10n.support_reply_required : null;
    });
    if (_replyError != null) return;
    setState(() => _replying = true);
    try {
      await ref
          .read(supportViewModelProvider.notifier)
          .replyToTicket(ticketId, body);
      if (!mounted) return;
      _replyController.clear();
      showAppToast(context, l10n.support_reply_sent_toast);
    } catch (_) {
      if (!mounted) return;
      showAppToast(context, l10n.support_reply_error);
    } finally {
      if (mounted) setState(() => _replying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final theme = Theme.of(context);
    final state = ref.watch(supportViewModelProvider);
    final vm = ref.read(supportViewModelProvider.notifier);

    Widget body;
    switch (state.tickets) {
      case UiInitial() || UiLoading():
        body = const LoadingState();
      case UiError():
        body = ErrorState(
          message: l10n.support_tickets_load_error,
          onRetry: vm.load,
        );
      case UiData(:final value):
        if (value == null) {
          // 0065 غير مطبّقة بعد — الدالة غائبة ⇒ «قريبًا» مصممة.
          body = EmptyState(
            icon: Icons.support_agent_outlined,
            title: l10n.support_tickets_coming_soon_title,
            hint: l10n.support_tickets_coming_soon_hint,
          );
        } else {
          body = SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.support_tickets_intro,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.muted,
                  ),
                ),
                const SizedBox(height: 12),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.support_new_ticket_title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      AppTextField(
                        label: l10n.support_subject_label,
                        hint: l10n.support_subject_placeholder,
                        controller: _subjectController,
                        error: _subjectError,
                        onChanged: (v) => _limit(_subjectController, v, 200),
                      ),
                      const SizedBox(height: 12),
                      AppTextField(
                        label: l10n.support_body_label,
                        hint: l10n.support_body_placeholder,
                        controller: _bodyController,
                        error: _bodyError,
                        maxLines: 4,
                        onChanged: (v) => _limit(_bodyController, v, 4000),
                      ),
                      const SizedBox(height: 12),
                      AppButton(
                        label: l10n.support_send_ticket,
                        full: true,
                        loading: _submitting,
                        onPressed: _submitting ? null : _submit,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (value.isEmpty)
                  EmptyState(
                    icon: Icons.support_agent_outlined,
                    title: l10n.support_tickets_empty,
                    hint: l10n.support_tickets_empty_hint,
                  )
                else
                  ...value.map(
                    (ticket) => Padding(
                      padding: const EdgeInsetsDirectional.only(bottom: 12),
                      child: _TicketCard(
                        ticket: ticket,
                        isOpen: state.openTicketId == ticket.id,
                        threadState: state.thread,
                        onToggle: () => vm.toggleTicket(ticket.id),
                        onRetryThread: vm.reloadThread,
                        replyController: _replyController,
                        replyError: _replyError,
                        replying: _replying,
                        onReply: () => _reply(ticket.id),
                        onReplyChanged: (v) =>
                            _limit(_replyController, v, 4000),
                      ),
                    ),
                  ),
              ],
            ),
          );
        }
    }

    return Scaffold(
      appBar: AppBar(title: Text(l10n.support_tickets_title)),
      body: Column(
        children: [
          const FeatureIntro(featureId: 'support-tickets'),
          Expanded(child: body),
        ],
      ),
    );
  }
}

class _TicketCard extends StatelessWidget {
  const _TicketCard({
    required this.ticket,
    required this.isOpen,
    required this.threadState,
    required this.onToggle,
    required this.onRetryThread,
    required this.replyController,
    required this.replyError,
    required this.replying,
    required this.onReply,
    required this.onReplyChanged,
  });

  final SupportTicket ticket;
  final bool isOpen;
  final UiState<SupportTicketThread?> threadState;
  final VoidCallback onToggle;
  final VoidCallback onRetryThread;
  final TextEditingController replyController;
  final String? replyError;
  final bool replying;
  final VoidCallback onReply;
  final ValueChanged<String> onReplyChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final theme = Theme.of(context);
    final lastReply = ticket.lastMessageAt == null
        ? null
        : DateTime.tryParse(ticket.lastMessageAt!);
    final subtitle = [
      l10n.support_messages_count(ticket.messageCount),
      if (lastReply != null)
        '${l10n.support_last_reply_label}: ${formatFullDate(l10n, lastReply)}',
    ].join(' · ');
    return AppCard(
      onTap: onToggle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  ticket.subject,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              AppBadge(
                label: ticketStatusLabel(l10n, ticket.status),
                tone: _statusTone(ticket.status),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
          ),
          if (isOpen) ...[
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 12),
            switch (threadState) {
              UiInitial() || UiLoading() => const Center(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: CircularProgressIndicator(),
                  ),
                ),
              UiError(:final error) => ErrorState(
                  message: localizeAppError(l10n, error),
                  onRetry: onRetryThread,
                ),
              UiData(:final value) when value == null => Text(
                  l10n.support_ticket_not_found,
                  style: theme.textTheme.bodyMedium,
                ),
              UiData(:final value) => _ThreadMessages(
                  thread: value!,
                  replyController: replyController,
                  replyError: replyError,
                  replying: replying,
                  onReply: onReply,
                  onReplyChanged: onReplyChanged,
                ),
            },
          ],
        ],
      ),
    );
  }
}

class _ThreadMessages extends StatelessWidget {
  const _ThreadMessages({
    required this.thread,
    required this.replyController,
    required this.replyError,
    required this.replying,
    required this.onReply,
    required this.onReplyChanged,
  });

  final SupportTicketThread thread;
  final TextEditingController replyController;
  final String? replyError;
  final bool replying;
  final VoidCallback onReply;
  final ValueChanged<String> onReplyChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...thread.messages.map((message) {
          final isAdmin = message.authorKind == TicketAuthorKind.admin;
          final at = DateTime.tryParse(message.createdAt);
          return Padding(
            padding: const EdgeInsetsDirectional.only(bottom: 8),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isAdmin ? colors.soft : colors.okSoft,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    [
                      isAdmin
                          ? l10n.support_author_admin
                          : l10n.support_author_you,
                      if (at != null) formatFullDate(l10n, at),
                    ].join(' · '),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.muted,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(message.body, style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
          );
        }),
        if (thread.status == TicketStatus.closed)
          Text(
            l10n.support_ticket_closed_note,
            style: theme.textTheme.bodyMedium?.copyWith(color: colors.muted),
          )
        else ...[
          const SizedBox(height: 4),
          AppTextField(
            label: l10n.support_reply_label,
            hint: l10n.support_reply_placeholder,
            controller: replyController,
            error: replyError,
            maxLines: 3,
            // حد الرد 4000 حرف — مرآة maxLength في الويب.
            onChanged: onReplyChanged,
          ),
          const SizedBox(height: 8),
          AppButton(
            label: l10n.support_send_reply,
            full: true,
            loading: replying,
            onPressed: replying ? null : onReply,
          ),
        ],
      ],
    );
  }
}
