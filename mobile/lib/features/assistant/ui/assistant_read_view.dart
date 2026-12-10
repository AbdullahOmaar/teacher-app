import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/features/assistant/domain/models/assistant_chat.dart';
import 'package:mister/l10n/app_localizations.dart';

/// عرض نتيجة قراءة منظمة — مرآة `ReadResult` + `ResultBars` +
/// `ReadActions` في `AssistantPage.tsx` حرفيًا: نص الإجابة
/// المختصر عند حضوره، وإلا عرض هيكلي حسب الأداة، وأداة غير
/// معروفة ← أسطر «تسمية: قيمة» مصممة (لا JSON خام أبدًا)،
/// وأشرطة نسب وزرّا نسخ/مشاركة تحت النتيجة.
class AssistantReadView extends StatelessWidget {
  const AssistantReadView({
    required this.tool,
    required this.result,
    this.answerText,
    super.key,
  });

  final String tool;
  final Map<String, Object?> result;
  final String? answerText;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final shareText = readShareText(
      result,
      answerText,
      l10n.settings_join_separator,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _resultBody(context),
        _ResultBars(tool: tool, result: result),
        if (shareText.isNotEmpty) _ReadActions(text: shareText),
      ],
    );
  }

  Widget _resultBody(BuildContext context) {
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
      default:
        break;
    }
    // نص الإجابة المختصر من الدالة: عند حضوره يُعرض نصًا واحدًا
    // بدل التفكيك الهيكلي (مرآة الويب).
    if (answerText != null && answerText!.isNotEmpty) {
      return Text(answerText!, style: bodyStyle);
    }
    switch (tool) {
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
        // احتياطي مصمم لأي أداة قراءة غير معروفة الشكل
        // (group_report/compare_groups وغيرها): أسطر
        // «تسمية: قيمة» — الـJSON الخام لا يصل للشاشة أبدًا.
        final entries = genericReadEntries(
          result,
          l10n.settings_join_separator,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.assistant_read_generic_title, style: titleStyle),
            const SizedBox(height: 4),
            if (entries.isEmpty)
              Text(l10n.assistant_read_generic_empty, style: bodyStyle)
            else
              for (final entry in entries)
                Padding(
                  padding: const EdgeInsetsDirectional.only(bottom: 2),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${entry.label}: ', style: mutedStyle),
                      Expanded(
                        child: Text(
                          entry.value,
                          style: bodyStyle?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
          ],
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

/// أشرطة النسب في بطاقات النتائج — مرآة `ResultBars` في الويب.
class _ResultBars extends StatelessWidget {
  const _ResultBars({required this.tool, required this.result});

  final String tool;
  final Map<String, Object?> result;

  @override
  Widget build(BuildContext context) {
    final bars = resultBars(tool, result);
    if (bars.isEmpty) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final mutedStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: colors.muted,
        );
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final bar in bars)
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          bar.labelKey == 'assistant_bar_homework_rate'
                              ? l10n.assistant_bar_homework_rate
                              : bar.labelRaw ?? '',
                          style: mutedStyle,
                        ),
                      ),
                      Text('${bar.rate}%', style: mutedStyle),
                    ],
                  ),
                  const SizedBox(height: 2),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: (bar.rate / 100).clamp(0, 1).toDouble(),
                      minHeight: 6,
                      backgroundColor: colors.soft,
                      color: colors.primary,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// نسخ/مشاركة نتيجة الاستعلام — مرآة `ReadActions` في الويب:
/// فشل الحافظة/إلغاء المشاركة بلا أثر مرئي (المحتوى ظاهر أصلًا).
class _ReadActions extends StatefulWidget {
  const _ReadActions({required this.text});

  final String text;

  @override
  State<_ReadActions> createState() => _ReadActionsState();
}

class _ReadActionsState extends State<_ReadActions> {
  bool _copied = false;

  Future<void> _copy() async {
    try {
      await Clipboard.setData(ClipboardData(text: widget.text));
      if (!mounted) return;
      setState(() => _copied = true);
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) setState(() => _copied = false);
      });
    } catch (_) {
      // الحافظة غير متاحة في هذا السياق — بلا أثر مرئي.
    }
  }

  Future<void> _share() async {
    try {
      await SharePlus.instance.share(ShareParams(text: widget.text));
    } catch (_) {
      // إلغاء المستخدم لورقة المشاركة — ليس خطأً يُعرض.
      await _copy();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    Widget action(IconData icon, String label, VoidCallback onTap) {
      return Material(
        color: colors.soft,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 10,
              vertical: 6,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 14, color: colors.muted),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.muted,
                      ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 8),
      child: Wrap(
        spacing: 6,
        children: [
          action(
            _copied ? Icons.check : Icons.copy_outlined,
            _copied ? l10n.assistant_copied_msg : l10n.assistant_copy_result,
            _copy,
          ),
          action(
            Icons.share_outlined,
            l10n.assistant_share_result,
            _share,
          ),
        ],
      ),
    );
  }
}
