// حصص اليوم في الرئيسية — مرآة `TodaySessionCard` في الويب:
// اسم المجموعة وشارات إضافية/منقولة/ملغاة، ميتا وقت/مدة/قاعة،
// وشيب تقدم تحضير (تحضير x/y، تم، مفيش طلاب، خطأ بإعادة
// محاولة)؛ الملغاة شفافة بلا شيب وبلا فتح حضور.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/home/data/home_repository.dart';
import 'package:mister/features/home/ui/home_view_model.dart';
import 'package:mister/features/schedule/domain/models/session.dart';
import 'package:mister/l10n/app_localizations.dart';

class HomeTodaySessions extends StatelessWidget {
  const HomeTodaySessions({
    required this.data,
    required this.onRetryProgress,
    super.key,
  });

  final HomeData data;
  final VoidCallback onRetryProgress;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final sessions = data.todaySessions;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.home_today_title,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        if (sessions.isEmpty)
          AppCard(
            child: EmptyState(
              icon: Icons.event_busy_outlined,
              title: l10n.home_today_empty_title,
              hint: l10n.home_today_empty_hint,
            ),
          )
        else
          for (final session in sessions) ...[
            _TodaySessionCard(
              homeSession: session,
              data: data,
              onRetryProgress: onRetryProgress,
            ),
            const SizedBox(height: 12),
          ],
      ],
    );
  }
}

class _TodaySessionCard extends StatelessWidget {
  const _TodaySessionCard({
    required this.homeSession,
    required this.data,
    required this.onRetryProgress,
  });

  final HomeSession homeSession;
  final HomeData data;
  final VoidCallback onRetryProgress;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final session = homeSession.session;
    final cancelled = session.status == SessionStatus.cancelled;
    final meta = [
      formatTimeOfDay(session.startTime),
      l10n.home_hero_minutes('${session.durationMinutes}'),
      if (homeSession.groupRoom != null && homeSession.groupRoom!.isNotEmpty)
        homeSession.groupRoom!,
    ].join(' • ');
    return Opacity(
      opacity: cancelled ? 0.7 : 1,
      child: AppCard(
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        homeSession.groupName,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (session.kind == SessionKind.extra)
                        AppBadge(
                          label: l10n.home_today_extra,
                          tone: AppBadgeTone.primary,
                        )
                      else if (session.kind == SessionKind.moved)
                        AppBadge(
                          label: l10n.home_today_moved,
                          tone: AppBadgeTone.primary,
                        ),
                      if (cancelled)
                        AppBadge(
                          label: l10n.home_today_cancelled,
                          tone: AppBadgeTone.neutral,
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    meta,
                    style: TextStyle(fontSize: 13.5, color: colors.muted),
                  ),
                ],
              ),
            ),
            if (!cancelled) ...[
              const SizedBox(width: 8),
              _progressChip(context),
            ],
          ],
        ),
      ),
    );
  }

  Widget _progressChip(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final session = homeSession.session;
    if (data.snapshot.progressError) {
      return _ChipButton(
        label: l10n.home_today_progress_error,
        icon: Icons.close,
        foreground: colors.badText,
        background: colors.badSoft,
        border: colors.bad.withValues(alpha: 0.3),
        onTap: onRetryProgress,
      );
    }
    final progress = data.snapshot.progress;
    if (progress == null) {
      // خانة محجوزة بأبعاد الشيب بلا نص مؤقت (3A-341 في الويب).
      return const SizedBox(width: 104, height: 48);
    }
    final total = progress.activeCountsByGroup[session.groupId] ?? 0;
    final done = progress.markedBySession[session.id] ?? 0;
    if (total == 0) {
      return Text(
        l10n.home_today_no_students,
        style: TextStyle(fontSize: 12, color: colors.muted),
      );
    }
    final complete = done >= total;
    return _ChipButton(
      label: complete
          ? l10n.home_today_done(done)
          : l10n.home_today_mark('$done', '$total'),
      foreground: complete ? colors.okText : colors.primary,
      background: complete ? colors.okSoft : colors.soft,
      border: (complete ? colors.ok : colors.primary).withValues(alpha: 0.3),
      onTap: () => context.push('/attendance/${session.id}'),
    );
  }
}

class _ChipButton extends StatelessWidget {
  const _ChipButton({
    required this.label,
    required this.foreground,
    required this.background,
    required this.border,
    required this.onTap,
    this.icon,
  });

  final String label;
  final Color foreground;
  final Color background;
  final Color border;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15, color: foreground),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: foreground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
