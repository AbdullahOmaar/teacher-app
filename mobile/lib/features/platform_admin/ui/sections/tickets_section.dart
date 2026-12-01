import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_support_models.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_labels.dart';
import 'package:mister/features/platform_admin/ui/admin_format.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_sections_view_model.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_view_model.dart';
import 'package:mister/features/platform_admin/ui/widgets/admin_panel_section.dart';
import 'package:mister/features/support/domain/models/support.dart'
    as support;
import 'package:mister/l10n/app_localizations.dart';

/// قسم تذاكر الدعم (وجه الأدمن) — مرآة `TicketsSection` في
/// الويب: مرشّح حالة + صفوف قابلة للفتح؛ الخيط والرد مشتركان
/// مع طرف المدرّس (`SupportRepository` §9-5)، وضبط الحالة من
/// ريبو الأدمن.
class AdminTicketsSection extends ConsumerWidget {
  const AdminTicketsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final sections = ref.watch(platformAdminSectionsViewModelProvider);
    final vm = ref.read(platformAdminSectionsViewModelProvider.notifier);
    return AdminPanelSection(
      title: l10n.platform_admin_tickets_title,
      state: sections.tickets.section,
      onRetry: vm.load,
      childBuilder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSelectField<TicketStatus?>(
            label: l10n.platform_admin_ticket_filter_label,
            value: sections.ticketFilter,
            items: [
              DropdownMenuItem(
                value: null,
                child: Text(l10n.platform_admin_ticket_filter_all),
              ),
              for (final status in ticketStatuses)
                DropdownMenuItem(
                  value: status,
                  child: Text(ticketStatusLabel(l10n, status.wire)),
                ),
            ],
            onChanged: vm.setTicketFilter,
          ),
          const SizedBox(height: 12),
          if (sections.tickets.value!.isEmpty)
            Text(
              l10n.platform_admin_tickets_empty,
              style: Theme.of(context).textTheme.bodySmall,
            )
          else
            for (var i = 0; i < sections.tickets.value!.length; i++) ...[
              if (i > 0) const Divider(height: 20),
              _TicketRow(ticket: sections.tickets.value![i]),
            ],
        ],
      ),
    );
  }
}

class _TicketRow extends ConsumerWidget {
  const _TicketRow({required this.ticket});

  final AdminTicketRow ticket;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final sections = ref.watch(platformAdminSectionsViewModelProvider);
    final vm = ref.read(platformAdminSectionsViewModelProvider.notifier);
    final open = sections.openTicketId == ticket.id;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: () => vm.toggleTicket(ticket.id),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ticket.subject,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '${l10n.platform_admin_ticket_teacher_label}: '
                      '${ticket.teacherName ?? l10n.platform_admin_ticket_unknown_teacher}'
                      ' — ${formatAdminDateTime(ticket.updatedAt)}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              AppBadge(
                label: ticketStatusLabel(l10n, ticket.status.wire),
                tone: switch (ticket.status) {
                  TicketStatus.newTicket => AppBadgeTone.primary,
                  TicketStatus.closed => AppBadgeTone.neutral,
                  _ => AppBadgeTone.warn,
                },
              ),
              Icon(open ? Icons.expand_less : Icons.expand_more),
            ],
          ),
        ),
        if (open) ...[
          const SizedBox(height: 10),
          _TicketThreadView(
            key: ValueKey(ticket.id),
            ticket: ticket,
            thread: sections.threads[ticket.id],
          ),
        ],
      ],
    );
  }
}

/// خيط تذكرة مفتوحة: الرسائل + الرد/الإغلاق أو إعادة الفتح.
class _TicketThreadView extends ConsumerStatefulWidget {
  const _TicketThreadView({
    required this.ticket,
    required this.thread,
    super.key,
  });

  final AdminTicketRow ticket;
  final SectionState<support.SupportTicketThread>? thread;

  @override
  ConsumerState<_TicketThreadView> createState() =>
      _TicketThreadViewState();
}

class _TicketThreadViewState extends ConsumerState<_TicketThreadView> {
  final _reply = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final l10n = AppLocalizations.of(context);
    final body = _reply.text.trim();
    if (body.isEmpty) {
      setState(
        () => _error = l10n.platform_admin_ticket_reply_required,
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await ref
        .read(platformAdminSectionsViewModelProvider.notifier)
        .replyToTicket(widget.ticket.id, body);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      _reply.clear();
    } else {
      setState(() => _error = l10n.platform_admin_action_error);
    }
  }

  Future<void> _setStatus(TicketStatus status) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await ref
        .read(platformAdminSectionsViewModelProvider.notifier)
        .setTicketStatus(widget.ticket.id, status);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!ok) {
        _error = AppLocalizations.of(context).platform_admin_action_error;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.appColors;
    final thread = widget.thread;
    if (thread == null || thread.section == PanelSectionState.loading) {
      return const SkeletonRows(count: 2);
    }
    if (thread.section == PanelSectionState.error) {
      return ErrorState(
        message: l10n.platform_admin_section_load_error,
        onRetry: () => ref
            .read(platformAdminSectionsViewModelProvider.notifier)
            .retryThread(widget.ticket.id),
      );
    }
    if (thread.section == PanelSectionState.comingSoon) {
      return const AdminComingSoon();
    }
    final value = thread.value!;
    final closed = value.status == support.TicketStatus.closed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (value.messages.isEmpty)
          Text(
            l10n.platform_admin_ticket_no_messages,
            style: theme.textTheme.bodySmall,
          )
        else
          for (final message in value.messages)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: message.authorKind == support.TicketAuthorKind.admin
                    ? colors.soft
                    : colors.okSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    message.authorKind == support.TicketAuthorKind.admin
                        ? l10n.platform_admin_ticket_author_admin
                        : l10n.platform_admin_ticket_author_teacher,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(message.body),
                  const SizedBox(height: 2),
                  Text(
                    formatAdminDateTime(message.createdAt),
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
        if (_error != null) ...[
          const SizedBox(height: 6),
          FormError(message: _error!),
        ],
        const SizedBox(height: 8),
        if (closed)
          AppButton(
            label: l10n.platform_admin_ticket_reopen,
            variant: AppButtonVariant.soft,
            loading: _busy,
            onPressed:
                _busy ? null : () => _setStatus(TicketStatus.inProgress),
          )
        else ...[
          AppTextArea(
            label: l10n.platform_admin_ticket_reply_label,
            controller: _reply,
            maxLines: 3,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              AppButton(
                label: l10n.platform_admin_ticket_reply_send,
                loading: _busy,
                onPressed: _busy ? null : _send,
              ),
              AppButton(
                label: l10n.platform_admin_ticket_close,
                variant: AppButtonVariant.ghost,
                onPressed: _busy
                    ? null
                    : () => _setStatus(TicketStatus.closed),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
