import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/schedule/domain/models/session.dart';
import 'package:mister/features/schedule/domain/schedule_rules.dart';
import 'package:mister/features/schedule/ui/schedule_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// يعرض ورقة تفاصيل حصة (مرآة `SessionDetailSheet` في الويب) — يعيد
/// نص توست النجاح عند إتمام إجراء، وnull عند الإغلاق بلا إجراء.
Future<String?> showSessionDetailSheet(
  BuildContext context, {
  required Session session,
  required String groupName,
  required String? room,
  required String? originLabel,
  required bool isHoliday,
  required VoidCallback onOpenAttendance,
}) {
  return showAppSheet<String>(
    context,
    child: SessionDetailSheet(
      session: session,
      groupName: groupName,
      room: room,
      originLabel: originLabel,
      isHoliday: isHoliday,
      onOpenAttendance: onOpenAttendance,
    ),
  );
}

class SessionDetailSheet extends ConsumerStatefulWidget {
  const SessionDetailSheet({
    required this.session,
    required this.groupName,
    required this.room,
    required this.originLabel,
    required this.isHoliday,
    required this.onOpenAttendance,
    super.key,
  });

  final Session session;
  final String groupName;
  final String? room;

  /// تسمية الحصة الأصلية للمنقولة («السبت 15 نوفمبر 2026 · 4:00 م») —
  /// null = الاحتياطي النصي كالويب.
  final String? originLabel;
  final bool isHoliday;
  final VoidCallback onOpenAttendance;

  @override
  ConsumerState<SessionDetailSheet> createState() =>
      _SessionDetailSheetState();
}

class _SessionDetailSheetState extends ConsumerState<SessionDetailSheet> {
  bool _showMove = false;
  bool _busy = false;
  String? _formError;
  late DateTime _moveDate;
  late TimeOfDay _moveTime;

  Session get _session => widget.session;
  bool get _cancelled => _session.status == SessionStatus.cancelled;

  @override
  void initState() {
    super.initState();
    _moveDate = dateOnly(_session.sessionDate);
    final minutes = startMinutesOf(_session.startTime);
    _moveTime = TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);
  }

  Future<void> _toggleStatus() async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _formError = null;
    });
    final target =
        _cancelled ? SessionStatus.scheduled : SessionStatus.cancelled;
    final error = await ref
        .read(scheduleViewModelProvider.notifier)
        .setSessionStatus(_session.id, target);
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _busy = false;
        _formError = localizeAppError(l10n, error);
      });
      return;
    }
    Navigator.of(context).pop(
      _cancelled
          ? l10n.schedule_session_restored_toast
          : l10n.schedule_session_cancelled_toast,
    );
  }

  Future<void> _confirmMove() async {
    final l10n = AppLocalizations.of(context);
    final newTime =
        '${_moveTime.hour.toString().padLeft(2, '0')}:${_moveTime.minute.toString().padLeft(2, '0')}';
    final today = dateOnly(ref.read(nowProvider)());
    final invalid = validateMove(
      session: _session,
      newDate: _moveDate,
      newTime: newTime,
      today: today,
    );
    if (invalid != null) {
      setState(() {
        _formError = switch (invalid) {
          MoveValidationError.pastDate => l10n.schedule_move_past_date_error,
          MoveValidationError.sameDate => l10n.schedule_move_same_date_error,
          MoveValidationError.sameSlot => l10n.schedule_move_same_slot_error,
        };
      });
      return;
    }
    setState(() {
      _busy = true;
      _formError = null;
    });
    final error = await ref
        .read(scheduleViewModelProvider.notifier)
        .moveSession(_session, _moveDate, newTime);
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _busy = false;
        _formError = localizeAppError(l10n, error);
      });
      return;
    }
    Navigator.of(context).pop(l10n.schedule_moved_toast);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final theme = Theme.of(context);
    final today = dateOnly(ref.read(nowProvider)());
    return AppSheetScaffold(
      title: l10n.schedule_detail_title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            widget.groupName,
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (_session.kind == SessionKind.extra)
                AppBadge(
                  label: l10n.schedule_kind_extra,
                  tone: AppBadgeTone.primary,
                ),
              if (_session.kind == SessionKind.moved)
                AppBadge(
                  label: l10n.schedule_kind_moved,
                  tone: AppBadgeTone.warn,
                ),
              if (_cancelled)
                AppBadge(
                  label: l10n.schedule_badge_cancelled,
                  tone: AppBadgeTone.bad,
                ),
              if (widget.isHoliday)
                AppBadge(
                  label: l10n.schedule_detail_holiday_badge,
                  tone: AppBadgeTone.warn,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            formatFullDate(l10n, _session.sessionDate),
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 4),
          Text(
            l10n.schedule_detail_time_line(
              '${_session.durationMinutes}',
              formatTimeOfDay(_session.startTime),
            ),
            style: theme.textTheme.bodyMedium?.copyWith(color: colors.muted),
          ),
          if (widget.room != null && widget.room!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              widget.room!,
              style:
                  theme.textTheme.bodyMedium?.copyWith(color: colors.muted),
            ),
          ],
          if (_session.kind == SessionKind.moved) ...[
            const SizedBox(height: 4),
            Text(
              widget.originLabel != null
                  ? l10n.schedule_detail_moved_from(widget.originLabel!)
                  : l10n.schedule_detail_moved_fallback,
              style:
                  theme.textTheme.bodyMedium?.copyWith(color: colors.muted),
            ),
          ],
          if (_session.note != null && _session.note!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              _session.note!,
              style:
                  theme.textTheme.bodyMedium?.copyWith(color: colors.muted),
            ),
          ],
          if (_formError != null) ...[
            const SizedBox(height: 12),
            FormError(message: _formError!),
          ],
          const SizedBox(height: 16),
          if (!_cancelled) ...[
            AppButton(
              label: l10n.schedule_open_attendance,
              full: true,
              onPressed: _busy
                  ? null
                  : () {
                      Navigator.of(context).pop();
                      widget.onOpenAttendance();
                    },
            ),
            const SizedBox(height: 8),
            if (!_showMove)
              AppButton(
                label: l10n.schedule_move_btn,
                variant: AppButtonVariant.soft,
                full: true,
                onPressed:
                    _busy ? null : () => setState(() => _showMove = true),
              )
            else ...[
              Text(
                l10n.schedule_move_title,
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                _session.kind == SessionKind.regular
                    ? l10n.schedule_move_note_regular
                    : l10n.schedule_move_note_other,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: colors.muted),
              ),
              const SizedBox(height: 12),
              AppField(
                label: l10n.schedule_move_date_label,
                child: OutlinedButton(
                  onPressed: _busy
                      ? null
                      : () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate:
                                _moveDate.isBefore(today) ? today : _moveDate,
                            firstDate: today,
                            lastDate: today.add(const Duration(days: 365)),
                          );
                          if (picked != null) {
                            setState(() => _moveDate = dateOnly(picked));
                          }
                        },
                  child: Text(formatFullDate(l10n, _moveDate)),
                ),
              ),
              const SizedBox(height: 12),
              AppField(
                label: l10n.schedule_move_time_label,
                child: OutlinedButton(
                  onPressed: _busy
                      ? null
                      : () async {
                          final picked = await showTimePicker(
                            context: context,
                            initialTime: _moveTime,
                          );
                          if (picked != null) {
                            setState(() => _moveTime = picked);
                          }
                        },
                  child: Text(_moveTime.format(context)),
                ),
              ),
              const SizedBox(height: 12),
              AppButton(
                label: _busy ? l10n.schedule_moving : l10n.schedule_move_confirm,
                full: true,
                loading: _busy,
                onPressed: _busy ? null : _confirmMove,
              ),
            ],
            const SizedBox(height: 8),
          ],
          AppButton(
            label: _cancelled
                ? l10n.schedule_restore_session_btn
                : l10n.schedule_cancel_session_btn,
            variant: _cancelled
                ? AppButtonVariant.soft
                : AppButtonVariant.danger,
            full: true,
            loading: _busy && !_showMove,
            onPressed: _busy ? null : _toggleStatus,
          ),
        ],
      ),
    );
  }
}
