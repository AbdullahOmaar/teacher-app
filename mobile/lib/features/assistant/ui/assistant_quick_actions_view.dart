import 'package:flutter/material.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/features/assistant/ui/assistant_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// الإجراءات السريعة السبع — مرآة `AssistantQuickActions.tsx`:
/// متأخرات/غياب/تحصيل ← إرسال نص منمّط مباشرة؛ واجب/حصص/توليد
/// ← منتقي مجموعة كسول؛ إضافة طالب ← تعبئة مسبقة. النمطان:
/// بطاقات (محادثة فارغة — شبكة عمودين بأيقونة + عنوان + سطر
/// السؤال الجاهز للقراءات المباشرة فقط) وحبوب (أثناء المحادثة —
/// فوق صندوق الكتابة). معطلة أثناء `busy`.
class AssistantQuickActionsCards extends StatelessWidget {
  const AssistantQuickActionsCards({
    required this.enabled,
    required this.onSend,
    required this.onPrefill,
    required this.onOpenPicker,
    super.key,
  });

  final bool enabled;
  final void Function(String text) onSend;
  final void Function(String text) onPrefill;
  final void Function(QuickPickerKind kind) onOpenPicker;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final actions = _actions(l10n, onSend, onPrefill, onOpenPicker);
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      // ارتفاع ثابت يكفي الأيقونة + العنوان + سطر تلميح واحد
      // (نسبة العرض/الارتفاع كانت تقصّر البطاقات ذات التلميح).
      mainAxisExtent: 116,
      children: [
        for (final action in actions)
          _QuickActionCard(action: action, enabled: enabled),
      ],
    );
  }
}

class AssistantQuickActionsPills extends StatelessWidget {
  const AssistantQuickActionsPills({
    required this.enabled,
    required this.onSend,
    required this.onPrefill,
    required this.onOpenPicker,
    super.key,
  });

  final bool enabled;
  final void Function(String text) onSend;
  final void Function(String text) onPrefill;
  final void Function(QuickPickerKind kind) onOpenPicker;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final actions = _actions(l10n, onSend, onPrefill, onOpenPicker);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final action in actions) ...[
            _QuickActionPill(action: action, enabled: enabled),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

class _QuickAction {
  const _QuickAction({
    required this.icon,
    required this.label,
    this.hint,
    required this.run,
  });

  final IconData icon;
  final String label;
  final String? hint;
  final VoidCallback run;
}

List<_QuickAction> _actions(
  AppLocalizations l10n,
  void Function(String text) onSend,
  void Function(String text) onPrefill,
  void Function(QuickPickerKind kind) onOpenPicker,
) {
  return [
    _QuickAction(
      icon: Icons.receipt_long_outlined,
      label: l10n.assistant_quick_unpaid,
      hint: l10n.assistant_quick_unpaid_text,
      run: () => onSend(l10n.assistant_quick_unpaid_text),
    ),
    _QuickAction(
      icon: Icons.event_busy_outlined,
      label: l10n.assistant_quick_absence,
      hint: l10n.assistant_quick_absence_text,
      run: () => onSend(l10n.assistant_quick_absence_text),
    ),
    _QuickAction(
      icon: Icons.account_balance_wallet_outlined,
      label: l10n.assistant_quick_collection,
      hint: l10n.assistant_quick_collection_text,
      run: () => onSend(l10n.assistant_quick_collection_text),
    ),
    _QuickAction(
      icon: Icons.book_outlined,
      label: l10n.assistant_quick_homework,
      run: () => onOpenPicker(QuickPickerKind.homework),
    ),
    _QuickAction(
      icon: Icons.calendar_month_outlined,
      label: l10n.assistant_quick_sessions,
      run: () => onOpenPicker(QuickPickerKind.sessions),
    ),
    _QuickAction(
      icon: Icons.event_repeat_outlined,
      label: l10n.assistant_quick_generate,
      run: () => onOpenPicker(QuickPickerKind.generate),
    ),
    _QuickAction(
      icon: Icons.person_add_outlined,
      label: l10n.assistant_quick_add_student,
      run: () => onPrefill(l10n.assistant_quick_add_student_prefix),
    ),
  ];
}

class _QuickActionCard extends StatelessWidget {
  const _QuickActionCard({required this.action, required this.enabled});

  final _QuickAction action;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    return InkWell(
      onTap: enabled ? action.run : null,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsetsDirectional.all(12),
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(action.icon, size: 22, color: colors.primary),
            const SizedBox(height: 6),
            Text(
              action.label,
              style: theme.textTheme.titleSmall,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (action.hint != null) ...[
              const SizedBox(height: 2),
              Text(
                action.hint!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.muted,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _QuickActionPill extends StatelessWidget {
  const _QuickActionPill({required this.action, required this.enabled});

  final _QuickAction action;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    return InkWell(
      onTap: enabled ? action.run : null,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: 12,
          vertical: 8,
        ),
        decoration: BoxDecoration(
          color: colors.soft,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: colors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(action.icon, size: 16, color: colors.primary),
            const SizedBox(width: 6),
            Text(action.label, style: theme.textTheme.bodyMedium),
          ],
        ),
      ),
    );
  }
}
