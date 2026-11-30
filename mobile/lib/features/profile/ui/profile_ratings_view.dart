import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/profile/data/profile_models.dart';
import 'package:mister/features/profile/ui/profile_l10n.dart';
import 'package:mister/features/profile/ui/profile_ratings_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شاشة إدارة التقييمات الواردة (F3-T5 — عقود v3.3 §9-3).
///
/// مرآة `ProfileRatingsPage.tsx`: تلميح + قائمة كل التقييمات
/// بما فيها المخفي (شارة `profile_hidden_chip`) + زر واحد لكل
/// تقييم: إخفاء/إظهار عبر `setRatingHidden`. **لا تعديل نص ولا
/// حذف أبدًا** — سلامة إشراف بالتصميم.
class ProfileRatingsView extends ConsumerWidget {
  const ProfileRatingsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(profileRatingsViewModelProvider);
    final vm = ref.read(profileRatingsViewModelProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.profile_ratings_manage_title)),
      body: switch (state.status) {
        UiInitial() => const LoadingState(),
        UiLoading() => const LoadingState(),
        UiError(error: final e) => Center(
            child: ErrorState(
              message: localizeAppError(l10n, e),
              onRetry: vm.load,
            ),
          ),
        UiData() => state.ratings.isEmpty
            ? Center(
                child: EmptyState(
                  icon: Icons.star_outline,
                  title: l10n.profile_empty_manage_ratings,
                ),
              )
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: state.ratings.length + 1,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        l10n.profile_ratings_manage_hint,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    );
                  }
                  final rating = state.ratings[index - 1];
                  return _RatingCard(rating: rating, state: state, vm: vm);
                },
              ),
      },
    );
  }
}

class _RatingCard extends ConsumerWidget {
  const _RatingCard({
    required this.rating,
    required this.state,
    required this.vm,
  });

  final TeacherRating rating;
  final ProfileRatingsState state;
  final ProfileRatingsViewModel vm;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final theme = Theme.of(context);
    final name = state.reviewerName(rating);
    final fromText = rating.reviewerKind == ProfileReviewerKind.guardian
        ? l10n.profile_from_guardian(name)
        : l10n.profile_from_student(name);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(fromText, style: theme.textTheme.titleMedium),
              ),
              if (rating.isHidden)
                AppBadge(
                  label: l10n.profile_hidden_chip,
                  tone: AppBadgeTone.warn,
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              for (var i = 1; i <= 5; i++)
                Icon(
                  i <= rating.stars ? Icons.star : Icons.star_border,
                  size: 20,
                  color: colors.warn,
                ),
            ],
          ),
          if (rating.comment != null && rating.comment!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(rating.comment!, style: theme.textTheme.bodyMedium),
          ],
          const SizedBox(height: 12),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: AppButton(
              label: rating.isHidden
                  ? l10n.profile_show_action
                  : l10n.profile_hide_action,
              variant: AppButtonVariant.soft,
              onPressed: () async {
                await vm.toggleHidden(rating);
                if (context.mounted) {
                  final after = ref.read(profileRatingsViewModelProvider);
                  final message = after.messageKey;
                  final error = after.errorKey;
                  if (message != null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(profileMessageText(l10n, message)),
                      ),
                    );
                  } else if (error != null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(localizeErrorKey(l10n, error)),
                      ),
                    );
                  }
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}
