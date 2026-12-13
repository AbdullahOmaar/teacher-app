import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_chip.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/features/finance/printing/document_print_service.dart';
import 'package:mister/features/grades/domain/models/assessment.dart';
import 'package:mister/features/grades/domain/models/question.dart';
import 'package:mister/l10n/app_localizations.dart';

/// يعرض ورقة الامتحان — مرآة ExamSheetSheet في الويب (§4 + §6.8).
Future<void> showExamSheetSheet(
  BuildContext context, {
  required Assessment assessment,
  required String groupName,
  required List<AssessmentQuestion> questions,
}) {
  return showAppSheet<void>(
    context,
    child: ExamSheetSheet(
      assessment: assessment,
      groupName: groupName,
      questions: questions,
    ),
  );
}

/// ورقة الامتحان: مبدّل «نسخة الطالب»/«نموذج الإجابة»، منطقة طباعة
/// بيضاء دائمًا (ترويسة عنوان/مجموعة/نهائية/تاريخ، سطر اسم الطالب
/// والكود، أسئلة مرقمة بدرجاتها واختيارات أ/ب/ج/د أو سطر إجابة
/// منقّط للمقالي، وإجابات خضراء في نموذج الإجابة) وطباعة عبر حوار
/// طباعة النظام (نفس خدمة طباعة الفاتورة F3-T15).
/// فجوة مسماة: هوية السنتر البيضاء وخط طباعة المستندات من الإعدادات
/// (useBrandIdentity/usePrintFont في الويب) بلا سطح فلاتر بعد.
class ExamSheetSheet extends ConsumerStatefulWidget {
  const ExamSheetSheet({
    required this.assessment,
    required this.groupName,
    required this.questions,
    super.key,
  });

  final Assessment assessment;
  final String groupName;
  final List<AssessmentQuestion> questions;

  @override
  ConsumerState<ExamSheetSheet> createState() => _ExamSheetSheetState();
}

class _ExamSheetSheetState extends ConsumerState<ExamSheetSheet> {
  bool _showAnswers = false;
  bool _printing = false;
  final _boundaryKey = GlobalKey();

  Future<void> _print() async {
    final l10n = AppLocalizations.of(context);
    setState(() => _printing = true);
    final ok = await ref.read(documentPrintServiceProvider).printCaptured(
          _boundaryKey,
          paper: PrintPaper.a4,
          documentName: widget.assessment.title,
        );
    if (!mounted) return;
    setState(() => _printing = false);
    if (!ok) showAppToast(context, l10n.grades_detail_sync_error);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final a = widget.assessment;
    final letters = [
      l10n.grades_option_letter_a,
      l10n.grades_option_letter_b,
      l10n.grades_option_letter_c,
      l10n.grades_option_letter_d,
    ];
    return AppSheetScaffold(
      title: l10n.grades_exam_sheet,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppChipRow(
            children: [
              AppChip(
                label: l10n.grades_sheet_student_copy,
                selected: !_showAnswers,
                onSelected: (_) => setState(() => _showAnswers = false),
              ),
              AppChip(
                label: l10n.grades_sheet_answer_copy,
                selected: _showAnswers,
                onSelected: (_) => setState(() => _showAnswers = true),
              ),
            ],
          ),
          const SizedBox(height: 12),
          RepaintBoundary(
            key: _boundaryKey,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: colors.card,
                border: Border.all(color: colors.border),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${a.title} · ${widget.groupName}',
                    style: TextStyle(color: colors.muted, fontSize: 13.5),
                  ),
                  Text(
                    l10n.grades_sheet_meta(a.assessDate, fmtScore(a.maxScore)),
                    style: TextStyle(color: colors.muted, fontSize: 13.5),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('${l10n.grades_sheet_student_name} ……………………'),
                      Text('${l10n.grades_sheet_code} …………'),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (widget.questions.isEmpty)
                    Text(
                      l10n.grades_sheet_empty,
                      style: TextStyle(color: colors.muted),
                    )
                  else
                    for (var i = 0; i < widget.questions.length; i++)
                      _question(context, widget.questions[i], i, letters),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          AppButton(
            label: l10n.grades_sheet_print,
            icon: Icons.print_outlined,
            full: true,
            loading: _printing,
            onPressed: widget.questions.isEmpty || _printing ? null : _print,
          ),
          const SizedBox(height: 8),
          AppButton(
            label: l10n.common_close,
            variant: AppButtonVariant.ghost,
            full: true,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Widget _question(
    BuildContext context,
    AssessmentQuestion q,
    int index,
    List<String> letters,
  ) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              text: l10n.grades_builder_question_label("${index + 1}", q.text),
              style: const TextStyle(fontWeight: FontWeight.w700),
              children: [
                TextSpan(
                  text: l10n.grades_sheet_points_suffix(fmtScore(q.points)),
                  style: TextStyle(
                    color: colors.muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          if (q.type == QuestionType.mcq &&
              q.options != null &&
              q.options!.isNotEmpty)
            Wrap(
              spacing: 16,
              runSpacing: 4,
              children: [
                for (var j = 0; j < q.options!.length; j++)
                  SizedBox(
                    width: 140,
                    child: Text('${letters[j]}) ${q.options![j]}'),
                  ),
              ],
            )
          else
            Container(
              height: 24,
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: colors.border, width: 1),
                ),
              ),
            ),
          if (_showAnswers && q.correctAnswer != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  Icon(Icons.check, size: 16, color: colors.okText),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      l10n.grades_builder_answer_line(q.correctAnswer!),
                      style: TextStyle(
                        color: colors.okText,
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
