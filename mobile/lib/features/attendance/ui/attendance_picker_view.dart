import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/session_card.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/attendance/ui/attendance_picker_view_model.dart';
import 'package:mister/features/schedule/ui/extra_session_sheet.dart';
import 'package:mister/l10n/app_localizations.dart';

/// منتقي حصة الحضور (`/attendance`) — مرآة بطاقة منتقي الويب
/// (`SessionPickerCard`): زر تاريخ بصيغة مقروءة يفتح منتقي النظام،
/// ثم حصص اليوم المختار؛ اختيار حصة يفتح شاشة حضورها القائمة.
/// حالات الفراغ كما الويب: لا مجموعات ≠ يوم بلا حصص (والثانية فيها
/// زر «إضافة حصة إضافية» بتاريخ اليوم المختار — 3A-911).
class AttendancePickerView extends ConsumerWidget {
  const AttendancePickerView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(attendancePickerViewModelProvider);
    final vm = ref.read(attendancePickerViewModelProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.attendance_title)),
      body: RefreshIndicator(
        onRefresh: vm.load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 24),
          children: [
            _DateButton(
              date: vm.selectedDate,
              onTap: () => _pickDate(context, vm),
            ),
            const SizedBox(height: 16),
            switch (state) {
              UiLoading<AttendancePickerData>() ||
              UiInitial<AttendancePickerData>() =>
                const SkeletonCards(),
              UiError<AttendancePickerData>(:final error) => ErrorState(
                  message: localizeAppError(l10n, error),
                  onRetry: vm.load,
                ),
              UiData<AttendancePickerData>(:final value) =>
                _body(context, ref, value),
            },
          ],
        ),
      ),
    );
  }

  Future<void> _pickDate(
    BuildContext context,
    AttendancePickerViewModel vm,
  ) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: vm.selectedDate,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 2, 12, 31),
    );
    if (picked != null) await vm.selectDate(picked);
  }

  Widget _body(
    BuildContext context,
    WidgetRef ref,
    AttendancePickerData data,
  ) {
    final l10n = AppLocalizations.of(context);
    if (data.groupsEmpty) {
      return EmptyState(
        icon: Icons.calendar_month_outlined,
        title: l10n.attendance_no_groups_title,
        hint: l10n.attendance_no_groups_hint,
      );
    }
    if (data.sessions.isEmpty) {
      return EmptyState(
        icon: Icons.event_busy_outlined,
        title: l10n.attendance_no_sessions_title,
        hint: l10n.attendance_no_sessions_hint,
        actionLabel: l10n.attendance_add_extra_action,
        onAction: () async {
          final saved = await showExtraSessionSheet(
            context,
            initialDate: data.date,
          );
          if (saved == true && context.mounted) {
            showAppSuccessToast(context, l10n.schedule_extra_added);
            await ref.read(attendancePickerViewModelProvider.notifier).load();
          }
        },
      );
    }
    return Column(
      children: [
        for (final session in data.sessions) ...[
          SessionCard(
            session: session,
            groupName: data.groupName(session.groupId),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () => context.push('/attendance/${session.id}'),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

/// زر التاريخ — أيقونة تقويم + التاريخ بصيغة عربية مقروءة + شيفرون،
/// كما زر منتقي الويب (ارتفاع 48 على الأقل).
class _DateButton extends StatelessWidget {
  const _DateButton({required this.date, required this.onTap});

  final DateTime date;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return Semantics(
      button: true,
      label: l10n.attendance_date_picker_aria,
      child: AppCard(
        onTap: onTap,
        padding: const EdgeInsetsDirectional.fromSTEB(12, 0, 12, 0),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Icon(Icons.calendar_month_outlined, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  formatFullDate(l10n, date),
                  style: Theme.of(context)
                      .textTheme
                      .bodyLarge
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              Icon(Icons.keyboard_arrow_down, color: colors.muted),
            ],
          ),
        ),
      ),
    );
  }
}
