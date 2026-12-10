import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/students/domain/models/student.dart';
import 'package:mister/l10n/app_localizations.dart';

/// يعرض ورقة تسجيل طالب موجود في مجموعة مثبتة — يعيد true عند
/// نجاح التسجيل. مرآة `EnrollStudentSheet.tsx` بحالة المجموعة
/// المثبتة (من تفاصيل المجموعة).
Future<bool?> showEnrollStudentSheet(
  BuildContext context, {
  required Group group,
  required Set<String> excludeStudentIds,
}) {
  return showAppSheet<bool>(
    context,
    child: EnrollStudentSheet(
      group: group,
      excludeStudentIds: excludeStudentIds,
    ),
  );
}

/// تسجيل طالب موجود في مجموعة مع سعر خاص اختياري وعدد حصص مدفوعة
/// مسبقاً لمجموعات per_session_prepaid فقط. الخيارات تستبعد
/// الموقوفين والمسجلين بالفعل — كما الويب حرفيًا.
class EnrollStudentSheet extends ConsumerStatefulWidget {
  const EnrollStudentSheet({
    required this.group,
    required this.excludeStudentIds,
    super.key,
  });

  final Group group;
  final Set<String> excludeStudentIds;

  @override
  ConsumerState<EnrollStudentSheet> createState() => _EnrollStudentSheetState();
}

class _EnrollStudentSheetState extends ConsumerState<EnrollStudentSheet> {
  List<Student> _students = const [];
  String? _studentId;
  final TextEditingController _price = TextEditingController();
  final TextEditingController _prepaid = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadStudents);
  }

  Future<void> _loadStudents() async {
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final students =
          await ref.read(studentsRepositoryProvider).list(teacherId);
      if (mounted) {
        setState(() {
          _students = students
              .where(
                (s) => !s.paused && !widget.excludeStudentIds.contains(s.id),
              )
              .toList();
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = AppLocalizations.of(context).students_enroll_error;
        });
      }
    }
  }

  @override
  void dispose() {
    _price.dispose();
    _prepaid.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final studentId = _studentId;
    if (studentId == null || studentId.isEmpty) {
      setState(() => _error = l10n.students_enroll_student_required);
      return;
    }
    final priceText = _price.text.trim();
    final priceNum = priceText.isEmpty ? null : double.tryParse(priceText);
    if (priceText.isNotEmpty &&
        (priceNum == null || !priceNum.isFinite || priceNum < 0)) {
      setState(() => _error = l10n.students_enroll_price_error);
      return;
    }
    final prepaidText = _prepaid.text.trim();
    final prepaidNum = prepaidText.isEmpty ? null : int.tryParse(prepaidText);
    if (prepaidText.isNotEmpty && (prepaidNum == null || prepaidNum < 0)) {
      setState(() => _error = l10n.students_enroll_prepaid_error);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      await ref.read(studentsRepositoryProvider).enroll(
            teacherId,
            EnrollmentInput(
              studentId: studentId,
              groupId: widget.group.id,
              priceOverride: priceNum,
              prepaidSessions:
                  widget.group.billingType == BillingType.perSessionPrepaid
                      ? prepaidNum
                      : null,
            ),
          );
      if (mounted) Navigator.of(context).pop(true);
    } on AppError catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = l10n.students_enroll_error;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = l10n.students_enroll_error;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppSheetScaffold(
      title: l10n.students_enroll_title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          AppSelectField<String>(
            label: l10n.students_enroll_student_label,
            value: _studentId,
            items: [
              DropdownMenuItem(
                value: '',
                child: Text(l10n.students_enroll_student_placeholder),
              ),
              for (final s in _students)
                DropdownMenuItem(
                  value: s.id,
                  // ترتيب وسائط gen-l10n أبجدي: (code, name).
                  child: Text(
                    l10n.students_enroll_student_option(s.publicCode, s.name),
                  ),
                ),
            ],
            onChanged: (v) => setState(() => _studentId = v),
          ),
          const SizedBox(height: 12),
          AppTextField(
            label: l10n.students_enroll_price_label,
            controller: _price,
            hint: formatAmount(widget.group.price),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          if (widget.group.billingType == BillingType.perSessionPrepaid) ...[
            const SizedBox(height: 12),
            AppTextField(
              label: l10n.students_enroll_prepaid_label,
              controller: _prepaid,
              keyboardType: TextInputType.number,
            ),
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
                  label: _saving
                      ? l10n.groups_saving
                      : l10n.students_enroll_submit,
                  icon: Icons.person_add_outlined,
                  full: true,
                  loading: _saving,
                  onPressed: _saving ? null : _save,
                ),
              ),
              const SizedBox(width: 8),
              AppButton(
                label: l10n.groups_cancel,
                variant: AppButtonVariant.ghost,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
