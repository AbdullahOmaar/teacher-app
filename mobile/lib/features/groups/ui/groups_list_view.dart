import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_chip.dart';
import 'package:mister/core/widgets/app_fab.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/groups/domain/group_slots.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/groups/ui/group_form_sheet.dart';
import 'package:mister/features/groups/ui/group_shared_widgets.dart';
import 'package:mister/features/groups/ui/groups_list_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شاشة المجموعات — مرآة `GroupsPage.tsx`: بطاقة لكل مجموعة
/// (مساعد في سطر مستقل تحت الاسم، فوترة · سعر · كل موعد بيوم/وقت/
/// مدة · قاعة، شريط سعة بالنسبة)، فلتر نشطة/مؤرشفة عند وجود
/// مجموعات، بطاقة «لا صلاحية» لمساعد بلا صلاحية تشغيلية، وزر
/// إنشاء بمفتاح إدارة المجموعات. عدّ/تسمية «طالب نشط» نقطة ربط
/// PR #374 — المصدر الحالي كما main.
class GroupsListView extends ConsumerStatefulWidget {
  const GroupsListView({super.key});

  @override
  ConsumerState<GroupsListView> createState() => _GroupsListViewState();
}

class _GroupsListViewState extends ConsumerState<GroupsListView> {
  bool _showArchived = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(groupsListViewModelProvider);
    final vm = ref.read(groupsListViewModelProvider.notifier);
    final data = switch (state) {
      UiData<GroupsData>(:final value) => value,
      _ => null,
    };
    final canManage = data?.access.canManageGroups ?? false;
    return Scaffold(
      body: switch (state) {
        UiLoading<GroupsData>() ||
        UiInitial<GroupsData>() =>
          const LoadingState(),
        UiError<GroupsData>(:final error) => Center(
            child: ErrorState(
              message: localizeAppError(l10n, error),
              onRetry: vm.load,
            ),
          ),
        UiData<GroupsData>(:final value) => _body(context, value),
      },
      floatingActionButton: canManage
          ? AppFab(
              icon: Icons.add,
              label: l10n.groups_form_create_title,
              tooltip: l10n.groups_fab_aria,
              onPressed: () => _openCreate(context, data!.groups),
            )
          : null,
    );
  }

  Future<void> _openCreate(BuildContext context, List<Group> groups) async {
    // الويب بلا توست عند إنشاء مجموعة — الحفظ يغلق الورقة فقط.
    await showGroupFormSheet(context, groups: groups);
  }

  Widget _body(BuildContext context, GroupsData data) {
    final l10n = AppLocalizations.of(context);
    // مساعد بلا أي صلاحية تشغيلية: بطاقة صلاحية صريحة (RLS حقيقي)
    // بدل حالة الفراغ المضللة — كما الويب.
    if (data.access.isAssistant && !data.access.canReadOperational) {
      return Center(
        child: EmptyState(
          icon: Icons.lock_outline,
          title: l10n.groups_no_permission_title,
          hint: l10n.groups_no_permission_body,
        ),
      );
    }
    final visible = data.groups
        .where(
          (g) => _showArchived ? g.archivedAt != null : g.archivedAt == null,
        )
        .toList();
    final hasArchived = data.groups.any((g) => g.archivedAt != null);
    return Column(
      children: [
        if (data.groups.isNotEmpty)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 4),
            child: AppChipRow(
              children: [
                AppChip(
                  label: l10n.groups_filter_active,
                  selected: !_showArchived,
                  onSelected: (_) => setState(() => _showArchived = false),
                ),
                AppChip(
                  label: l10n.groups_filter_archived,
                  selected: _showArchived,
                  onSelected: (_) => setState(() => _showArchived = true),
                ),
              ],
            ),
          ),
        Expanded(
          child: data.groups.isEmpty
              ? EmptyState(
                  icon: Icons.groups_outlined,
                  title: l10n.groups_list_empty_title,
                  hint: l10n.groups_list_empty_hint,
                  actionLabel: data.access.canManageGroups
                      ? l10n.groups_list_empty_action
                      : null,
                  onAction: data.access.canManageGroups
                      ? () => _openCreate(context, data.groups)
                      : null,
                )
              : visible.isEmpty
                  ? EmptyState(
                      icon: Icons.groups_outlined,
                      title: _showArchived
                          ? l10n.groups_list_empty_archived_title
                          : l10n.groups_list_empty_active_title,
                      hint: _showArchived
                          ? l10n.groups_list_empty_archived_hint
                          : hasArchived
                              ? l10n.groups_list_empty_active_hint
                              : null,
                    )
                  : RefreshIndicator(
                      onRefresh:
                          ref.read(groupsListViewModelProvider.notifier).load,
                      child: ListView(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          16,
                          12,
                          16,
                          88,
                        ),
                        children: [
                          for (final g in visible) ...[
                            _groupCard(context, data, g),
                            const SizedBox(height: 12),
                          ],
                        ],
                      ),
                    ),
        ),
      ],
    );
  }

  Widget _groupCard(BuildContext context, GroupsData data, Group g) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.appColors;
    final enrolled = data.enrolledOf(g.id);
    final archived = g.archivedAt != null;
    final assistant = displayAssistantName(g.assistantName ?? '');
    final meta = [
      billingTypeLabel(l10n, g.billingType),
      formatMoney(l10n, g.price),
      for (final s in g.slots)
        '${weekdayFullName(l10n, s.day)} ${formatTimeOfDay(s.startTime)} '
            '${l10n.groups_list_duration('${s.durationMinutes}')}',
      if (g.room != null && g.room!.isNotEmpty) g.room!,
    ].join(' · ');
    return Opacity(
      opacity: archived ? 0.7 : 1,
      child: AppCard(
        padding: const EdgeInsets.all(8),
        onTap: () => context.push('/groups/${g.id}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: colors.soft,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.groups_outlined,
                      size: 20, color: colors.primary,),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              g.name,
                              style: theme.textTheme.bodyLarge
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          if (archived) ...[
                            const SizedBox(width: 12),
                            AppBadge(
                              label: l10n.groups_badge_archived,
                              tone: AppBadgeTone.warn,
                            ),
                          ],
                        ],
                      ),
                      if (assistant.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: colors.soft,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            l10n.groups_detail_assistant(assistant),
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: colors.primary,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              meta,
              style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
            ),
            const SizedBox(height: 8),
            if (g.capacity != null)
              GroupCapacityBar(
                // ترتيب وسائط gen-l10n أبجدي: (capacity, count).
                label: l10n.groups_list_capacity_count(
                  '${g.capacity}',
                  enrolled,
                ),
                count: enrolled,
                capacity: g.capacity!,
              )
            else
              Text(
                l10n.groups_list_enrolled_count(enrolled),
                style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
              ),
          ],
        ),
      ),
    );
  }
}
