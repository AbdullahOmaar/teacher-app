import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/data/supabase_service.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_avatar.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/profile/data/profile_models.dart';
import 'package:mister/features/profile/data/profile_validators.dart';
import 'package:mister/features/profile/ui/profile_media_widgets.dart';
import 'package:mister/features/profile/ui/account_id_card.dart';
import 'package:mister/features/profile/ui/published_course_card.dart';
import 'package:mister/features/profile/ui/public_profile_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:share_plus/share_plus.dart';

/// الصفحة العامة الأصلية داخل التطبيق — مزامنة 2026-12-10،
/// مرآة `PublicProfilePage.tsx` + `ProfileView.tsx` + `CourseSheet.tsx`:
/// ترويسة غلاف/أفاتار، تبويبات (نبذة/مجموعات/كورسات/مراجعات)،
/// زر حجز + شريط سفلي ثابت لغير المالك عند توفر الحجز، قارئ
/// مقالات، مشغّل كورسات بدروسه، والمالك يعدّل في مكانه.
/// سطح الحجز نفسه (`/book`) ما زال ويبًا حتى حسم قرار الأسطح
/// العامة — الزر يفتحه خارجيًا إن هُيئ الأصل، وإلا حالة مصممة.
/// عدد الطلاب — سطر «{count} طالب» تحت الـhandle في صفحة المالك.
final ownerStudentsCountProvider = FutureProvider<int?>((ref) async {
  final teacherId = await ref.watch(currentTeacherIdProvider.future);
  final students = await ref.read(studentsRepositoryProvider).list(teacherId);
  return students.length;
});

/// أيقونة الغلاف البديلة — مثبّتة أعلى الترويسة عشان ما تتداخلش مع
/// الاسم والـhandle (الترويسة أطول عند المالك بسبب شارة الخطة).
class _CoverPlaceholderIcon extends StatelessWidget {
  const _CoverPlaceholderIcon();

  @override
  Widget build(BuildContext context) {
    return const Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: EdgeInsets.only(top: 48),
        child: Icon(Icons.image_outlined, size: 48),
      ),
    );
  }
}

/// سطر «{count} طالب» في ترويسة صفحة المالك.
class _OwnerStudentsLine extends ConsumerWidget {
  const _OwnerStudentsLine();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final count = ref.watch(ownerStudentsCountProvider).valueOrNull;
    if (count == null) return const SizedBox.shrink();
    return Text(
      l10n.profile_students_line(count),
      style: Theme.of(context)
          .textTheme
          .bodySmall
          ?.copyWith(color: context.appColors.muted),
    );
  }
}

class PublicProfileView extends ConsumerWidget {
  const PublicProfileView({required this.slug, super.key});

  final String slug;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(publicProfileViewModelProvider(slug));
    final vm = ref.read(publicProfileViewModelProvider(slug).notifier);
    if (state.notFound) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: EmptyState(
            icon: Icons.visibility_off_outlined,
            title: l10n.profile_page_not_found_title,
            hint: l10n.profile_page_not_found_hint,
          ),
        ),
      );
    }
    return switch (state.status) {
      UiInitial() || UiLoading() => Scaffold(
          appBar: AppBar(),
          body: const LoadingState(),
        ),
      UiError(error: final e) => Scaffold(
          appBar: AppBar(),
          body: Center(
            child: ErrorState(
              message: localizeAppError(l10n, e),
              onRetry: vm.load,
            ),
          ),
        ),
      UiData(value: final profile) =>
        _Loaded(profile: profile, isOwner: state.isOwner),
    };
  }
}

class _Loaded extends StatelessWidget {
  const _Loaded({required this.profile, required this.isOwner});

  final PublicProfile profile;
  final bool isOwner;

  bool get _showBooking => !isOwner && profile.bookingAvailable;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final theme = Theme.of(context);
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        body: NestedScrollView(
          headerSliverBuilder: (context, _) => [
            SliverAppBar(
              expandedHeight: isOwner ? 250 : 220,
              pinned: true,
              stretch: true,
              flexibleSpace: FlexibleSpaceBar(
                stretchModes: const [StretchMode.zoomBackground],
                collapseMode: CollapseMode.parallax,
                background: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (profile.coverImageUrl != null)
                      Image.network(
                        profile.coverImageUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          color: colors.soft,
                          child: const _CoverPlaceholderIcon(),
                        ),
                      )
                    else
                      Container(
                        color: colors.soft,
                        child: const _CoverPlaceholderIcon(),
                      ),
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            colors.bg.withValues(alpha: 0.55),
                            colors.bg,
                          ],
                          stops: const [0.4, 0.75, 1],
                        ),
                      ),
                    ),
                    PositionedDirectional(
                      start: 16,
                      end: 16,
                      bottom: 12,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          AppAvatar(
                            name: profile.displayName,
                            size: 72,
                            imageUrl: profile.avatarUrl,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  profile.displayName,
                                  style: theme.textTheme.titleLarge,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  '@${profile.slug}',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: colors.muted,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (isOwner) const _OwnerStudentsLine(),
                                if (isOwner && profile.planSlug != null) ...[
                                  const SizedBox(height: 4),
                                  AppBadge(
                                    label: switch (profile.planSlug) {
                                      'pro' || 'pilot' => l10n.profile_plan_pro,
                                      'center' => l10n.profile_plan_center,
                                      _ => l10n.profile_plan_free,
                                    },
                                    tone: AppBadgeTone.primary,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Row(
                  children: [
                    if (isOwner) ...[
                      // زر التعديل أوسع من «مشاركة» زي الويب — العنوان
                      // كامل بلا قص.
                      Expanded(
                        child: AppButton(
                          label: l10n.profile_edit_profile,
                          icon: Icons.edit_outlined,
                          onPressed: () => context.push('/profile-page'),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ] else if (_showBooking) ...[
                      Expanded(
                        child: AppButton(
                          label: l10n.profile_book_now,
                          icon: Icons.event_available_outlined,
                          onPressed: () => _openBooking(context),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    // المالك: «مشاركة» بعرض ثابت صغير و«تعديل» بياخد
                    // الباقي — زي الويب والنصين كاملين بلا قص. غير
                    // المالك: نفس التوزيع القديم بلا تغيير.
                    if (isOwner)
                      SizedBox(
                        width: 132,
                        child: AppButton(
                          label: l10n.profile_share,
                          icon: Icons.share_outlined,
                          variant: AppButtonVariant.soft,
                          onPressed: () => _share(context),
                        ),
                      )
                    else
                      Expanded(
                        child: AppButton(
                          label: l10n.profile_share,
                          icon: Icons.share_outlined,
                          variant: AppButtonVariant.soft,
                          onPressed: () => _share(context),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (isOwner)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: AccountIdCard(),
                ),
              ),
            SliverPersistentHeader(
              pinned: true,
              delegate: _TabBarDelegate(
                TabBar(
                  isScrollable: true,
                  tabs: [
                    Tab(text: l10n.profile_tab_about),
                    Tab(text: l10n.profile_tab_groups),
                    Tab(text: l10n.profile_tab_courses),
                    Tab(text: l10n.profile_tab_reviews),
                  ],
                ),
              ),
            ),
          ],
          body: TabBarView(
            children: [
              _AboutTab(profile: profile, isOwner: isOwner),
              _GroupsTab(),
              _CoursesTab(profile: profile),
              _ReviewsTab(profile: profile),
            ],
          ),
        ),
        bottomNavigationBar: _showBooking
            ? SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: AppButton(
                    label: l10n.profile_book_now,
                    icon: Icons.event_available_outlined,
                    full: true,
                    onPressed: () => _openBooking(context),
                  ),
                ),
              )
            : null,
      ),
    );
  }

  Future<void> _openBooking(BuildContext context) async {
    final origin = AppConfig.webOrigin;
    if (origin.isEmpty) {
      // أصل الويب غير مهيأ بعد — حالة مصممة لا خطأ خام.
      showAppToast(context, AppLocalizations.of(context).common_schema_missing);
      return;
    }
    await openExternalUrl('$origin/book?p=${profile.slug}');
  }

  Future<void> _share(BuildContext context) async {
    final origin = AppConfig.webOrigin;
    final url = origin.isEmpty
        ? '/t/${profile.slug}'
        : buildPublicProfileUrl(origin, profile.slug);
    try {
      final result = await Share.shareUri(Uri.parse(url));
      if (result.status == ShareResultStatus.unavailable) {
        await Clipboard.setData(ClipboardData(text: url));
        if (context.mounted) {
          showAppSuccessToast(
            context,
            AppLocalizations.of(context).profile_share_copied,
          );
        }
      }
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: url));
      if (context.mounted) {
        showAppSuccessToast(
          context,
          AppLocalizations.of(context).profile_share_copied,
        );
      }
    }
  }
}

class _TabBarDelegate extends SliverPersistentHeaderDelegate {
  _TabBarDelegate(this.tabBar);

  final TabBar tabBar;

  @override
  double get minExtent => tabBar.preferredSize.height;

  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) =>
      Material(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: tabBar,
      );

  @override
  bool shouldRebuild(_TabBarDelegate oldDelegate) => false;
}

class _AboutTab extends StatelessWidget {
  const _AboutTab({required this.profile, this.isOwner = false});

  final PublicProfile profile;
  final bool isOwner;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.appColors;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          (profile.bio == null || profile.bio!.isEmpty)
              ? l10n.profile_empty_about
              : profile.bio!,
          style: theme.textTheme.bodyMedium?.copyWith(height: 1.8),
        ),
        if (profile.headline != null || profile.brandName != null) ...[
          const SizedBox(height: 12),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (profile.headline != null)
                  _glance(context, l10n.profile_subject, profile.headline!),
                if (profile.brandName != null)
                  _glance(context, l10n.profile_centre, profile.brandName!),
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
        Text(l10n.profile_posts_title, style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        if (profile.posts.isEmpty)
          Text(
            l10n.profile_empty_posts,
            style: theme.textTheme.bodyMedium?.copyWith(color: colors.muted),
          )
        else
          for (final post in profile.posts) ...[
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(post.title, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 6),
                  ArticleParagraphs(body: post.body),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
        if (profile.articles.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            l10n.profile_articles_title,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          for (final article in profile.articles) ...[
            _ArticleCard(article: article),
            const SizedBox(height: 10),
          ],
        ],
        if (profile.playlists.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            l10n.profile_playlists_title,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          for (final item in profile.playlists) ...[
            PublishedCourseCard(item: item),
            const SizedBox(height: 10),
          ],
        ],
        if (profile.books.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(l10n.profile_books_title, style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final item in profile.books) ...[
            _BookCard(item: item),
            const SizedBox(height: 10),
          ],
        ],
        // صفّ «إعدادات متقدمة» الهادئ — آخر عنصر في صفحة المالك زي
        // الويب: الفعل المدمّر (حذف الحساب) مش مكشوف هنا.
        if (isOwner) ...[
          const SizedBox(height: 24),
          const Divider(),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.tune, size: 20, color: colors.muted),
            title: Text(
              l10n.settings_advanced_title,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: colors.muted, fontWeight: FontWeight.w600),
            ),
            trailing: Icon(Icons.chevron_left, size: 20, color: colors.muted),
            onTap: () => context.push('/settings/advanced'),
          ),
        ],
      ],
    );
  }

  Widget _glance(BuildContext context, String label, String value) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 90,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: context.appColors.muted,
              ),
            ),
          ),
          Expanded(child: Text(value, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}

class _ArticleCard extends StatelessWidget {
  const _ArticleCard({required this.article});

  final PublicProfileArticle article;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(article.title, style: theme.textTheme.titleSmall),
          if (article.description != null &&
              article.description!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(article.description!, style: theme.textTheme.bodyMedium),
          ],
          if (article.body.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              article.body,
              style: theme.textTheme.bodyMedium,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => showAppSheet<void>(
              context,
              child: AppSheetScaffold(
                title: article.title,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  child: SingleChildScrollView(
                    child: ArticleParagraphs(body: article.body),
                  ),
                ),
              ),
            ),
            child: Text(l10n.profile_read_more),
          ),
        ],
      ),
    );
  }
}

class _BookCard extends StatelessWidget {
  const _BookCard({required this.item});

  final PublicProfileLinkItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(item.title, style: theme.textTheme.titleSmall),
          if (item.description != null && item.description!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(item.description!, style: theme.textTheme.bodyMedium),
          ],
          const SizedBox(height: 10),
          ProfileContentMedia(title: item.title, externalUrl: item.externalUrl),
        ],
      ),
    );
  }
}

class _GroupsTab extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          l10n.profile_public_groups_note,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: context.appColors.muted,
              ),
        ),
      ],
    );
  }
}

class _CoursesTab extends StatelessWidget {
  const _CoursesTab({required this.profile});

  final PublicProfile profile;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (profile.courses.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            l10n.profile_empty_courses,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: context.appColors.muted,
                ),
          ),
        ],
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: profile.courses.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) =>
          PublishedCourseCard(item: profile.courses[index]),
    );
  }
}

class _ReviewsTab extends StatelessWidget {
  const _ReviewsTab({required this.profile});

  final PublicProfile profile;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.appColors;
    if (profile.ratingsCount == 0) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            l10n.profile_empty_ratings,
            style: theme.textTheme.bodyMedium?.copyWith(color: colors.muted),
          ),
        ],
      );
    }
    final distribution = <int, int>{for (var s = 5; s >= 1; s--) s: 0};
    for (final item in profile.ratings) {
      if (distribution.containsKey(item.stars)) {
        distribution[item.stars] = distribution[item.stars]! + 1;
      }
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (profile.ratingsAverage != null) ...[
          Text(
            l10n.profile_rating_line(
              profile.ratingsAverage!.toStringAsFixed(1),
              profile.ratingsCount,
            ),
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 10),
          for (var stars = 5; stars >= 1; stars--)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  SizedBox(width: 28, child: Text('$stars ★')),
                  Expanded(
                    child: LinearProgressIndicator(
                      value: profile.ratingsCount == 0
                          ? 0
                          : distribution[stars]! / profile.ratingsCount,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text('${distribution[stars]}'),
                ],
              ),
            ),
          const SizedBox(height: 16),
        ],
        for (final item in profile.ratings) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    for (var i = 1; i <= 5; i++)
                      Icon(
                        i <= item.stars ? Icons.star : Icons.star_border,
                        size: 18,
                        color: colors.accent,
                      ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _reviewerName(l10n, item),
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: colors.muted),
                      ),
                    ),
                  ],
                ),
                if (item.comment != null && item.comment!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(item.comment!, style: theme.textTheme.bodyMedium),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  String _reviewerName(AppLocalizations l10n, PublicProfileRatingItem item) {
    final name = item.studentName.trim();
    final first = name.isEmpty
        ? null
        : name.split(RegExp(r'\s+')).first;
    if (item.reviewerKind == ProfileReviewerKind.guardian) {
      return first == null
          ? l10n.profile_review_by_guardian_anon
          : l10n.profile_review_by_guardian(first);
    }
    return first == null
        ? l10n.profile_review_by_student_anon
        : l10n.profile_review_by_student(first);
  }
}
