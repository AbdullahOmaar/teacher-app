import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_avatar.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/list_row.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/grades/domain/models/assessment.dart';
import 'package:mister/features/grades/ui/assessment_detail_view_model.dart';
import 'package:mister/features/grades/ui/assessment_form_sheet.dart';
import 'package:mister/features/grades/ui/grades_list_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// تفاصيل تقييم (F2-T2) — إدخال درجات يدوي لكل طالب من roster
/// مجموعة التقييم: الحفظ عند إرسال الحقل، ومسح الحقل يمسح الدرجة
/// (نمط الويب). التعديل من ورقة النموذج والحذف بتأكيد خطر.
class AssessmentDetailView extends ConsumerWidget {
  const AssessmentDetailView({required this.assessmentId, super.key});

  final String assessmentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(assessmentDetailViewModelProvider(assessmentId));
    final vm = ref.read(assessmentDetailViewModelProvider(assessmentId).notifier);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.shell_title_assess),
        actions: [
          if (state is UiData<AssessmentDetailData>)
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: l10n.grades_form_edit_title,
              onPressed: () => showAssessmentFormSheet(
                context,
                existing: state.value.detail.assessment,
                groupName: state.value.detail.groupName,
              ),
            ),
        ],
      ),
      body: switch (state) {
        UiLoading<AssessmentDetailData>() ||
        UiInitial<AssessmentDetailData>() =>
          const LoadingState(),
        UiError<AssessmentDetailData>(:final error) => Center(
            child: ErrorState(
              message: localizeAppError(l10n, error),
              onRetry: vm.load,
            ),
          ),
        UiData<AssessmentDetailData>(:final value) =>
          _body(context, ref, value),
      },
    );
  }

  Widget _body(BuildContext context, WidgetRef ref, AssessmentDetailData data) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final a = data.detail.assessment;
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 24),
      children: [
        Text(
          a.title,
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        Text(
          l10n.grades_detail_summary_line(
            a.assessDate,
            data.detail.groupName,
            fmtScore(a.maxScore),
            fmtScore(a.passScore),
            a.type == AssessmentType.exam
                ? l10n.grades_type_exam
                : l10n.grades_type_homework,
          ),
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            AppBadge(
              label: l10n.grades_detail_progress('${data.scoredCount}'),
              tone: AppBadgeTone.primary,
            ),
            AppBadge(
              label: l10n.grades_detail_passed(data.passedCount),
              tone: AppBadgeTone.ok,
            ),
            AppBadge(
              label: l10n.grades_detail_below50(data.below50Count),
              tone: AppBadgeTone.bad,
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          l10n.grades_detail_auto_save_hint,
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        if (data.rows.isEmpty)
          EmptyState(
            icon: Icons.people_outline,
            title: l10n.grades_detail_no_students_title,
            hint: l10n.grades_detail_no_students_hint,
          )
        else
          for (final row in data.rows)
            _ScoreRow(
              key: ValueKey('${row.member.studentId}-${row.score?.score}'),
              row: row,
              maxScore: a.maxScore,
              assessment: a,
              onSave: (score) async {
                final error = await ref
                    .read(
                      assessmentDetailViewModelProvider(assessmentId).notifier,
                    )
                    .saveScore(row.member.studentId, score);
                if (!context.mounted) return;
                if (error != null) {
                  showAppToast(context, localizeAppError(l10n, error));
                }
              },
            ),
        const SizedBox(height: 20),
        AppButton(
          label: l10n.grades_form_delete_btn,
          variant: AppButtonVariant.danger,
          onPressed: () => _confirmDelete(context, ref, data),
        ),
      ],
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    AssessmentDetailData data,
  ) async {
    final l10n = AppLocalizations.of(context);
    final a = data.detail.assessment;
    final confirmed = await showDangerConfirmSheet(
      context,
      title: l10n.grades_form_delete_btn,
      lines: [l10n.grades_form_delete_confirm(a.title)],
      confirmLabel: l10n.grades_builder_delete,
    );
    if (!confirmed || !context.mounted) return;
    final error = await ref
        .read(assessmentDetailViewModelProvider(assessmentId).notifier)
        .deleteAssessment();
    if (!context.mounted) return;
    if (error != null) {
      showAppToast(context, localizeAppError(l10n, error));
      return;
    }
    ref.invalidate(gradesListViewModelProvider);
    context.pop();
  }
}

/// صف إدخال درجة طالب: حقل رقمي ضيق + شارة النسبة بلونها (pctTone).
class _ScoreRow extends StatefulWidget {
  const _ScoreRow({
    required this.row,
    required this.maxScore,
    required this.assessment,
    required this.onSave,
    super.key,
  });

  final ScoreRowData row;
  final double maxScore;
  final Assessment assessment;
  final Future<void> Function(double? score) onSave;

  @override
  State<_ScoreRow> createState() => _ScoreRowState();
}

class _ScoreRowState extends State<_ScoreRow> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    final score = widget.row.score;
    _controller = TextEditingController(
      text: score == null ? '' : fmtScore(score.score),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final l10n = AppLocalizations.of(context);
    final text = _controller.text.trim();
    if (text.isEmpty) {
      // مسح الحقل = مسح الدرجة (حذف الصف في الويب).
      if (widget.row.score != null) widget.onSave(null);
      return;
    }
    final value = double.tryParse(text);
    // تحقق العميل (v2.2): رقم غير صالح أو سالب ← المفتاح العام؛
    // فوق النهائية ← grades_score_above_max (مع {max}).
    if (value == null || value < 0) {
      setState(() => _error = l10n.grades_score_must_be_number);
      return;
    }
    if (value > widget.maxScore) {
      setState(
        () => _error =
            l10n.grades_score_above_max(fmtScore(widget.maxScore)),
      );
      return;
    }
    setState(() => _error = null);
    if (value != widget.row.score?.score) widget.onSave(value);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final score = widget.row.score;
    final pct = score == null ? null : pctOf(score.score, widget.maxScore);
    final tone = pctTone(pct, widget.assessment);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppListRow(
          leading: AppAvatar(name: widget.row.member.studentName),
          title: widget.row.member.studentName,
          subtitle: widget.row.member.studentCode,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (score != null)
                AppBadge(
                  label: '${pct ?? 0}%',
                  tone: switch (tone) {
                    PctTone.ok => AppBadgeTone.ok,
                    PctTone.warn => AppBadgeTone.warn,
                    PctTone.bad => AppBadgeTone.bad,
                    PctTone.none => AppBadgeTone.neutral,
                  },
                ),
              const SizedBox(width: 8),
              SizedBox(
                width: 84,
                child: TextField(
                  controller: _controller,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  textAlign: TextAlign.center,
                  decoration: InputDecoration(
                    hintText:
                        l10n.grades_detail_score_placeholder(fmtScore(widget.maxScore)),
                    isDense: true,
                  ),
                  onSubmitted: (_) => _submit(),
                ),
              ),
            ],
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 16, bottom: 6),
            child: Text(
              _error!,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: colors.bad),
            ),
          ),
      ],
    );
  }
}
