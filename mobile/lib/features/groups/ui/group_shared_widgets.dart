import 'package:flutter/material.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/features/groups/domain/session_resync.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شريط سعة مجموعة — مرآة بطاقة/تفاصيل الويب: «{count}/{capacity}»
/// + نسبة مئوية + شريط أحمر عند 100% وأساسي قبلها. التسمية تأتي
/// من المتصل (قائمة/تفاصيل بمفتاحيهما).
class GroupCapacityBar extends StatelessWidget {
  const GroupCapacityBar({
    required this.label,
    required this.count,
    required this.capacity,
    super.key,
  });

  final String label;
  final int count;
  final int capacity;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final pct =
        capacity > 0 ? ((count / capacity) * 100).round().clamp(0, 100) : 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
              ),
            ),
            Text(
              '$pct%',
              style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: pct / 100,
            minHeight: 8,
            backgroundColor: colors.soft,
            color: pct >= 100 ? colors.bad : colors.primary,
          ),
        ),
      ],
    );
  }
}

/// توست نتيجة إعادة مزامنة الحصص — مرآة نص الويب: المحذوف/المضاف
/// + قائمة المحفوظة بأثرها إن وجدت.
void showResyncToast(BuildContext context, ResyncResult resync) {
  final l10n = AppLocalizations.of(context);
  // ترتيب وسائط gen-l10n أبجدي: (created, deleted).
  var message = l10n.groups_sessions_resynced(resync.created, resync.deleted);
  if (resync.kept.isNotEmpty) {
    final list = resync.kept
        .map((k) => '${formatDayMonth(l10n, k.date)} ${k.time}')
        .join(', ');
    message = '$message · ${l10n.groups_sessions_kept(list)}';
  }
  showAppSuccessToast(context, message);
}
