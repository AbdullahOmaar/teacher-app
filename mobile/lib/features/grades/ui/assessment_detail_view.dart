import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/grades/domain/models/assessment.dart';
import 'package:mister/features/grades/ui/assessment_detail_view_model.dart';
import 'package:mister/features/grades/ui/assessment_form_sheet.dart';
import 'package:mister/features/grades/ui/exam_builder_sheet.dart';
import 'package:mister/features/grades/ui/exam_sheet_sheet.dart';
import 'package:mister/features/grades/ui/grades_list_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

/// تفاصيل تقييم — مرآة AssessmentDetailPage عند 375px: شريط ملخص
/// (تقدم/ناجحون/أقل من 50% + حفظ تلقائي)، إجراءات الأسئلة وورقة
/// الامتحان والتعديل، بانر عدم تطابق المجموع وزر المزامنة (§5.7)،
/// إدخال درجات سريع بمسودات وحفظ مجمّع وزر «حفظ كل الدرجات»،
/// إرسال الدرجة لولي الأمر واتساب (§5.6)، ولوحة شرف أعلى 3.
/// فجوة مسماة: لوحة الامتحان الإلكتروني (OnlineExamPanel) سطح
/// فيتشر الامتحانات — خارج نطاق بند التفاصيل هذا.
class AssessmentDetailView extends ConsumerWidget {
  const AssessmentDetailView({required this.assessmentId, super.key});

  final String assessmentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(assessmentDetailViewModelProvider(assessmentId));
    final vm =
        ref.read(assessmentDetailViewModelProvider(assessmentId).notifier);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.shell_title_assess)),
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
    final colors = context.appColors;
    final a = data.detail.assessment;
    final vm =
        ref.read(assessmentDetailViewModelProvider(assessmentId).notifier);
    final total = data.rows.length;
    final done = data.scoredCount;
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 24),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(a.title, style: theme.textTheme.titleMedium),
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
                ],
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!(data.saving || data.flushScheduled))
                  Icon(Icons.check, size: 14, color: colors.okText),
                const SizedBox(width: 4),
                Text(
                  data.saving || data.flushScheduled
                      ? l10n.grades_saving
                      : l10n.grades_detail_auto_save_hint,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: total > 0 ? done / total : 0,
                  minHeight: 8,
                  backgroundColor: colors.soft,
                  color:
                      done >= total && total > 0 ? colors.ok : colors.primary,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              l10n.grades_detail_progress('$done/$total'),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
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
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _ActionTile(
                icon: Icons.list_alt_outlined,
                label: l10n.grades_detail_questions_btn(data.questions.length),
                onTap: () async {
                  await showExamBuilderSheet(context, assessment: a);
                  await vm.reloadQuestions();
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _ActionTile(
                icon: Icons.print_outlined,
                label: l10n.grades_exam_sheet,
                onTap: () => showExamSheetSheet(
                  context,
                  assessment: a,
                  groupName: data.detail.groupName,
                  questions: data.questions,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _ActionTile(
                icon: Icons.edit_outlined,
                label: l10n.grades_form_edit_title,
                ghost: true,
                onTap: () async {
                  await showAssessmentFormSheet(
                    context,
                    existing: a,
                    groupName: data.detail.groupName,
                  );
                  await vm.load();
                },
              ),
            ),
          ],
        ),
        if (data.maxMismatch) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: colors.warnSoft,
              border: Border.all(color: colors.warn),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.warning_amber_outlined,
                        size: 20,
                          color: colors.warnText,
                        ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.grades_detail_mismatch(
                          fmtScore(a.maxScore),
                          fmtScore(data.questionsTotal),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                AppButton(
                  label: l10n.grades_detail_sync_btn(
                    fmtScore(data.questionsTotal),
                  ),
                  variant: AppButtonVariant.soft,
                  onPressed: () async {
                    final totalPts = data.questionsTotal;
                    final error = await vm.syncMax();
                    if (!context.mounted) return;
                    showAppToast(
                      context,
                      error != null
                          ? l10n.grades_detail_sync_error
                          : l10n.grades_detail_synced(
                              fmtScore(totalPts),
                              fmtScore((totalPts / 2).roundToDouble()),
                            ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        if (data.rows.isEmpty)
          EmptyState(
            icon: Icons.people_outline,
            title: l10n.grades_detail_no_students_title,
            hint: l10n.grades_detail_no_students_hint,
          )
        else ...[
          for (final row in data.rows)
            _ScoreRow(
              key: ValueKey(row.member.studentId),
              row: row,
              assessment: a,
              onDraft: (raw) => vm.setDraft(row.member.studentId, raw),
              onBlur: () {
                if (vm.blurRow(row.member.studentId)) {
                  showAppToast(context, l10n.grades_score_must_be_number);
                }
              },
              onSend: row.effective == null
                  ? null
                  : () => _sendScore(context, vm, data, row),
            ),
          const SizedBox(height: 12),
          AppButton(
            label: data.saving
                ? l10n.grades_saving
                : data.pendingChanges > 0
                    ? l10n.grades_detail_save_all(data.pendingChanges)
                    : l10n.grades_detail_all_saved,
            icon: Icons.save_outlined,
            full: true,
            onPressed: data.saving || data.pendingChanges == 0
                ? null
                : () async {
                    final pending = data.pendingChanges;
                    final outcome = await vm.saveAll();
                    if (!context.mounted) return;
                    if (outcome.invalidDraft) {
                      showAppToast(context, l10n.grades_score_must_be_number);
                    }
                    if (outcome.errorKey == 'grades_score_above_max') {
                      showAppToast(
                        context,
                        l10n.grades_score_above_max(fmtScore(a.maxScore)),
                      );
                    } else if (outcome.errorKey != null) {
                      showAppToast(
                        context,
                        localizeAppError(
                          l10n,
                          AppError(
                            kind: AppErrorKind.unknown,
                            arbKey: outcome.errorKey!,
                          ),
                        ),
                      );
                    } else if (outcome.saved > 0) {
                      showAppToast(
                        context,
                        l10n.grades_detail_saved_count(pending),
                      );
                    }
                  },
          ),
          const SizedBox(height: 8),
          Text(l10n.grades_detail_save_help, style: theme.textTheme.bodySmall),
        ],
        if (data.honor.isNotEmpty) ...[
          const SizedBox(height: 20),
          _honorCard(context, data),
        ],
        const SizedBox(height: 20),
        AppButton(
          label: l10n.grades_form_delete_btn,
          variant: AppButtonVariant.danger,
          onPressed: () => _confirmDelete(context, ref, data),
        ),
      ],
    );
  }

  Widget _honorCard(BuildContext context, AssessmentDetailData data) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final a = data.detail.assessment;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.card,
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.emoji_events_outlined, color: colors.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.grades_detail_honor_title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton(
                onPressed: () async {
                  final lines = [
                    for (var i = 0; i < data.honor.length; i++)
                      l10n.grades_detail_honor_line(
                        data.honor[i].row.member.studentName,
                        '${data.honor[i].pct}',
                        '${i + 1}',
                      ),
                  ].join('\n');
                  try {
                    await Clipboard.setData(
                      ClipboardData(
                        text: l10n.grades_detail_honor_text(lines, a.title),
                      ),
                    );
                    if (context.mounted) {
                      showAppToast(context, l10n.grades_detail_honor_copied);
                    }
                  } catch (_) {
                    if (context.mounted) {
                      showAppToast(context, l10n.common_copy_unavailable);
                    }
                  }
                },
                child: Text(l10n.grades_detail_copy_honor),
              ),
            ],
          ),
          for (var i = 0; i < data.honor.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: i == 0 ? colors.accent : colors.soft,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${i + 1}',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: i == 0 ? colors.onPrimary : colors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(data.honor[i].row.member.studentName),
                  ),
                  Text(
                    l10n.grades_detail_honor_score(
                      fmtScore(a.maxScore),
                      '${data.honor[i].pct}',
                      fmtScore(data.honor[i].row.effective ?? 0),
                    ),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _sendScore(
    BuildContext context,
    AssessmentDetailViewModel vm,
    AssessmentDetailData data,
    ScoreRowData row,
  ) async {
    final l10n = AppLocalizations.of(context);
    final a = data.detail.assessment;
    final score = row.effective!;
    final guardian = row.guardianName ??
        l10n.attendance_guardian_fallback(
          row.member.studentName.trim().split(RegExp(r'\s+')).first,
        );
    final message = l10n.grades_score_wa_message(
      guardian,
      fmtScore(a.maxScore),
      row.member.studentName,
      '${pctOf(score, a.maxScore) ?? 0}',
      fmtScore(score),
      a.title,
    );
    final url = vm.scoreWaUrl(row, message);
    if (url == null) return;
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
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

/// صف درجة طالب — نظام سطرين كالويب (3A-697): الاسم والكود وشارة
/// النسبة، ثم حقل الدرجة وإجراء إرسال واتساب على ارتفاع واحد.
class _ScoreRow extends StatefulWidget {
  const _ScoreRow({
    required this.row,
    required this.assessment,
    required this.onDraft,
    required this.onBlur,
    required this.onSend,
    super.key,
  });

  final ScoreRowData row;
  final Assessment assessment;
  final ValueChanged<String> onDraft;
  final VoidCallback onBlur;
  final VoidCallback? onSend;

  @override
  State<_ScoreRow> createState() => _ScoreRowState();
}

class _ScoreRowState extends State<_ScoreRow> {
  late final TextEditingController _controller;
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.row.raw);
    _focus.addListener(() {
      if (!_focus.hasFocus) widget.onBlur();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final row = widget.row;
    final a = widget.assessment;
    final pct =
        row.effective == null ? null : pctOf(row.effective!, a.maxScore);
    final tone = pctTone(pct, a);
    final hasError = row.invalid || row.failedKey != null;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: colors.card,
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  row.member.studentName,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 8),
              AppBadge(
                  label: row.member.studentCode,
                    tone: AppBadgeTone.neutral,
                  ),
              const SizedBox(width: 8),
              AppBadge(
                label: pct == null ? '—' : '$pct%',
                tone: switch (tone) {
                  PctTone.ok => AppBadgeTone.ok,
                  PctTone.warn => AppBadgeTone.warn,
                  PctTone.bad => AppBadgeTone.bad,
                  PctTone.none => AppBadgeTone.neutral,
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              SizedBox(
                width: 92,
                child: TextField(
                  controller: _controller,
                  focusNode: _focus,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  textInputAction: TextInputAction.next,
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(
                    hintText: l10n
                        .grades_detail_score_placeholder(fmtScore(a.maxScore)),
                    isDense: true,
                    enabledBorder: hasError
                        ? OutlineInputBorder(
                            borderSide: BorderSide(color: colors.bad),
                          )
                        : null,
                  ),
                  onChanged: widget.onDraft,
                  onSubmitted: (_) => FocusScope.of(context).nextFocus(),
                ),
              ),
              const SizedBox(width: 8),
              if (widget.onSend != null && row.guardianPhone != null)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: widget.onSend,
                    icon: const Icon(Icons.chat_bubble_outline, size: 16),
                    label: Text(l10n.grades_detail_send_score),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: colors.okText,
                      side: BorderSide(color: colors.ok),
                      minimumSize: const Size(0, 44),
                    ),
                  ),
                )
              else if (row.effective != null)
                Expanded(
                  child: Text(
                    l10n.grades_detail_no_contact,
                    style: TextStyle(color: colors.muted, fontSize: 12),
                  ),
                ),
            ],
          ),
          if (row.failedKey == 'grades_score_above_max')
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                l10n.grades_score_above_max(fmtScore(a.maxScore)),
                style: TextStyle(
                  color: colors.badText,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          else if (row.failedKey != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                localizeAppError(
                  l10n,
                  AppError(kind: AppErrorKind.unknown, arbKey: row.failedKey!),
                ),
                style: TextStyle(
                  color: colors.badText,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          else if (row.invalid)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                l10n.grades_score_must_be_number,
                style: TextStyle(
                  color: colors.badText,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// خلية إجراء متساوية — مرآة ActionTile في الويب (أيقونة فوق تسمية).
class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.ghost = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool ghost;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Material(
      color: ghost ? Colors.transparent : colors.soft,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: colors.primary),
              const SizedBox(height: 4),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: colors.primaryDark,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
