// صفحة إعلانات المنصة — عقود v3.0 §9-5 (F3-T8).
// مرآة `AnnouncementsPage.tsx`: بطاقة تعريف (`platform-announcements`)
// أعلى الصفحة، ثم البطاقات (نوع + عنوان + تاريخ + جسم)؛ الدالة
// غائبة (0065) ⇒ «قريبًا» مصممة؛ خطأ ⇒ إعادة محاولة.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/new_features/ui/feature_intro_view.dart';
import 'package:mister/features/support/domain/models/support.dart';
import 'package:mister/features/support/ui/announcements_view_model.dart';
import 'package:mister/features/support/ui/support_l10n.dart';
import 'package:mister/l10n/app_localizations.dart';

IconData _kindIcon(AnnouncementKind kind) => switch (kind) {
      AnnouncementKind.update => Icons.campaign_outlined,
      AnnouncementKind.maintenance => Icons.build_outlined,
      AnnouncementKind.general => Icons.info_outline,
    };

class AnnouncementsView extends ConsumerWidget {
  const AnnouncementsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final theme = Theme.of(context);
    final state = ref.watch(announcementsViewModelProvider);
    final vm = ref.read(announcementsViewModelProvider.notifier);

    Widget body;
    switch (state) {
      case UiInitial() || UiLoading():
        body = const LoadingState();
      case UiError():
        body = ErrorState(
          message: l10n.support_announcements_load_error,
          onRetry: vm.load,
        );
      case UiData(:final value):
        if (value == null) {
          // 0065 غير مطبّقة بعد — الدالة غائبة ⇒ «قريبًا» مصممة.
          body = EmptyState(
            icon: Icons.campaign_outlined,
            title: l10n.support_announcements_coming_soon_title,
            hint: l10n.support_announcements_coming_soon_hint,
          );
        } else if (value.isEmpty) {
          body = EmptyState(
            icon: Icons.campaign_outlined,
            title: l10n.support_announcements_title,
            hint: l10n.support_announcements_empty,
          );
        } else {
          body = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 0),
                child: Text(
                  l10n.support_announcements_intro,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.muted,
                  ),
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.all(16),
                  physics: const BouncingScrollPhysics(),
                  itemCount: value.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
              final ann = value[index];
              final published = DateTime.tryParse(ann.publishedAt);
              final subtitle = [
                announcementKindLabel(l10n, ann.kind),
                if (published != null) formatFullDate(l10n, published),
                if (ann.kind == AnnouncementKind.maintenance &&
                    ann.scheduledAt != null)
                  () {
                    final scheduled = DateTime.tryParse(ann.scheduledAt!);
                    return scheduled == null
                        ? ''
                        : '${l10n.support_scheduled_label}: '
                            '${formatFullDate(l10n, scheduled)}';
                  }(),
              ].where((s) => s.isNotEmpty).join(' · ');
              return AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(_kindIcon(ann.kind), size: 20, color: colors.primary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            ann.title,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.muted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(ann.body, style: theme.textTheme.bodyMedium),
                  ],
                ),
              );
            },
                ),
              ),
            ],
          );
        }
    }

    return Scaffold(
      appBar: AppBar(title: Text(l10n.support_announcements_title)),
      body: Column(
        children: [
          const FeatureIntro(featureId: 'platform-announcements'),
          Expanded(child: body),
        ],
      ),
    );
  }
}
