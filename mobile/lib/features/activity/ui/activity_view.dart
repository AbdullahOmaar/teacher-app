import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/widgets/app_avatar.dart';
import 'package:mister/core/widgets/app_chip.dart';
import 'package:mister/core/widgets/list_row.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/activity/domain/models/activity.dart';
import 'package:mister/features/activity/ui/activity_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// سجل النشاط (F2-T2) — قائمة زمنية للقراءة فقط (الأحدث أولًا)
/// + تصفية محلية بالفاعل. تسمية الحدث من مفاتيح activity_event_*؛
/// حدثان من الويب بلا مفتاح في ARB الموبايل (member_suspended /
/// member_reactivated — فجوة مُبلَّغة) فيظهر صفّهما بلا تسمية حدث.
class ActivityView extends ConsumerStatefulWidget {
  const ActivityView({super.key});

  @override
  ConsumerState<ActivityView> createState() => _ActivityViewState();
}

class _ActivityViewState extends ConsumerState<ActivityView> {
  String? _actorFilter;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(activityViewModelProvider);
    final vm = ref.read(activityViewModelProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.activity_page_title)),
      body: switch (state) {
        UiLoading<ActivityData>() || UiInitial<ActivityData>() =>
          const LoadingState(),
        UiError<ActivityData>(:final error) => Center(
            child: ErrorState(
              message: localizeAppError(l10n, error),
              onRetry: vm.load,
            ),
          ),
        UiData<ActivityData>(:final value) => _body(context, value),
      },
    );
  }

  Widget _body(BuildContext context, ActivityData data) {
    final l10n = AppLocalizations.of(context);
    final visible = _actorFilter == null
        ? data.items
        : data.items.where((i) => i.actorId == _actorFilter).toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 4),
          child: AppChipRow(
            children: [
              AppChip(
                label: l10n.activity_page_all_actors,
                selected: _actorFilter == null,
                onSelected: (_) => setState(() => _actorFilter = null),
              ),
              for (final actor in data.actors)
                AppChip(
                  label: actor.name,
                  selected: _actorFilter == actor.id,
                  onSelected: (sel) =>
                      setState(() => _actorFilter = sel ? actor.id : null),
                ),
            ],
          ),
        ),
        Expanded(
          child: data.items.isEmpty
              ? EmptyState(
                  icon: Icons.history,
                  title: l10n.activity_page_empty_title,
                  hint: l10n.activity_page_empty_hint,
                )
              : visible.isEmpty
                  ? EmptyState(
                      icon: Icons.filter_alt_off_outlined,
                      title: l10n.activity_page_empty_filtered_title,
                      hint: l10n.activity_page_empty_filtered_hint,
                    )
                  : RefreshIndicator(
                      onRefresh:
                          ref.read(activityViewModelProvider.notifier).load,
                      child: ListView(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          16,
                          8,
                          16,
                          24,
                        ),
                        children: [
                          for (final item in visible) _row(context, item),
                        ],
                      ),
                    ),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, ActivityLogItem item) {
    final l10n = AppLocalizations.of(context);
    final label = _eventLabel(l10n, item.eventType);
    final role = item.actorRole == ActivityActorRole.assistant
        ? l10n.activity_role_assistant
        : l10n.activity_role_owner;
    return AppListRow(
      leading: AppAvatar(name: item.actorName ?? ''),
      title: label ?? item.entityLabel ?? item.actorName ?? '',
      subtitle: [
        if (label != null && item.entityLabel != null) item.entityLabel!,
        if (item.actorName != null) '${item.actorName} · $role',
        _formatTime(item.createdAt),
      ].join(' · '),
    );
  }

  String _formatTime(DateTime at) {
    final d = '${at.year}-${_two(at.month)}-${_two(at.day)}';
    final t = '${_two(at.hour)}:${_two(at.minute)}';
    return '$d · $t';
  }

  String _two(int n) => n.toString().padLeft(2, '0');

  /// تسمية الحدث — 19 من 21 قيمة ActivityEventType في الويب
  /// (types/database.ts) لها مفتاح؛ القيمتان الباقيتان
  /// (member_suspended / member_reactivated) تعيدان null.
  String? _eventLabel(AppLocalizations l10n, String eventType) {
    return switch (eventType) {
      'payment_created' => l10n.activity_event_payment_created,
      'payment_voided' => l10n.activity_event_payment_voided,
      'invoice_created' => l10n.activity_event_invoice_created,
      'invoices_generated' => l10n.activity_event_invoices_generated,
      'attendance_saved' => l10n.activity_event_attendance_saved,
      'member_invited' => l10n.activity_event_member_invited,
      'member_joined' => l10n.activity_event_member_joined,
      'member_removed' => l10n.activity_event_member_removed,
      'member_invite_cancelled' =>
        l10n.activity_event_member_invite_cancelled,
      'member_permissions_updated' =>
        l10n.activity_event_member_permissions_updated,
      'proof_approved' => l10n.activity_event_proof_approved,
      'proof_rejected' => l10n.activity_event_proof_rejected,
      'student_deleted' => l10n.activity_event_student_deleted,
      'student_archived' => l10n.activity_event_student_archived,
      'student_unarchived' => l10n.activity_event_student_unarchived,
      'group_deleted' => l10n.activity_event_group_deleted,
      'group_archived' => l10n.activity_event_group_archived,
      'group_unarchived' => l10n.activity_event_group_unarchived,
      'cashbox_closed' => l10n.activity_event_cashbox_closed,
      _ => null,
    };
  }
}
