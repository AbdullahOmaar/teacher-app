import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/schedule/domain/models/session.dart';
import 'package:mister/features/schedule/domain/schedule_rules.dart';
import 'package:mister/features/schedule/ui/schedule_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// يعرض ورقة حصة إضافية (مرآة `ExtraSessionSheet` في الويب) — يعيد
/// true لو أُنشئت في يوم إجازة (ملغاة) وfalse لو مجدولة، وnull بلا حفظ.
/// [holidayDates] أيام الإجازة المعروفة للتحذير الفوري، و[initialDate]
/// تاريخ مبدئي (من منتقي الحضور مثلًا).
Future<bool?> showExtraSessionSheet(
  BuildContext context, {
  Set<DateTime> holidayDates = const {},
  DateTime? initialDate,
}) {
  return showAppSheet<bool>(
    context,
    child: ExtraSessionSheet(
      holidayDates: holidayDates,
      initialDate: initialDate,
    ),
  );
}

/// نموذج حصة إضافية/مراجعة: مجموعة/تاريخ/ميعاد/مدة/ملحوظة — افتراضات
/// الويب حرفيًا (أول مجموعة نشطة، اليوم، 15:00، 60 دقيقة؛ واختيار
/// مجموعة يملأ ميعادها ومدتها)، وملحوظة «مرة واحدة» وتحذير يوم الإجازة.
class ExtraSessionSheet extends ConsumerStatefulWidget {
  const ExtraSessionSheet({
    this.holidayDates = const {},
    this.initialDate,
    super.key,
  });

  final Set<DateTime> holidayDates;
  final DateTime? initialDate;

  @override
  ConsumerState<ExtraSessionSheet> createState() => _ExtraSessionSheetState();
}

class _ExtraSessionSheetState extends ConsumerState<ExtraSessionSheet> {
  final TextEditingController _duration = TextEditingController(text: '60');
  final TextEditingController _note = TextEditingController();
  List<Group> _groups = [];
  String? _groupId;
  late DateTime _date;
  TimeOfDay _time = const TimeOfDay(hour: 15, minute: 0);
  String? _groupError;
  String? _durationError;
  String? _formError;
  bool _submitting = false;

  bool get _onHoliday => widget.holidayDates.contains(dateOnly(_date));

  Group? get _group {
    for (final g in _groups) {
      if (g.id == _groupId) return g;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _date = dateOnly(widget.initialDate ?? ref.read(nowProvider)());
    _loadGroups();
  }

  @override
  void dispose() {
    _duration.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _loadGroups() async {
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final groups = await ref.read(groupsRepositoryProvider).list(teacherId);
      if (!mounted) return;
      setState(() {
        // الحصص الإضافية للمجموعات النشطة فقط (MR-D21).
        _groups = groups.where((g) => g.archivedAt == null).toList();
        _groupId ??= _groups.isEmpty ? null : _groups.first.id;
      });
    } catch (_) {
      // بلا مجموعات يعرض النموذج رسالة «لا مجموعات» من القاموس.
    }
  }

  void _pickGroup(String? groupId) {
    setState(() {
      _groupId = groupId;
      final group = _group;
      if (group != null) {
        final minutes = startMinutesOf(group.startTime);
        _time = TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);
        _duration.text = '${group.durationMinutes}';
      }
    });
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final duration = int.tryParse(_duration.text.trim());
    setState(() {
      _groupError =
          _groupId == null ? l10n.schedule_extra_group_required : null;
      _durationError = (duration == null || duration <= 0)
          ? l10n.schedule_extra_duration_invalid
          : null;
      _formError = null;
    });
    if (_groupError != null || _durationError != null) return;
    setState(() => _submitting = true);
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final time =
          '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}';
      final created =
          await ref.read(scheduleRepositoryProvider).createExtraSession(
                teacherId,
                ExtraSessionInput(
                  groupId: _groupId!,
                  sessionDate: _date,
                  startTime: time,
                  durationMinutes: duration!,
                  note: _note.text.trim().isEmpty ? null : _note.text.trim(),
                ),
              );
      ref.invalidate(scheduleViewModelProvider);
      if (mounted) {
        Navigator.of(context)
            .pop(created.status == SessionStatus.cancelled);
      }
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
    final colors = context.appColors;
    final theme = Theme.of(context);
    final today = dateOnly(ref.read(nowProvider)());
    return AppSheetScaffold(
      title: l10n.schedule_extra_title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_groups.isEmpty)
            Text(
              l10n.schedule_extra_no_groups,
              style: theme.textTheme.bodySmall,
            )
          else
            AppSelectField<String>(
              label: l10n.schedule_extra_group_label,
              value: _groupId,
              error: _groupError,
              items: [
                for (final g in _groups)
                  DropdownMenuItem(value: g.id, child: Text(g.name)),
              ],
              onChanged: _pickGroup,
            ),
          if (_group != null) ...[
            const SizedBox(height: 8),
            Text(
              l10n.schedule_extra_once_note(_group!.name),
              style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
            ),
          ],
          const SizedBox(height: 12),
          AppField(
            label: l10n.schedule_extra_date_label,
            child: OutlinedButton(
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _date,
                  firstDate: today.subtract(const Duration(days: 365)),
                  lastDate: today.add(const Duration(days: 730)),
                );
                if (picked != null) {
                  setState(() => _date = dateOnly(picked));
                }
              },
              child: Text(formatFullDate(l10n, _date)),
            ),
          ),
          if (_onHoliday) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.warnSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.warning_amber_rounded,
                      size: 18, color: colors.warnText,),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.schedule_extra_holiday_warn,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: colors.warnText),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          AppField(
            label: l10n.schedule_extra_time_label,
            child: OutlinedButton(
              onPressed: () async {
                final picked = await showTimePicker(
                  context: context,
                  initialTime: _time,
                );
                if (picked != null) setState(() => _time = picked);
              },
              child: Text(_time.format(context)),
            ),
          ),
          const SizedBox(height: 12),
          AppTextField(
            label: l10n.schedule_extra_duration_label,
            controller: _duration,
            keyboardType: TextInputType.number,
            error: _durationError,
          ),
          const SizedBox(height: 12),
          AppTextField(
            label: l10n.schedule_extra_note_label,
            controller: _note,
            hint: l10n.schedule_extra_note_placeholder,
          ),
          if (_formError != null) ...[
            const SizedBox(height: 12),
            FormError(message: _formError!),
          ],
          const SizedBox(height: 16),
          AppButton(
            label: _submitting ? l10n.schedule_saving : l10n.schedule_extra_add_btn,
            full: true,
            loading: _submitting,
            onPressed: _submitting ? null : _save,
          ),
        ],
      ),
    );
  }
}
