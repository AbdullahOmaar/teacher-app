import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_chip.dart';
import 'package:mister/core/widgets/app_fab.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/grades/domain/models/assessment.dart';
import 'package:mister/features/grades/ui/assessment_form_sheet.dart';
import 'package:mister/features/grades/ui/grades_list_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// قائمة التقييمات (F2-T2) — بطاقات بإحصاءات الويب (مسجلة/متوسط/أسئلة)
/// + تصفية بالمجموعة + إنشاء من الزر العائم.
class GradesListView extends ConsumerStatefulWidget {
  const GradesListView({super.key});

  @override
  ConsumerState<GradesListView> createState() => _GradesListViewState();
}

class _GradesListViewState extends ConsumerState<GradesListView> {
  String? _groupFilter;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(gradesListViewModelProvider);
    final vm = ref.read(gradesListViewModelProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.shell_title_grades)),
      body: switch (state) {
        UiLoading<GradesData>() ||
        UiInitial<GradesData>() =>
          const LoadingState(),
        UiError<GradesData>(:final error) => Center(
            child: ErrorState(
              message: localizeAppError(l10n, error),
              onRetry: vm.load,
            ),
          ),
        UiData<GradesData>(:final value) => _body(context, value),
      },
      floatingActionButton: AppFab(
        icon: Icons.add,
        tooltip: l10n.grades_fab_aria,
        label: l10n.grades_fab_label,
        onPressed: () async {
          final saved = await showAssessmentFormSheet(context);
          if (saved == true && context.mounted) {
            showAppSuccessToast(context, l10n.grades_form_create_title);
          }
        },
      ),
    );
  }

  Widget _body(BuildContext context, GradesData data) {
    final l10n = AppLocalizations.of(context);
    final visible = _groupFilter == null
        ? data.items
        : data.items.where((a) => a.groupId == _groupFilter).toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 4),
          child: AppChipRow(
            children: [
              AppChip(
                label: l10n.grades_all_groups,
                selected: _groupFilter == null,
                onSelected: (_) => setState(() => _groupFilter = null),
              ),
              for (final g in data.groups)
                AppChip(
                  label: g.name,
                  selected: _groupFilter == g.id,
                  onSelected: (sel) =>
                      setState(() => _groupFilter = sel ? g.id : null),
                ),
            ],
          ),
        ),
        Expanded(
          child: data.items.isEmpty
              ? EmptyState(
                  icon: Icons.assignment_outlined,
                  title: l10n.grades_empty_none_title,
                  hint: l10n.grades_empty_none_hint,
                )
              : visible.isEmpty
                  ? EmptyState(
                      icon: Icons.filter_alt_off_outlined,
                      title: l10n.grades_empty_filtered_title,
                      hint: l10n.grades_empty_filtered_hint,
                    )
                  : RefreshIndicator(
                      onRefresh:
                          ref.read(gradesListViewModelProvider.notifier).load,
                      child: ListView(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          16,
                          12,
                          16,
                          88,
                        ),
                        children: [
                          for (final a in visible) ...[
                            _card(context, a),
                            const SizedBox(height: 12),
                          ],
                        ],
                      ),
                    ),
        ),
      ],
    );
  }

  Widget _card(BuildContext context, AssessmentListItem a) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return AppCard(
      onTap: () => context.push('/grades/${a.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  a.title,
                  style: theme.textTheme.bodyLarge
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              AppBadge(
                label: a.type == AssessmentType.exam
                    ? l10n.grades_type_exam
                    : l10n.grades_type_homework,
                tone: AppBadgeTone.primary,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            l10n.grades_card_meta(
                  a.assessDate,
                  a.groupName,
                  fmtScore(a.maxScore),
                  a.type == AssessmentType.exam
                      ? l10n.grades_type_exam
                      : l10n.grades_type_homework,
                ) +
                (a.questionsCount > 0
                    ? l10n.grades_card_questions_suffix(a.questionsCount)
                    : ''),
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 6),
          Text(
            a.scoredCount == 0
                ? l10n.grades_card_no_scores
                : '${l10n.grades_card_scored(a.scoredCount)}'
                    '${a.avgPct != null ? ' · ${l10n.grades_card_avg('${a.avgPct}')}' : ''}',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
