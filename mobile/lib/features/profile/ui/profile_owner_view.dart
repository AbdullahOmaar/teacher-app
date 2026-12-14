import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/profile/ui/public_profile_view.dart';
import 'package:mister/l10n/app_localizations.dart';

/// سلَغ صفحة المدرّس الحالي — الويب بيحوّل `/settings/profile` لـ
/// `/profile` ويعرض صفحة المالك المستقلة (نفس مكوّنات الصفحة العامة
/// بسياق المالك). فلاتر ماعندهاش صفحة مالك منفصلة، فأول خطوة: قراءة
/// سلَغ المدرّس الحالي وعرض صفحته بنفس تصميم الصفحة العامة.
final ownerProfileSlugProvider = FutureProvider<String?>((ref) async {
  final teacherId = await ref.watch(currentTeacherIdProvider.future);
  final profile = await ref.read(profileRepositoryProvider).myProfile(
        teacherId,
      );
  final slug = profile?.slug.trim();
  return (slug == null || slug.isEmpty) ? null : slug;
});

/// `/profile` — مرآة مسار الويب: صفحة المدرّس الحالي.
class ProfileOwnerView extends ConsumerWidget {
  const ProfileOwnerView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(ownerProfileSlugProvider);
    return state.when(
      loading: () => const Scaffold(body: LoadingState()),
      error: (error, _) => Scaffold(
        body: Center(
          child: ErrorState(
            message: localizeAppError(
              l10n,
              error is AppError ? error : AppError.unknown(),
            ),
            onRetry: () => ref.invalidate(ownerProfileSlugProvider),
          ),
        ),
      ),
      data: (slug) => slug == null
          ? Scaffold(
              body: Center(
                child: EmptyState(
                  icon: Icons.person_outline,
                  title: l10n.profile_page_not_found_title,
                  hint: l10n.profile_page_not_found_hint,
                ),
              ),
            )
          : PublicProfileView(slug: slug),
    );
  }
}
