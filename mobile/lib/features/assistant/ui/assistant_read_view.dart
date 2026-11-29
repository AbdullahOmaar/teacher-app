import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/features/assistant/domain/models/assistant_chat.dart';
import 'package:mister/l10n/app_localizations.dart';

/// عرض نتيجة قراءة منظمة — مرآة `ReadResult` في
/// `AssistantPage.tsx` حرفيًا (نفس العناوين والحقول والفراغات؛
/// وأداة غير معروفة ← JSON حرفي باتجاه LTR).
class AssistantReadView extends StatelessWidget {
  const AssistantReadView({
    required this.tool,
    required this.result,
    super.key,
  });

  final String tool;
  final Map<String, Object?> result;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final titleStyle = theme.textTheme.titleSmall;
    final bodyStyle = theme.textTheme.bodyMedium;
    final mutedStyle = theme.textTheme.bodyMedium?.copyWith(
      color: context.appColors.muted,
    );
    switch (tool) {
      case 'assistant_answer':
        return Text(readStr(result['text']), style: bodyStyle);
      case 'unpaid_students':
        final lines = readRecords(result['students']);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.assistant_read_unpaid_title, style: titleStyle),
            const SizedBox(height: 4),
            Text(
              l10n.assistant_read_unpaid_total(
                formatAmount(readNum(result['total_balance']).toDouble()),
                readNum(result['count']).toInt(),
              ),
              style: mutedStyle,
            ),
            const SizedBox(height: 6),
            for (final line in lines)
              Text(
                l10n.assistant_read_unpaid_line(
                      readStr(line['name']).isNotEmpty
                          ? readStr(line['name'])
                          : readStr(line['student_id']),
                      formatAmount(
                        readNum(line['balance']).toDouble(),
                      ),
                    ) +
                    (readNum(line['overdue_balance']) > 0
                        ? l10n.assistant_read_unpaid_overdue(
                            formatAmount(
                              readNum(line['overdue_balance']).toDouble(),
                            ),
                          )
                        : ''),
                style: bodyStyle,
              ),
          ],
        );
      case 'absence_summary':
        final lines = readRecords(result['students']);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.assistant_read_absence_title, style: titleStyle),
            const SizedBox(height: 4),
            if (lines.isEmpty)
              Text(l10n.assistant_read_absence_empty, style: bodyStyle)
            else ...[
              Text(
                l10n.assistant_read_absence_total(
                  readNum(result['total_absences']).toInt(),
                ),
                style: mutedStyle,
              ),
              const SizedBox(height: 6),
              for (final line in lines)
                Text(
                  l10n.assistant_read_absence_line(
                    readStr(line['name']).isNotEmpty
                        ? readStr(line['name'])
                        : readStr(line['student_id']),
                    readNum(line['absences']).toInt(),
                  ),
                  style: bodyStyle,
                ),
            ],
          ],
        );
      case 'collection_summary':
        final byMethod = result['by_method'];
        final entries = byMethod is Map
            ? byMethod.entries.toList()
            : const <MapEntry<Object?, Object?>>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.assistant_read_collection_title, style: titleStyle),
            const SizedBox(height: 4),
            Text(
              l10n.assistant_read_collection_total(
                formatAmount(readNum(result['total']).toDouble()),
                readNum(result['count']).toInt(),
              ),
              style: bodyStyle,
            ),
            const SizedBox(height: 6),
            for (final entry in entries)
              Text(
                l10n.assistant_read_collection_method(
                  _methodLabel(l10n, readStr(entry.key)),
                  formatAmount(readNum(entry.value).toDouble()),
                ),
                style: mutedStyle,
              ),
          ],
        );
      case 'homework_summary':
        final session = result['session'];
        if (session is! Map) {
          return Text(
            l10n.assistant_read_homework_no_session,
            style: bodyStyle,
          );
        }
        final pendingNames = readRecords(result['pending_students'])
            .map(
              (s) => readStr(s['name']).isNotEmpty
                  ? readStr(s['name'])
                  : readStr(s['student_id']),
            )
            .join(l10n.settings_join_separator);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.assistant_read_homework_title(
                readStr(session['session_date']),
              ),
              style: titleStyle,
            ),
            const SizedBox(height: 4),
            Text(
              l10n.assistant_read_homework_summary(
                readNum(result['attended']).toInt(),
                readNum(result['submitted']).toInt(),
                readNum(result['pending']).toInt(),
              ),
              style: bodyStyle,
            ),
            if (pendingNames.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                l10n.assistant_read_homework_pending(pendingNames),
                style: mutedStyle,
              ),
            ],
          ],
        );
      case 'sessions_overview':
        final lines = readRecords(result['sessions']);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.assistant_read_sessions_title(
                readStr(result['month']),
              ),
              style: titleStyle,
            ),
            const SizedBox(height: 4),
            Text(
              l10n.assistant_read_sessions_count(
                readNum(result['count']).toInt(),
              ),
              style: bodyStyle,
            ),
            const SizedBox(height: 6),
            for (final line in lines)
              Text(
                l10n.assistant_read_sessions_line(
                  readStr(line['session_date']),
                  _sessionTime(readStr(line['start_time'])),
                ),
                style: mutedStyle,
              ),
          ],
        );
      default:
        return Directionality(
          textDirection: TextDirection.ltr,
          child: Text(
            const JsonEncoder.withIndent('  ').convert(result),
            style: theme.textTheme.bodySmall,
          ),
        );
    }
  }

  /// خريطة طرق الدفع — مرآة `METHOD_KEYS` في الويب حرفيًا.
  String _methodLabel(AppLocalizations l10n, String method) {
    return switch (method) {
      'cash' => l10n.assistant_method_cash,
      'instapay' => l10n.assistant_method_instapay,
      'wallet' => l10n.assistant_method_wallet,
      'card' => l10n.assistant_method_card,
      _ => l10n.assistant_method_other,
    };
  }

  /// وقت بدء حصة — فارغ يمر فارغًا (لا `int.parse` على فراغ).
  String _sessionTime(String startTime) {
    if (startTime.isEmpty) return '';
    return formatTimeOfDay(startTime);
  }
}
