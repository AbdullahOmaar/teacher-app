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
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/profile/data/profile_models.dart';
import 'package:mister/features/profile/data/profile_validators.dart';
import 'package:mister/features/profile/ui/profile_lessons_view.dart';
import 'package:mister/features/profile/ui/profile_media_widgets.dart';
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
              expandedHeight: 220,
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
                          child: const Icon(Icons.image_outlined, size: 48),
                        ),
                      )
                    else
                      Container(
                        color: colors.soft,
                        child: const Icon(Icons.image_outlined, size: 48),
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
              _AboutTab(profile: profile),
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
  const _AboutTab({required this.profile});

  final PublicProfile profile;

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
            _CourseCard(item: item),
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

/// بطاقة كورس/قائمة: بدروس منشورة = عدّ + إجمالي مدة + «افتح
/// الكورس» (مشغّل)؛ بلا دروس = وسائط الرابط الخارجي (مرآة الويب).
class _CourseCard extends StatelessWidget {
  const _CourseCard({required this.item});

  final PublicProfileLinkItem item;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.appColors;
    final total = totalDurationLabel(
      item.lessons.map((l) => l.durationLabel),
    );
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
          if (item.lessons.isEmpty)
            ProfileContentMedia(
              title: item.title,
              externalUrl: item.externalUrl,
            )
          else ...[
            Text(
              total == null
                  ? l10n.profile_course_lessons_count(item.lessons.length)
                  : '${l10n.profile_course_lessons_count(item.lessons.length)} · $total',
              style:
                  theme.textTheme.bodySmall?.copyWith(color: colors.muted),
            ),
            const SizedBox(height: 8),
            AppButton(
              label: l10n.profile_course_open,
              icon: Icons.play_circle_outline,
              variant: AppButtonVariant.soft,
              onPressed: () => showAppSheet<void>(
                context,
                child: _CoursePlayerSheet(item: item),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// مشغّل كورس: منطقة تشغيل للدرس المختار (أول فيديو افتراضيًا)
/// وقائمة مرقّمة بالنوع والمدة — مرآة `CourseSheet.tsx`.
class _CoursePlayerSheet extends StatefulWidget {
  const _CoursePlayerSheet({required this.item});

  final PublicProfileLinkItem item;

  @override
  State<_CoursePlayerSheet> createState() => _CoursePlayerSheetState();
}

class _CoursePlayerSheetState extends State<_CoursePlayerSheet> {
  late int _selected = () {
    final index = widget.item.lessons.indexWhere(
      (l) => l.kind == ProfileLessonKind.video,
    );
    return index < 0 ? 0 : index;
  }();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.appColors;
    final item = widget.item;
    final lesson = item.lessons[_selected];
    final total = totalDurationLabel(
      item.lessons.map((l) => l.durationLabel),
    );
    return AppSheetScaffold(
      title: item.title,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                total == null
                    ? l10n.profile_course_lessons_count(item.lessons.length)
                    : '${l10n.profile_course_lessons_count(item.lessons.length)} · $total',
                style:
                    theme.textTheme.bodySmall?.copyWith(color: colors.muted),
              ),
              const SizedBox(height: 12),
              Text(lesson.title, style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              if (lesson.kind == ProfileLessonKind.article)
                ArticleParagraphs(body: lesson.body ?? '')
              else
                ProfileContentMedia(
                  title: lesson.title,
                  externalUrl: lesson.externalUrl,
                ),
              const SizedBox(height: 16),
              for (var i = 0; i < item.lessons.length; i++)
                ListTile(
                  dense: true,
                  selected: i == _selected,
                  leading: Text('${i + 1}'),
                  title: Text(item.lessons[i].title),
                  subtitle: Text(
                    item.lessons[i].durationLabel == null
                        ? lessonKindLabel(l10n, item.lessons[i].kind)
                        : '${lessonKindLabel(l10n, item.lessons[i].kind)} · ${item.lessons[i].durationLabel}',
                  ),
                  onTap: () => setState(() => _selected = i),
                ),
            ],
          ),
        ),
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
          _CourseCard(item: profile.courses[index]),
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
