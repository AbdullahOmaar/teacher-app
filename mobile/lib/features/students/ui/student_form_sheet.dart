import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/students/domain/models/student.dart';
import 'package:mister/features/students/ui/student_form_view_model.dart';
import 'package:mister/features/students/ui/students_list_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

Future<bool?> showStudentFormSheet(
  BuildContext context, {
  Student? initial,
}) {
  return showAppSheet<bool>(
    context,
    child: StudentFormSheet(initial: initial),
  );
}

class _Draft {
  _Draft({this.checked = false, String price = '', String prepaid = ''})
      : price = TextEditingController(text: price),
        prepaid = TextEditingController(text: prepaid);

  bool checked;
  final TextEditingController price;
  final TextEditingController prepaid;

  void dispose() {
    price.dispose();
    prepaid.dispose();
  }
}

/// نموذج طالب — مرآة StudentFormSheet: بيانات + checkboxes لكل
/// مجموعة بسعر خاص وحصص مسبقة، وحراس الويب قبل أي كتابة.
class StudentFormSheet extends ConsumerStatefulWidget {
  const StudentFormSheet({this.initial, super.key});

  final Student? initial;

  @override
  ConsumerState<StudentFormSheet> createState() => _StudentFormSheetState();
}

class _StudentFormSheetState extends ConsumerState<StudentFormSheet> {
  late final TextEditingController _name;
  late final TextEditingController _grade;
  late final TextEditingController _school;
  late final TextEditingController _phone;
  late final TextEditingController _guardianName;
  late final TextEditingController _guardianPhone;
  late final TextEditingController _levelNote;
  final Map<String, _Draft> _drafts = {};
  bool _draftsSeeded = false;
  String? _nameError;
  String? _localError;

  String get _studentId => widget.initial?.id ?? '';

  @override
  void initState() {
    super.initState();
    final s = widget.initial;
    _name = TextEditingController(text: s?.name ?? '');
    _grade = TextEditingController(text: s?.grade ?? '');
    _school = TextEditingController(text: s?.school ?? '');
    _phone = TextEditingController(text: s?.phone ?? '');
    _guardianName = TextEditingController(text: s?.guardianName ?? '');
    _guardianPhone = TextEditingController(text: s?.guardianPhone ?? '');
    _levelNote = TextEditingController(text: s?.levelNote ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _grade.dispose();
    _school.dispose();
    _phone.dispose();
    _guardianName.dispose();
    _guardianPhone.dispose();
    _levelNote.dispose();
    for (final d in _drafts.values) {
      d.dispose();
    }
    super.dispose();
  }

  String? _blankToNull(TextEditingController c) =>
      c.text.trim().isEmpty ? null : c.text.trim();

  void _seedDrafts(StudentFormState state) {
    if (_draftsSeeded || !state.loaded) return;
    _draftsSeeded = true;
    for (final g in state.groups) {
      Enrollment? enr;
      for (final e in state.initialEnrollments) {
        if (e.groupId == g.id) enr = e;
      }
      _drafts[g.id] = _Draft(
        checked: enr != null,
        price: enr?.priceOverride?.toString() ?? '',
        prepaid: enr?.prepaidSessions?.toString() ?? '',
      );
    }
  }

  Future<void> _save(StudentFormState state) async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _nameError = null;
      _localError = null;
    });
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = l10n.students_form_name_required);
      return;
    }
    if (name.length > 200) {
      setState(() => _nameError = l10n.students_form_name_too_long);
      return;
    }
    final selections = <StudentGroupSelection>[];
    for (final g in state.groups) {
      final draft = _drafts[g.id];
      if (draft == null || !draft.checked) {
        selections.add(
          StudentGroupSelection(groupId: g.id, checked: false),
        );
        continue;
      }
      final priceText = draft.price.text.trim();
      final price = priceText.isEmpty ? null : double.tryParse(priceText);
      if (priceText.isNotEmpty && (price == null || price < 0)) {
        setState(
          () => _localError = l10n.students_form_special_price_error(g.name),
        );
        return;
      }
      final prepaidText = draft.prepaid.text.trim();
      final prepaid =
          prepaidText.isEmpty ? null : int.tryParse(prepaidText);
      if (prepaidText.isNotEmpty && (prepaid == null || prepaid < 0)) {
        setState(
          () => _localError = l10n.students_form_prepaid_error(g.name),
        );
        return;
      }
      selections.add(
        StudentGroupSelection(
          groupId: g.id,
          checked: true,
          priceOverride: price,
          prepaidSessions:
              g.billingType == BillingType.perSessionPrepaid ? prepaid : null,
        ),
      );
    }
    await ref.read(studentFormViewModelProvider(_studentId).notifier).submit(
          StudentInput(
            name: name,
            grade: _blankToNull(_grade),
            school: _blankToNull(_school),
            phone: _blankToNull(_phone),
            guardianName: _blankToNull(_guardianName),
            guardianPhone: _blankToNull(_guardianPhone),
            levelNote: _blankToNull(_levelNote),
            paused: widget.initial?.paused ?? false,
          ),
          selections: selections,
          expectedUpdatedAt: widget.initial?.updatedAt,
        );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final formState = ref.watch(studentFormViewModelProvider(_studentId));
    _seedDrafts(formState);

    ref.listen(studentFormViewModelProvider(_studentId), (prev, next) {
      if (next.done && !(prev?.done ?? false)) {
        ref.invalidate(studentsListViewModelProvider);
        Navigator.of(context).pop(true);
      }
    });

    final existingGroupIds =
        formState.initialEnrollments.map((e) => e.groupId).toSet();
    final visibleGroups = formState.groups
        .where((g) => g.archivedAt == null || existingGroupIds.contains(g.id))
        .toList();

    return AppSheetScaffold(
      title: widget.initial == null
          ? l10n.students_fab_new
          : l10n.students_form_edit_title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            l10n.students_form_data_title,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 12),
          AppTextField(
            label: l10n.students_form_name_label,
            controller: _name,
            hint: l10n.students_form_name_placeholder,
            error: _nameError,
            onChanged: (_) {
              if (_nameError != null) setState(() => _nameError = null);
            },
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: AppTextField(
                  label: l10n.students_grade_label,
                  controller: _grade,
                  hint: l10n.students_form_grade_placeholder,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AppTextField(
                  label: l10n.students_school_label,
                  controller: _school,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          AppTextField(
            label: l10n.students_student_phone_label,
            controller: _phone,
            hint: '01xxxxxxxxx',
            keyboardType: TextInputType.phone,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: AppTextField(
                  label: l10n.students_guardian_label,
                  controller: _guardianName,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AppTextField(
                  label: l10n.students_guardian_phone_label,
                  controller: _guardianPhone,
                  hint: '01xxxxxxxxx',
                  keyboardType: TextInputType.phone,
                ),
              ),
            ],
          ),
          if (formState.phoneClashName != null) ...[
            const SizedBox(height: 12),
            FormError(
              message:
                  l10n.students_form_phone_duplicate(formState.phoneClashName!),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: l10n.students_form_phone_duplicate_confirm,
                    onPressed: () => ref
                        .read(studentFormViewModelProvider(_studentId).notifier)
                        .confirmPhoneClash(),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AppButton(
                    label: l10n.students_form_phone_duplicate_back,
                    variant: AppButtonVariant.ghost,
                    onPressed: () => ref
                        .read(studentFormViewModelProvider(_studentId).notifier)
                        .dismissPhoneClash(),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          AppTextField(
            label: l10n.students_form_level_note_label,
            controller: _levelNote,
          ),
          if (visibleGroups.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              l10n.students_form_groups_title,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            for (final g in visibleGroups) ...[
              _groupDraft(context, g),
              const SizedBox(height: 8),
            ],
          ],
          if (_localError != null) ...[
            const SizedBox(height: 12),
            FormError(message: _localError!),
          ],
          if (formState.formError != null) ...[
            const SizedBox(height: 12),
            FormError(
              message: localizeAppError(l10n, formState.formError!),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: formState.submitting
                      ? l10n.groups_saving
                      : l10n.groups_form_save,
                  full: true,
                  loading: formState.submitting,
                  onPressed:
                      formState.submitting ? null : () => _save(formState),
                ),
              ),
              const SizedBox(width: 8),
              AppButton(
                label: l10n.groups_cancel,
                variant: AppButtonVariant.ghost,
                onPressed: () => Navigator.of(context).pop(false),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _groupDraft(BuildContext context, Group g) {
    final l10n = AppLocalizations.of(context);
    final draft = _drafts[g.id] ??= _Draft();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Material(
            type: MaterialType.transparency,
            child: CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: draft.checked,
            onChanged: (v) => setState(() => draft.checked = v ?? false),
            title: Row(
              children: [
                Flexible(child: Text(g.name)),
                if (g.archivedAt != null) ...[
                  const SizedBox(width: 8),
                  AppBadge(
                    label: l10n.groups_badge_archived,
                    tone: AppBadgeTone.warn,
                  ),
                ],
              ],
            ),
              subtitle: Text(
                l10n.students_form_group_price(formatAmount(g.price)),
              ),
            ),
          ),
          if (draft.checked)
            Row(
              children: [
                Expanded(
                  child: AppTextField(
                    label: l10n.students_form_special_price_placeholder,
                    controller: draft.price,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                  ),
                ),
                if (g.billingType == BillingType.perSessionPrepaid) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: AppTextField(
                      label: l10n.students_form_prepaid_placeholder,
                      controller: draft.prepaid,
                      keyboardType: TextInputType.number,
                    ),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}
