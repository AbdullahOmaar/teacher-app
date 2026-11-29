import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/grades/domain/models/assessment.dart';
import 'package:mister/features/grades/ui/assessment_detail_view_model.dart';
import 'package:mister/features/grades/ui/grades_list_view_model.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/l10n/app_localizations.dart';

/// يعرض ورقة إنشاء/تعديل تقييم — يعيد true عند حفظ ناجح.
/// ‏existing == null = إنشاء؛ وغير ذلك تعديل (نفس حقول الويب).
Future<bool?> showAssessmentFormSheet(
  BuildContext context, {
  Assessment? existing,
  String? groupName,
}) {
  return showAppSheet<bool>(
    context,
    child: AssessmentFormSheet(existing: existing, groupName: groupName),
  );
}

/// نموذج التقييم — عنوان/مجموعة/نوع/تاريخ/نهائية/نجاح.
/// تحقق الويب النقي (validateAssessmentInput): نهائية > 0 ونجاح بين
/// 0 والنهائية — والواجهة تحذّر عند نجاح > نهائية قبل الحفظ.
class AssessmentFormSheet extends ConsumerStatefulWidget {
  const AssessmentFormSheet({this.existing, this.groupName, super.key});

  final Assessment? existing;
  final String? groupName;

  @override
  ConsumerState<AssessmentFormSheet> createState() =>
      _AssessmentFormSheetState();
}

class _AssessmentFormSheetState extends ConsumerState<AssessmentFormSheet> {
  late final TextEditingController _title;
  late final TextEditingController _date;
  late final TextEditingController _max;
  late final TextEditingController _pass;
  String? _groupId;
  AssessmentType _type = AssessmentType.exam;
  List<Group> _groups = const [];
  String? _maxError;
  String? _passError;
  String? _formError;
  bool _submitting = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _title = TextEditingController(text: e?.title ?? '');
    _date = TextEditingController(
      text: e?.assessDate ?? DateTime.now().toIso8601String().substring(0, 10),
    );
    _max = TextEditingController(text: e == null ? '' : fmtScore(e.maxScore));
    _pass = TextEditingController(text: e == null ? '' : fmtScore(e.passScore));
    _type = e?.type ?? AssessmentType.exam;
    _groupId = e?.groupId;
    Future.microtask(_loadGroups);
  }

  @override
  void dispose() {
    _title.dispose();
    _date.dispose();
    _max.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _loadGroups() async {
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final groups = await ref.read(groupsRepositoryProvider).list(teacherId);
      if (!mounted) return;
      setState(() {
        _groups = groups.where((g) => g.archivedAt == null).toList();
        _groupId ??= _groups.isEmpty ? null : _groups.first.id;
      });
    } catch (_) {
      // قائمة فارغة — حقل المجموعة يعرض حالة «لا توجد مجموعات».
    }
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final max = double.tryParse(_max.text.trim());
    final pass = double.tryParse(_pass.text.trim());
    // العنوان الفارغ يمنع الحفظ بصمت — كما في الويب (canSave).
    if (_title.text.trim().isEmpty) return;
    setState(() {
      // المفتاحان الدقيقان (grades_max_score_invalid /
      // grades_pass_score_invalid) غائبان من ARB الموبايل — أقرب
      // مفتاح قائم يُستخدم هنا، والفجوة مُبلَّغة باسمها.
      _maxError =
          (max == null || max <= 0) ? l10n.grades_score_must_be_number : null;
      _passError =
          (pass == null || pass < 0) ? l10n.grades_score_must_be_number : null;
      _formError = null;
    });
    if (_maxError != null || _passError != null) return;
    if (_groupId == null) return;
    setState(() => _submitting = true);
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final input = AssessmentInput(
        groupId: _groupId!,
        title: _title.text.trim(),
        type: _type,
        assessDate: _date.text.trim(),
        maxScore: max!,
        passScore: pass!,
      );
      final repo = ref.read(gradesRepositoryProvider);
      if (_isEdit) {
        await repo.update(teacherId, widget.existing!.id, input);
        ref.invalidate(assessmentDetailViewModelProvider(widget.existing!.id));
      } else {
        await repo.create(teacherId, input);
      }
      ref.invalidate(gradesListViewModelProvider);
      if (mounted) Navigator.of(context).pop(true);
    } on AppError catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _formError = localizeAppError(l10n, e);
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _formError = l10n.common_unexpected_error;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final max = double.tryParse(_max.text.trim());
    final pass = double.tryParse(_pass.text.trim());
    final passWarn =
        max != null && pass != null && pass > max;
    return AppSheetScaffold(
      title:
          _isEdit ? l10n.grades_form_edit_title : l10n.grades_form_create_title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          AppTextField(
            label: l10n.grades_form_title_label,
            controller: _title,
            hint: l10n.grades_form_title_placeholder,
          ),
          const SizedBox(height: 12),
          if (_groups.isEmpty)
            Text(
              l10n.grades_form_no_groups,
              style: Theme.of(context).textTheme.bodySmall,
            )
          else
            AppSelectField<String>(
              label: l10n.grades_form_group_label,
              value: _groupId,
              items: [
                for (final g in _groups)
                  DropdownMenuItem(value: g.id, child: Text(g.name)),
              ],
              onChanged: (v) => setState(() => _groupId = v),
            ),
          const SizedBox(height: 12),
          AppSelectField<AssessmentType>(
            label: l10n.grades_form_type_label,
            value: _type,
            items: [
              DropdownMenuItem(
                value: AssessmentType.exam,
                child: Text(l10n.grades_type_exam),
              ),
              DropdownMenuItem(
                value: AssessmentType.homework,
                child: Text(l10n.grades_type_homework),
              ),
            ],
            onChanged: (v) => setState(() => _type = v ?? _type),
          ),
          const SizedBox(height: 12),
          AppTextField(
            label: l10n.grades_form_date_label,
            controller: _date,
            hint: 'YYYY-MM-DD',
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AppTextField(
                  label: l10n.grades_form_max_label,
                  controller: _max,
                  keyboardType: TextInputType.number,
                  error: _maxError,
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AppTextField(
                  label: l10n.grades_form_pass_label,
                  controller: _pass,
                  keyboardType: TextInputType.number,
                  error: _passError,
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
          ),
          if (passWarn) ...[
            const SizedBox(height: 8),
            FieldError(message: l10n.grades_form_pass_warn),
          ],
          if (_formError != null) ...[
            const SizedBox(height: 12),
            FormError(message: _formError!),
          ],
          const SizedBox(height: 16),
          AppButton(
            label: _isEdit ? l10n.grades_form_save_edit : l10n.grades_form_create,
            full: true,
            loading: _submitting,
            onPressed: _submitting ? null : _save,
          ),
        ],
      ),
    );
  }
}
