// بطاقة تعريف الخاصية الجديدة — مرآة `FeatureIntro` في الويب.
// تظهر مرة واحدة أعلى صفحة الخاصية عند أول فتح لها، وزرّها
// يختمها «شوهدت» فتختفي هي وشارتها نهائياً لهذا الجهاز.
// لا تُعرَض إطلاقاً حتى تُعرف حالة «شوهدت» ولا لخاصية غير
// مسجلة أو مختومة (مرآة `hooks.ts` في الويب).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/features/new_features/domain/new_features.dart';
import 'package:mister/features/new_features/ui/new_features_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

String _title(AppLocalizations l10n, NewFeatureDef def) => switch (def.id) {
      'assistant-deterministic' => l10n.whatsnew_assistant_title,
      'platform-announcements' => l10n.whatsnew_announcements_title,
      'support-tickets' => l10n.whatsnew_support_title,
      'teacher-feedback' => l10n.whatsnew_feedback_title,
      _ => l10n.whatsnew_assistant_title,
    };

String _body(AppLocalizations l10n, NewFeatureDef def) => switch (def.id) {
      'assistant-deterministic' => l10n.whatsnew_assistant_body,
      'platform-announcements' => l10n.whatsnew_announcements_body,
      'support-tickets' => l10n.whatsnew_support_body,
      'teacher-feedback' => l10n.whatsnew_feedback_body,
      _ => l10n.whatsnew_assistant_body,
    };

/// بطاقة تعريف لخاصية مسجلة — سطر واحد أعلى صفحتها.
/// الاستخدام: `const FeatureIntro(featureId: 'support-tickets')`.
class FeatureIntro extends ConsumerWidget {
  const FeatureIntro({required this.featureId, super.key});

  final String featureId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final def = featureById(featureId);
    final seen = ref.watch(newFeaturesViewModelProvider);
    if (def == null || seen == null || seen.contains(featureId)) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 0),
      child: AppCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: colors.primary,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.auto_awesome_outlined,
                size: 22,
                color: colors.onPrimary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.whatsnew_intro_kicker,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _title(l10n, def),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _body(l10n, def),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.muted,
                    ),
                  ),
                  const SizedBox(height: 12),
                  AppButton(
                    label: l10n.whatsnew_dismiss,
                    onPressed: () => ref
                        .read(newFeaturesViewModelProvider.notifier)
                        .markSeen(featureId),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
