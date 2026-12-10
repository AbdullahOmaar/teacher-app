import 'package:flutter/material.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/features/assistant/domain/models/assistant_chat.dart';
import 'package:mister/l10n/app_localizations.dart';

/// ترجمة رسالة نصية مُعلَّبة (مخزنة كمفتاح ARB + معاملات) —
/// المفاتيح الأربعة الوحيدة التي يكتبها الفيوموديل.
String assistantChatText(AppLocalizations l10n, ChatTextMessage message) {
  int paramInt(String key) =>
      message.params[key] is num ? (message.params[key] as num).toInt() : 0;
  return switch (message.textKey) {
    'assistant_stopped_msg' => l10n.assistant_stopped_msg,
    'assistant_executed_msg' => l10n.assistant_executed_msg,
    'assistant_executed_created' =>
      l10n.assistant_executed_created(paramInt('count')),
    'assistant_cancelled_msg' => l10n.assistant_cancelled_msg,
    'assistant_mem_saved_msg' =>
      l10n.assistant_mem_saved_msg('${message.params['value'] ?? ''}'),
    'assistant_batch_partial_msg' =>
      '${l10n.assistant_batch_partial_msg(paramInt('done'), paramInt('skipped'))}'
          '\n${_batchPartialDetail(l10n, '${message.params['detail'] ?? ''}')}',
    _ => message.text ?? '',
  };
}

/// تفصيل خطوات الحزمة المُتخطّاة: «• اسم الأداة: السبب» لكل سطر
/// «toolId\tالسبب» خزّنه الفيوموديل (مرآة فقاعة الويب).
String _batchPartialDetail(AppLocalizations l10n, String detail) {
  return detail.split('\n').where((line) => line.isNotEmpty).map((line) {
    final parts = line.split('\t');
    final tool = parts.first;
    final reason = parts.length > 1 ? parts.sublist(1).join('\t') : '';
    return '• ${batchToolLabel(l10n, tool)}: $reason';
  }).join('\n');
}

/// اسم عرض أداة داخل أسطر الحزمة — مرآة `batchToolLabel` في الويب.
String batchToolLabel(AppLocalizations l10n, String tool) {
  return switch (tool) {
    'add_student' => l10n.assistant_proposal_add_student,
    'generate_sessions' => l10n.assistant_tool_generate_sessions,
    'set_homework' => l10n.assistant_tool_set_homework,
    _ => tool,
  };
}

/// بطاقة اقتراح — مرآة بطاقة الاقتراح في `AssistantPage.tsx`
/// حرفيًا: عنوان عام + عنوان محلول + سطور (تسمية باهتة/قيمة) +
/// أزرار تأكيد/إلغاء/إيقاف أثناء الانتظار (وتاريخ الانتهاء
/// تحتها)، ونص الحالة بعدها.
class AssistantProposalCard extends StatelessWidget {
  const AssistantProposalCard({
    required this.message,
    required this.confirming,
    required this.onConfirm,
    required this.onCancel,
    required this.onStop,
    super.key,
  });

  final ChatProposalMessage message;
  final bool confirming;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsetsDirectional.all(12),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.auto_awesome_outlined,
                size: 20,
                color: colors.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.assistant_proposal_title,
                  style: theme.textTheme.titleSmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(_title(l10n), style: theme.textTheme.bodyMedium),
          const SizedBox(height: 8),
          for (final line in message.lines)
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_lineLabel(l10n, line)}: ',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.muted,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      _lineValue(l10n, line),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          if (message.state == ProposalState.pending) ...[
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: AppButton(
                    label: confirming
                        ? l10n.assistant_confirming
                        : l10n.assistant_confirm,
                    onPressed: confirming ? null : onConfirm,
                    loading: confirming,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AppButton(
                    label: l10n.assistant_cancel,
                    variant: AppButtonVariant.ghost,
                    onPressed: confirming ? null : onCancel,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AppButton(
                    label: l10n.assistant_stop,
                    variant: AppButtonVariant.ghost,
                    onPressed: confirming ? null : onStop,
                  ),
                ),
              ],
            ),
            if (message.expiresAt != null) ...[
              const SizedBox(height: 8),
              Text(
                l10n.assistant_proposal_expires(
                  formatProposalExpiry(l10n, message.expiresAt!),
                ),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.muted,
                ),
              ),
            ],
          ] else
            Text(
              _stateText(l10n),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.muted,
              ),
            ),
        ],
      ),
    );
  }

  String _title(AppLocalizations l10n) {
    return switch (message.titleKey) {
      'assistant_proposal_add_student' => l10n.assistant_proposal_add_student,
      'assistant_proposal_set_homework_done' =>
        l10n.assistant_proposal_set_homework_done,
      'assistant_proposal_set_homework_missing' =>
        l10n.assistant_proposal_set_homework_missing,
      'assistant_proposal_generate_sessions' =>
        l10n.assistant_proposal_generate_sessions(
          message.titleMonth ?? '',
        ),
      'assistant_proposal_batch' => l10n.assistant_proposal_batch,
      'assistant_proposal_alert_rule' => l10n.assistant_proposal_alert_rule,
      'assistant_proposal_delete_alert_rule' =>
        l10n.assistant_proposal_delete_alert_rule,
      'assistant_proposal_reminder' => l10n.assistant_proposal_reminder,
      'assistant_proposal_mem_remember' => l10n.assistant_proposal_mem_remember,
      'assistant_proposal_mem_forget' => l10n.assistant_proposal_mem_forget,
      _ => message.tool,
    };
  }

  String _lineLabel(AppLocalizations l10n, ProposalLine line) {
    return switch (line.labelKey) {
      'assistant_field_name' => l10n.assistant_field_name,
      'assistant_field_group' => l10n.assistant_field_group,
      'assistant_field_phone' => l10n.assistant_field_phone,
      'assistant_field_grade' => l10n.assistant_field_grade,
      'assistant_field_student' => l10n.assistant_field_student,
      'assistant_field_session' => l10n.assistant_field_session,
      'assistant_field_month' => l10n.assistant_field_month,
      'assistant_field_condition' => l10n.assistant_field_condition,
      'assistant_field_note' => l10n.assistant_field_note,
      'assistant_field_due_date' => l10n.assistant_field_due_date,
      'assistant_field_mem_key' => l10n.assistant_field_mem_key,
      'assistant_field_mem_value' => l10n.assistant_field_mem_value,
      'assistant_batch_skipped_label' => l10n.assistant_batch_skipped_label,
      'assistant_proposal_add_student' => l10n.assistant_proposal_add_student,
      'assistant_proposal_set_homework_done' =>
        l10n.assistant_proposal_set_homework_done,
      'assistant_proposal_set_homework_missing' =>
        l10n.assistant_proposal_set_homework_missing,
      'assistant_proposal_generate_sessions' =>
        l10n.assistant_proposal_generate_sessions(
          '${line.labelParams['month'] ?? ''}',
        ),
      _ => line.labelRaw ?? '',
    };
  }

  String _lineValue(AppLocalizations l10n, ProposalLine line) {
    int paramInt(String key) => line.valueParams[key] is num
        ? (line.valueParams[key] as num).toInt()
        : 0;
    return switch (line.valueKey) {
      'assistant_group_recovered_line' => l10n.assistant_group_recovered_line(
          '${line.valueParams['resolved'] ?? ''}',
          '${line.valueParams['written'] ?? ''}',
        ),
      'assistant_alert_condition_absence' =>
        l10n.assistant_alert_condition_absence(paramInt('count')),
      'assistant_alert_delete_all' => l10n.assistant_alert_delete_all,
      'assistant_mem_forget_all' => l10n.assistant_mem_forget_all,
      'assistant_batch_skipped_value' =>
        '${batchToolLabel(l10n, '${line.valueParams['tool'] ?? ''}')} — '
            '${line.valueParams['reason'] ?? ''}',
      _ => line.value,
    };
  }

  String _stateText(AppLocalizations l10n) {
    return switch (message.state) {
      ProposalState.executed => l10n.assistant_executed_msg,
      ProposalState.cancelled => l10n.assistant_cancelled_msg,
      ProposalState.stopped => l10n.assistant_stopped_msg,
      ProposalState.failed => l10n.assistant_failed_msg,
      ProposalState.pending => '',
    };
  }
}

/// تنسيق تاريخ انتهاء الاقتراح يدويًا من مفاتيح `format_day_*` /
/// `format_month_*` + وقت 12 ساعة — مرآة `formatDateTimeAr` في
/// الويب، بلا `DateFormat` (درس F2-T6: يرمي في اختبارات الوحدة).
String formatProposalExpiry(AppLocalizations l10n, DateTime expiresAt) {
  final time =
      '${expiresAt.hour.toString().padLeft(2, '0')}:${expiresAt.minute.toString().padLeft(2, '0')}:00';
  return '${formatFullDate(l10n, expiresAt)}، ${formatTimeOfDay(time)}';
}
