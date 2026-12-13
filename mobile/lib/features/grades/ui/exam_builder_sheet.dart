import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/features/grades/domain/models/assessment.dart';
import 'package:mister/features/grades/domain/models/question.dart';
import 'package:mister/l10n/app_localizations.dart';

/// يعرض بانِي أسئلة التقييم — مرآة ExamBuilderSheet في الويب.
Future<void> showExamBuilderSheet(
  BuildContext context, {
  required Assessment assessment,
}) {
  return showAppSheet<void>(
    context,
    child: ExamBuilderSheet(assessment: assessment),
  );
}

/// بنك الأسئلة الأساسي (§4 مودال examBuilder): نموذج إضافة/تعديل
/// سؤال (mcq/essay، حتى 4 اختيارات تُتجاهل الفارغة، إجابة صحيحة/
/// نموذجية، درجة افتراضي 1) + قائمة الأسئلة بتعديل في المكان
/// وحذف فوري + مجموع الدرجات مقابل النهائية.
class ExamBuilderSheet extends ConsumerStatefulWidget {
  const ExamBuilderSheet({required this.assessment, super.key});

  final Assessment assessment;

  @override
  ConsumerState<ExamBuilderSheet> createState() => _ExamBuilderSheetState();
}

class _ExamBuilderSheetState extends ConsumerState<ExamBuilderSheet> {
  QuestionType _type = QuestionType.mcq;
  final _text = TextEditingController();
  final _opts = List.generate(4, (_) => TextEditingController());
  final _ans = TextEditingController();
  final _pts = TextEditingController(text: '1');
  AssessmentQuestion? _editing;
  List<AssessmentQuestion>? _questions;
  String? _loadError;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  @override
  void dispose() {
    _text.dispose();
    for (final c in _opts) {
      c.dispose();
    }
    _ans.dispose();
    _pts.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final questions = await ref
          .read(gradesRepositoryProvider)
          .questions(teacherId, widget.assessment.id);
      if (!mounted) return;
      setState(() => _questions = questions);
    } on AppError catch (e) {
      if (!mounted) return;
      setState(() => _loadError = e.arbKey);
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadError = 'common_unexpected_error');
    }
  }

  double get _points =>
      double.tryParse(normalizeArabicNumberText(_pts.text)) ?? double.nan;

  QuestionFieldErrors get _errors =>
      validateQuestionInput(text: _text.text, points: _points);

  QuestionInput _buildInput() => QuestionInput(
        type: _type,
        text: _text.text.trim(),
        options: _type == QuestionType.mcq
            ? _opts
                .map((c) => c.text.trim())
                .where((o) => o.isNotEmpty)
                .toList()
            : null,
        correctAnswer: _ans.text.trim().isEmpty ? null : _ans.text.trim(),
        points: _points,
      );

  void _resetForm() {
    _text.clear();
    for (final c in _opts) {
      c.clear();
    }
    _ans.clear();
    _pts.text = '1';
  }

  void _startEdit(AssessmentQuestion q) {
    setState(() {
      _type = q.type;
      _text.text = q.text;
      final options = [...?q.options, '', '', '', ''].take(4).toList();
      for (var i = 0; i < 4; i++) {
        _opts[i].text = options[i];
      }
      _ans.text = q.correctAnswer ?? '';
      _pts.text = fmtScore(q.points);
      _editing = q;
    });
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    if (!_errors.isValid || _busy) return;
    setState(() => _busy = true);
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final repo = ref.read(gradesRepositoryProvider);
      if (_editing != null) {
        await repo.updateQuestion(teacherId, _editing!.id, _buildInput());
        _editing = null;
      } else {
        await repo.addQuestion(
          teacherId,
          widget.assessment.id,
          _buildInput(),
          _questions?.length ?? 0,
        );
      }
      _resetForm();
      await _load();
    } catch (_) {
      if (mounted) {
        showAppToast(
          context,
          _editing != null
              ? l10n.grades_builder_edit_error
              : l10n.grades_builder_add_error,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(AssessmentQuestion q) async {
    final l10n = AppLocalizations.of(context);
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      await ref.read(gradesRepositoryProvider).deleteQuestion(teacherId, q.id);
      if (_editing?.id == q.id) {
        _editing = null;
        _resetForm();
      }
      await _load();
    } catch (_) {
      if (mounted) showAppToast(context, l10n.grades_builder_delete_error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final questions = _questions;
    final totalPts =
        (questions ?? const []).fold<double>(0, (s, q) => s + q.points);
    final letters = [
      l10n.grades_option_letter_a,
      l10n.grades_option_letter_b,
      l10n.grades_option_letter_c,
      l10n.grades_option_letter_d,
    ];
    return AppSheetScaffold(
      title: l10n.grades_builder_title(widget.assessment.title),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppField(
            label: l10n.grades_builder_type_label,
            child: DropdownButtonFormField<QuestionType>(
              initialValue: _type,
              items: [
                DropdownMenuItem(
                  value: QuestionType.mcq,
                  child: Text(l10n.grades_question_mcq),
                ),
                DropdownMenuItem(
                  value: QuestionType.essay,
                  child: Text(l10n.grades_question_essay),
                ),
              ],
              onChanged: (v) => setState(() => _type = v ?? _type),
            ),
          ),
          const SizedBox(height: 12),
          AppTextField(
            label: l10n.grades_builder_text_label,
            controller: _text,
            hint: l10n.grades_builder_text_placeholder,
            maxLines: 2,
            error: _errors.textKey == null
                ? null
                : l10n.grades_builder_text_required,
            onChanged: (_) => setState(() {}),
          ),
          if (_type == QuestionType.mcq) ...[
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () => setState(() {
                  _opts[0].text = l10n.grades_tf_option_true;
                  _opts[1].text = l10n.grades_tf_option_false;
                  _opts[2].clear();
                  _opts[3].clear();
                }),
                child: Text(l10n.grades_builder_tf_hint),
              ),
            ),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 2.6,
              children: [
                for (var i = 0; i < 4; i++)
                  TextField(
                    controller: _opts[i],
                    decoration: InputDecoration(
                      hintText:
                          l10n.grades_builder_option_placeholder(letters[i]),
                      isDense: true,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AppTextField(
                  label: _type == QuestionType.mcq
                      ? l10n.grades_builder_correct_label
                      : l10n.grades_builder_model_label,
                  controller: _ans,
                  hint: l10n.grades_builder_answer_placeholder,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AppTextField(
                  label: l10n.grades_builder_points_label,
                  controller: _pts,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  error: _errors.pointsKey == null
                      ? null
                      : l10n.grades_builder_points_invalid,
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          AppButton(
            label: _editing != null
                ? (_busy
                    ? l10n.grades_builder_saving_edit
                    : l10n.grades_builder_save_edit)
                : (_busy
                    ? l10n.grades_builder_adding
                    : l10n.grades_builder_add_btn),
            icon: Icons.add,
            full: true,
            onPressed: _busy || !_errors.isValid ? null : _submit,
          ),
          if (_editing != null) ...[
            const SizedBox(height: 8),
            AppButton(
              label: l10n.grades_builder_cancel_edit,
              variant: AppButtonVariant.ghost,
              full: true,
              onPressed: () => setState(() {
                _editing = null;
                _resetForm();
              }),
            ),
          ],
          const Divider(height: 32),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                l10n.grades_builder_list_title(questions?.length ?? 0),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              Text(
                l10n.grades_builder_total(
                  fmtScore(widget.assessment.maxScore),
                  fmtScore(totalPts),
                ),
                style: TextStyle(color: colors.muted, fontSize: 13.5),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (questions == null && _loadError == null)
            Text(l10n.grades_builder_loading,
                style: TextStyle(color: colors.muted),
              )
          else if (_loadError != null)
            Text(
              localizeAppError(
                l10n,
                AppError(kind: AppErrorKind.unknown, arbKey: _loadError!),
              ),
              style: TextStyle(color: colors.badText),
            )
          else if (questions!.isEmpty)
            Text(l10n.grades_builder_empty,
                style: TextStyle(color: colors.muted),
              )
          else
            for (var i = 0; i < questions.length; i++)
              _questionRow(context, questions[i], i, letters),
          const SizedBox(height: 12),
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

  Widget _questionRow(
    BuildContext context,
    AssessmentQuestion q,
    int index,
    List<String> letters,
  ) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: l10n.grades_builder_question_label(
                        "${index + 1}",
                          q.text,
                        ),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                    children: [
                      TextSpan(
                        text: l10n.grades_builder_points_suffix(
                          fmtScore(q.points),
                        ),
                        style: TextStyle(
                          color: colors.muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              TextButton(
                onPressed: _busy ? null : () => _startEdit(q),
                child: Text(l10n.grades_builder_edit),
              ),
              TextButton(
                onPressed: _busy ? null : () => _delete(q),
                child: Text(
                  l10n.grades_builder_delete,
                  style: TextStyle(color: colors.badText),
                ),
              ),
            ],
          ),
          if (q.type == QuestionType.mcq &&
              q.options != null &&
              q.options!.isNotEmpty)
            Text(
              [
                for (var j = 0; j < q.options!.length; j++)
                  '${letters[j]}) ${q.options![j]}',
              ].join(' · '),
              style: TextStyle(color: colors.muted, fontSize: 13.5),
            ),
          if (q.correctAnswer != null)
            Row(
              children: [
                Icon(Icons.check, size: 16, color: colors.okText),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    l10n.grades_builder_answer_line(q.correctAnswer!),
                    style: TextStyle(
                      color: colors.okText,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
