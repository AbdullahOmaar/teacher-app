import 'package:mister/core/error/app_error.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/widgets/app_avatar.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/groups/ui/group_waitlist_form_sheet.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/features/groups/ui/group_waitlist_view_model.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:mister/l10n/app_localizations.dart';

/// 4-7 قائمة انتظار مجموعة — منتظرون مرتّبون + فعل ترقية لطالب.
class GroupWaitlistView extends ConsumerWidget {
  const GroupWaitlistView({required this.groupId, super.key});

  final String groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final provider = groupWaitlistViewModelProvider(groupId);
    final state = ref.watch(provider);
    final vm = ref.read(provider.notifier);

    return switch (state) {
      UiLoading<GroupWaitlistData>() ||
      UiInitial<GroupWaitlistData>() =>
        const LoadingState(),
      UiError<GroupWaitlistData>(:final error) => Center(
          child: ErrorState(
            message: localizeAppError(l10n, error),
            onRetry: vm.load,
          ),
        ),
      UiData<GroupWaitlistData>(:final value) => _body(context, ref, value),
    };
  }

  Widget _body(BuildContext context, WidgetRef ref, GroupWaitlistData data) {
    final l10n = AppLocalizations.of(context);
    final archived = data.group?.archivedAt != null;
    final addButton = archived
        ? null
        : AppButton(
            label: l10n.groups_wl_add_btn,
            icon: Icons.hourglass_empty,
            full: true,
            onPressed: () async {
              final saved = await showWaitlistFormSheet(
                context,
                groupId: groupId,
              );
              if (saved == true) {
                ref.invalidate(groupWaitlistViewModelProvider(groupId));
              }
            },
          );
    if (data.entries.isEmpty) {
      return ListView(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 24),
        children: [
          EmptyState(
            icon: Icons.hourglass_empty,
            title: l10n.groups_waitlist_title(0),
            hint: l10n.groups_waitlist_empty,
          ),
          if (addButton != null) ...[
            const SizedBox(height: 16),
            addButton,
          ],
        ],
      );
    }
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 24),
      children: [
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < data.entries.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                _entryRow(context, ref, data.entries[i]),
              ],
            ],
          ),
        ),
        if (addButton != null) ...[
          const SizedBox(height: 16),
          addButton,
        ],
        if (archived) ...[
          const SizedBox(height: 12),
          Text(
            l10n.groups_wl_archived_note,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }

  Widget _entryRow(BuildContext context, WidgetRef ref, GroupWaitlist entry) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppAvatar(name: entry.name),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      entry.name,
                      style: theme.textTheme.bodyLarge
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    if (entry.source == 'booking_page')
                      AppBadge(
                        label: l10n.groups_wl_source_booking,
                        tone: AppBadgeTone.primary,
                      ),
                    if (entry.wantsTrial)
                      AppBadge(
                        label: l10n.groups_wl_wants_trial,
                        tone: AppBadgeTone.warn,
                      ),
                  ],
                ),
                if (entry.note != null && entry.note!.isNotEmpty)
                  Text(
                    entry.note!,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: colors.muted),
                  ),
                if (entry.phone != null && entry.phone!.isNotEmpty)
                  InkWell(
                    onTap: () => launchUrl(Uri.parse('tel:${entry.phone}')),
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        entry.phone!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(Icons.check, size: 19, color: colors.okText),
            tooltip: l10n.groups_wl_accept_btn,
            onPressed: () async {
              final error = await ref
                  .read(groupWaitlistViewModelProvider(groupId).notifier)
                  .accept(
                    entry,
                    trialNote: l10n.groups_api_trial_note,
                    bookingNote: entry.note == null
                        ? null
                        : l10n.groups_api_booking_note(entry.note!),
                  );
              if (!context.mounted) return;
              if (error != null) {
                showAppToast(context, l10n.groups_wl_accept_error);
              } else {
                showAppSuccessToast(
                  context,
                  l10n.groups_wl_accepted_toast(entry.name),
                );
              }
            },
          ),
          IconButton(
            icon: Icon(Icons.delete_outline, size: 19, color: colors.badText),
            tooltip: l10n.groups_wl_delete_btn,
            onPressed: () async {
              final error = await ref
                  .read(groupWaitlistViewModelProvider(groupId).notifier)
                  .delete(entry.id);
              if (!context.mounted) return;
              if (error != null) {
                showAppToast(context, l10n.groups_wl_remove_error);
              } else {
                showAppSuccessToast(
                  context,
                  l10n.groups_wl_removed_toast(entry.name),
                );
              }
            },
          ),
        ],
      ),
    );
  }
}
