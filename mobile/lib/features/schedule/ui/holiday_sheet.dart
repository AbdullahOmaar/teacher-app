import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/schedule/domain/schedule_rules.dart';
import 'package:mister/features/schedule/ui/schedule_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// يعرض ورقة إضافة إجازة (مرآة `HolidaySheet` في الويب) — يعيد عدد
/// الأيام عند الحفظ حتى يعرض المتصل توست النجاح بصيغة الجمع الصحيحة.
Future<int?> showHolidaySheet(BuildContext context) {
  return showAppSheet<int>(context, child: const HolidaySheet());
}

class HolidaySheet extends ConsumerStatefulWidget {
  const HolidaySheet({super.key});

  @override
  ConsumerState<HolidaySheet> createState() => _HolidaySheetState();
}

class _HolidaySheetState extends ConsumerState<HolidaySheet> {
  final TextEditingController _name = TextEditingController();
  late DateTime _from;
  late DateTime _to;
  String? _formError;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final today = dateOnly(ref.read(nowProvider)());
    _from = today;
    _to = today;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final invalid = validateHolidayRange(_from, _to);
    if (invalid != null) {
      setState(() {
        _formError = switch (invalid) {
          HolidayValidationError.endBeforeStart =>
            l10n.schedule_holiday_end_before_start,
          HolidayValidationError.tooLong =>
            l10n.schedule_holiday_too_long('$maxHolidayDays'),
        };
      });
      return;
    }
    final dates = datesBetween(_from, _to);
    setState(() {
      _busy = true;
      _formError = null;
    });
    final error = await ref
        .read(scheduleViewModelProvider.notifier)
        .addHolidayDates(dates, _name.text);
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _busy = false;
        _formError = localizeAppError(l10n, error);
      });
      return;
    }
    Navigator.of(context).pop(dates.length);
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final today = dateOnly(ref.read(nowProvider)());
    final picked = await showDatePicker(
      context: context,
      initialDate: isFrom ? _from : _to,
      firstDate: today.subtract(const Duration(days: 365)),
      lastDate: today.add(const Duration(days: 730)),
    );
    if (picked == null) return;
    setState(() {
      if (isFrom) {
        _from = dateOnly(picked);
      } else {
        _to = dateOnly(picked);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final theme = Theme.of(context);
    final invalidRange = _to.isBefore(_from);
    final dayCount = datesBetween(_from, _to).length;
    return AppSheetScaffold(
      title: l10n.schedule_add_holiday_btn,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          AppTextField(
            label: l10n.schedule_holiday_name_label,
            controller: _name,
            hint: l10n.schedule_holiday_name_placeholder,
          ),
          const SizedBox(height: 12),
          AppField(
            label: l10n.schedule_holiday_from_label,
            child: OutlinedButton(
              onPressed: _busy ? null : () => _pickDate(isFrom: true),
              child: Text(formatFullDate(l10n, _from)),
            ),
          ),
          const SizedBox(height: 12),
          AppField(
            label: l10n.schedule_holiday_to_label,
            child: OutlinedButton(
              onPressed: _busy ? null : () => _pickDate(isFrom: false),
              child: Text(formatFullDate(l10n, _to)),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            invalidRange
                ? l10n.schedule_holiday_invalid_range
                : l10n.schedule_holiday_days_note(dayCount),
            style: theme.textTheme.bodySmall?.copyWith(
              color: invalidRange ? colors.badText : colors.muted,
            ),
          ),
          if (_formError != null) ...[
            const SizedBox(height: 12),
            FormError(message: _formError!),
          ],
          const SizedBox(height: 16),
          AppButton(
            label: _busy ? l10n.schedule_saving : l10n.schedule_holiday_save_btn,
            full: true,
            loading: _busy,
            onPressed: _busy ? null : _save,
          ),
        ],
      ),
    );
  }
}
