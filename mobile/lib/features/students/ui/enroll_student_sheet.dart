import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/students/domain/models/student.dart';
import 'package:mister/l10n/app_localizations.dart';

/// ورقة تسجيل طالب في مجموعة — مرآة EnrollStudentSheet بوضعيها:
/// طالب ثابت (من ملف الطالب) أو مجموعة ثابتة. تستبعد المسجّلين،
/// والمؤرشفة ليست خيارًا جديدًا، وحراس السعة/الأرشفة في الريبو.
Future<bool?> showEnrollStudentSheet(
  BuildContext context, {
  Student? fixedStudent,
  Group? fixedGroup,
}) {
  return showAppSheet<bool>(
    context,
    child: EnrollStudentSheet(
      fixedStudent: fixedStudent,
      fixedGroup: fixedGroup,
    ),
  );
}

class EnrollStudentSheet extends ConsumerStatefulWidget {
  const EnrollStudentSheet({this.fixedStudent, this.fixedGroup, super.key});

  final Student? fixedStudent;
  final Group? fixedGroup;

  @override
  ConsumerState<EnrollStudentSheet> createState() =>
      _EnrollStudentSheetState();
}

class _EnrollStudentSheetState extends ConsumerState<EnrollStudentSheet> {
  final _price = TextEditingController();
  final _prepaid = TextEditingController();
  List<Student> _students = const [];
  List<Group> _groups = const [];
  Set<String> _enrolledIds = const {};
  String? _studentId;
  String? _groupId;
  bool _loaded = false;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _studentId = widget.fixedStudent?.id;
    _groupId = widget.fixedGroup?.id;
    Future.microtask(_load);
  }

  @override
  void dispose() {
    _price.dispose();
    _prepaid.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final repo = ref.read(studentsRepositoryProvider);
      final students = await repo.list(teacherId);
      final groups = await ref.read(groupsRepositoryProvider).list(teacherId);
      final enrollments = await repo.listEnrollments(teacherId);
      if (!mounted) return;
      setState(() {
        _students = students;
        _groups = groups;
        _enrolledIds = {
          for (final e in enrollments)
            if (widget.fixedStudent != null
                ? e.studentId == widget.fixedStudent!.id
                : e.groupId == widget.fixedGroup?.id)
              widget.fixedStudent != null ? e.groupId : e.studentId,
        };
        _loaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _loaded = true);
    }
  }

  Group? get _selectedGroup {
    for (final g in _groups) {
      if (g.id == _groupId) return g;
    }
    return widget.fixedGroup;
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    setState(() => _error = null);
    if (_studentId == null) {
      setState(() => _error = l10n.students_enroll_student_required);
      return;
    }
    if (_groupId == null) {
      setState(() => _error = l10n.students_enroll_group_required);
      return;
    }
    final priceText = _price.text.trim();
    final price = priceText.isEmpty ? null : double.tryParse(priceText);
    if (priceText.isNotEmpty && (price == null || price < 0)) {
      setState(() => _error = l10n.students_enroll_price_error);
      return;
    }
    final prepaidText = _prepaid.text.trim();
    final prepaid = prepaidText.isEmpty ? null : int.tryParse(prepaidText);
    if (prepaidText.isNotEmpty && (prepaid == null || prepaid < 0)) {
      setState(() => _error = l10n.students_enroll_prepaid_error);
      return;
    }
    setState(() => _submitting = true);
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final group = _selectedGroup;
      await ref.read(studentsRepositoryProvider).enroll(
            teacherId,
            EnrollmentInput(
              studentId: _studentId!,
              groupId: _groupId!,
              priceOverride: price,
              prepaidSessions:
                  group?.billingType == BillingType.perSessionPrepaid
                      ? prepaid
                      : null,
            ),
          );
      if (mounted) Navigator.of(context).pop(true);
    } on AppError catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = localizeAppError(l10n, e);
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = l10n.students_enroll_error;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final studentOptions = _students
        .where((s) => !s.paused && !_enrolledIds.contains(s.id))
        .toList();
    final groupOptions = _groups
        .where(
          (g) => g.archivedAt == null && !_enrolledIds.contains(g.id),
        )
        .toList();
    final group = _selectedGroup;

    return AppSheetScaffold(
      title: l10n.students_enroll_title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!_loaded)
            const Center(child: CircularProgressIndicator())
          else ...[
            if (widget.fixedStudent == null)
              AppSelectField<String>(
                label: l10n.students_enroll_student_label,
                value: _studentId,
                items: [
                  for (final s in studentOptions)
                    DropdownMenuItem(
                      value: s.id,
                      child: Text(
                        l10n.students_enroll_student_option(
                          s.publicCode,
                          s.name,
                        ),
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _studentId = v),
              ),
            if (widget.fixedGroup == null)
              AppSelectField<String>(
                label: l10n.students_enroll_group_label,
                value: _groupId,
                items: [
                  for (final g in groupOptions)
                    DropdownMenuItem(value: g.id, child: Text(g.name)),
                ],
                onChanged: (v) => setState(() => _groupId = v),
              ),
            const SizedBox(height: 12),
            AppTextField(
              label: l10n.students_enroll_price_label,
              controller: _price,
              hint: group == null ? null : formatAmount(group.price),
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
            ),
            if (group?.billingType == BillingType.perSessionPrepaid) ...[
              const SizedBox(height: 12),
              AppTextField(
                label: l10n.students_enroll_prepaid_label,
                controller: _prepaid,
                keyboardType: TextInputType.number,
              ),
            ],
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            FormError(message: _error!),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: _submitting
                      ? l10n.groups_saving
                      : l10n.students_enroll_submit,
                  full: true,
                  loading: _submitting,
                  onPressed: _submitting ? null : _submit,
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
}
