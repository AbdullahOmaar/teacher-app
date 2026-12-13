import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_avatar.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/list_row.dart';
import 'package:mister/core/widgets/page_tool_bar.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/profile/data/profile_models.dart';
import 'package:mister/features/profile/data/profile_validators.dart';
import 'package:mister/features/profile/ui/profile_l10n.dart';
import 'package:mister/features/profile/ui/profile_manage_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شاشة إدارة الصفحة العامة (F3-T5 — عقود v3.3 §9-3).
///
/// مرآة `ProfileManagePage.tsx` + `ManageShell.tsx` + صفحة المالك
/// (`settings/pages/ProfilePage.tsx` — الترويسة):
///
/// - الهيدر (مرجع المالك الملزم — خطة الفجوات §٧): الغلاف
///   والصورة ينكمشان مع النزول ويتمطّان عند الشد لتحت —
///   `CustomScrollView` + `SliverAppBar` (`expandedHeight` +
///   `FlexibleSpaceBar` + `pinned` + `stretch`)، و
///   **`BouncingScrollPhysics` إجباري على أندرويد** (سلوك
///   أندرويد الافتراضي ما بيمطّش).
/// - بانر القفل الأصفر فوق الأقسام عند غياب الاستحقاق
///   (`personal_page` من `PlanRepository` — F3-T11، مؤقتًا Fake —
///   قرار مدير #162)؛ والإدارة نفسها تعمل (تجهيز المحتوى)
///   والظهور العام فقط هو المقفول.
/// - النموذج: الاسم + عنوان + نبذة + غلاف + إظهار للعامة؛
///   والحفظ ادعاء الاسم أولًا ثم upsert (مرآة الويب).
/// - أقسام المنشورات/المحتوى/التقييمات روابط لشاشاتها (بلا تبويب
///   خامس ولا صفحة «المزيد» — الدخول من الإعدادات).
class ProfileManageView extends ConsumerStatefulWidget {
  const ProfileManageView({super.key});

  @override
  ConsumerState<ProfileManageView> createState() => _ProfileManageViewState();
}

class _ProfileManageViewState extends ConsumerState<ProfileManageView> {
  final _handle = TextEditingController();
  final _headline = TextEditingController();
  final _bio = TextEditingController();
  final _cover = TextEditingController();

  @override
  void dispose() {
    _handle.dispose();
    _headline.dispose();
    _bio.dispose();
    _cover.dispose();
    super.dispose();
  }

  /// مزامنة حقل من حالة الفيوموديل مع الحفاظ على موضع المؤشر —
  /// تُستدعى في كل بناء: الكتابة أثناء التحرير لا تُقطع، وقيمة
  /// الخادم بعد الحفظ (الاسم النهائي المُدّعى) تظهر فورًا.
  void _sync(TextEditingController controller, String value) {
    if (controller.text == value) return;
    final selection = controller.selection;
    controller.text = value;
    controller.selection = selection.copyWith(
      baseOffset: selection.baseOffset.clamp(0, value.length),
      extentOffset: selection.extentOffset.clamp(0, value.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(profileManageViewModelProvider);
    final vm = ref.read(profileManageViewModelProvider.notifier);

    ref.listen(profileManageViewModelProvider, (previous, next) {
      final message = next.messageKey;
      if (message != null && message != previous?.messageKey) {
        final text = profileMessageText(l10n, message);
        if (text.isNotEmpty) showAppSuccessToast(context, text);
      }
      final error = next.errorKey;
      if (error != null && error != previous?.errorKey) {
        showAppToast(context, localizeErrorKey(l10n, error));
      }
    });

    if (!state.loaded) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.profile_manage_title)),
        body: const LoadingState(),
      );
    }

    if (state.schemaMissing) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.profile_manage_title)),
        body: Center(
          child: EmptyState(
            icon: Icons.schedule_outlined,
            title: l10n.profile_coming_soon_title,
            hint: l10n.profile_coming_soon_hint,
          ),
        ),
      );
    }

    if (!state.isOwner) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.profile_manage_title)),
        body: Center(
          child: EmptyState(
            icon: Icons.lock_outline,
            title: l10n.profile_owner_only_title,
            hint: l10n.profile_owner_only_body,
          ),
        ),
      );
    }

    return switch (state.status) {
      UiInitial() => Scaffold(
          appBar: AppBar(title: Text(l10n.profile_manage_title)),
          body: const LoadingState(),
        ),
      UiLoading() => Scaffold(
          appBar: AppBar(title: Text(l10n.profile_manage_title)),
          body: const LoadingState(),
        ),
      UiError(error: final e) => Scaffold(
          appBar: AppBar(title: Text(l10n.profile_manage_title)),
          body: Center(
            child: ErrorState(
              message: localizeAppError(l10n, e),
              onRetry: vm.load,
            ),
          ),
        ),
      UiData(value: final data) => _buildLoaded(context, state, vm, data),
    };
  }

  Widget _buildLoaded(
    BuildContext context,
    ProfileManageState state,
    ProfileManageViewModel vm,
    ProfileManageData data,
  ) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final theme = Theme.of(context);
    _sync(_handle, state.handle);
    _sync(_headline, state.headline);
    _sync(_bio, state.bio);
    _sync(_cover, state.coverUrl);
    final coverUrl = safeImageUrl(
      state.coverUrl.isEmpty ? null : state.coverUrl,
    );
    final avatarUrl = safeImageUrl(state.avatarUrl);
    final entitled = data.entitlements?.personalPage ?? false;
    final publicUrl = state.publicUrl;

    return Scaffold(
      body: CustomScrollView(
        // إجباري على أندرويد: سلوك أندرويد الافتراضي لا يمطّ الغلاف
        // عند الشد لتحت (مرجع المالك — خطة الفجوات §٧).
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverAppBar(
            expandedHeight: 240,
            pinned: true,
            stretch: true,
            actions: [
              IconButton(
                icon: const Icon(Icons.share_outlined),
                tooltip: l10n.profile_share,
                onPressed:
                    publicUrl == null ? null : () => vm.sharePublicLink(),
              ),
              IconButton(
                icon: const Icon(Icons.open_in_new),
                tooltip: l10n.profile_view_page,
                onPressed: state.displayHandle.isEmpty
                    ? null
                    : () => context.push('/t/${state.displayHandle}'),
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              stretchModes: const [StretchMode.zoomBackground],
              collapseMode: CollapseMode.parallax,
              background: Stack(
                fit: StackFit.expand,
                children: [
                  GestureDetector(
                    onTap: () => vm.uploadImage(ProfileImageKind.cover),
                    child: coverUrl != null
                        ? Image.network(
                      coverUrl,
                      fit: BoxFit.cover,
                            errorBuilder: (context, _, __) => Container(
                              color: colors.soft,
                              child: const Icon(
                                Icons.image_outlined,
                                size: 48,
                              ),
                            ),
                          )
                        : Container(
                            color: colors.soft,
                            child: const Icon(
                              Icons.image_outlined,
                              size: 48,
                            ),
                          ),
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
                        GestureDetector(
                          onTap: () => vm.uploadImage(ProfileImageKind.avatar),
                          child: AppAvatar(
                            name: data.teacher.displayName,
                            size: 72,
                            imageUrl: avatarUrl,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                data.teacher.displayName,
                                style: theme.textTheme.titleLarge,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (state.displayHandle.isNotEmpty)
                                Text(
                                  '@${state.displayHandle}',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: colors.muted,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              if (state.planBadgeKey != null) ...[
                                const SizedBox(height: 4),
                                AppBadge(
                                  label: _badgeText(l10n, state.planBadgeKey!),
                                  tone: _badgeTone(state.planBadgeKey!),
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
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildStatsCard(context, data),
                  if (!entitled) ...[
                    const SizedBox(height: 12),
                    _buildLockBanner(context),
                  ],
                  const SizedBox(height: 12),
                  if (state.pageStatus?.entitled == false)
                    _buildPlanLockCard(context)
                  else
                    _buildFormCard(context, state, vm),
                  const SizedBox(height: 12),
                  _buildSectionsCard(context, data),
                  const SizedBox(height: 12),
                  _buildActionsCard(context, state, vm, publicUrl),
                  if (state.errorKey != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      localizeErrorKey(l10n, state.errorKey!),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.badText,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  if (state.messageKey != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      profileMessageText(l10n, state.messageKey!),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.okText,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _badgeText(AppLocalizations l10n, String key) => switch (key) {
        'profile_plan_pro' => l10n.profile_plan_pro,
        'profile_plan_center' => l10n.profile_plan_center,
        _ => l10n.profile_plan_free,
      };

  AppBadgeTone _badgeTone(String key) => switch (key) {
        'profile_plan_pro' => AppBadgeTone.primary,
        'profile_plan_center' => AppBadgeTone.primary,
        _ => AppBadgeTone.neutral,
      };

  /// سطر الأرقام + لمحة سريعة — مرآة صفحة المالك في الويب (§١٠):
  /// عدّ الطلاب من طول القائمة + متوسط التقييمات الظاهرة محسوبًا
  /// محليًا؛ والمادة = العنوان التعريفي، والسنتر = الاسم المعروض،
  /// وسنة الانضمام = سنة إنشاء الملف (أو السنتر). المدينة: بلا
  /// مصدر — الصف يُحذف لا يُخترع.
  Widget _buildStatsCard(BuildContext context, ProfileManageData data) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.appColors;
    final average = data.visibleAverage;
    final statsLine = average == null
        ? '${l10n.profile_students_line(data.studentsCount)} · ${l10n.profile_no_ratings_yet}'
        : '${l10n.profile_students_line(data.studentsCount)} · ${l10n.profile_rating_line(average, data.visibleRatingsCount)}';
    final joinedYear = (data.profile?.createdAt ?? data.teacher.createdAt).year;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(statsLine, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 12),
          Text(
            l10n.profile_at_a_glance,
            style: theme.textTheme.titleSmall?.copyWith(
              color: colors.muted,
            ),
          ),
          const SizedBox(height: 6),
          _glanceRow(
            context,
            l10n.profile_subject,
            data.profile?.headline ?? '—',
          ),
          _glanceRow(context, l10n.profile_centre, data.teacher.displayName),
          _glanceRow(
            context,
            l10n.profile_joined_year,
            '$joinedYear',
          ),
        ],
      ),
    );
  }

  Widget _glanceRow(BuildContext context, String label, String value) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: context.appColors.muted,
              ),
            ),
          ),
          Expanded(
            child: Text(value, style: theme.textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }

  /// بانر القفل الأصفر — مرآة `lockedTitle`/`lockedHint` في الويب:
  /// الإدارة تعمل (تجهيز المحتوى) والظهور العام فقط هو المقفول.
  Widget _buildLockBanner(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.warnSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.warn),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lock_outline, color: colors.warnText),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.profile_locked_title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colors.warnText,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  l10n.profile_locked_hint,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.warnText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormCard(
    BuildContext context,
    ProfileManageState state,
    ProfileManageViewModel vm,
  ) {
    final l10n = AppLocalizations.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageToolBar(title: l10n.profile_section_profile),
          const SizedBox(height: 12),
          AppTextField(
            label: l10n.profile_slug_label,
            controller: _handle,
            hint: l10n.profile_slug_hint(state.slugHintUrl),
            onChanged: vm.setHandle,
          ),
          const SizedBox(height: 12),
          AppTextField(
            label: l10n.profile_headline_label,
            controller: _headline,
            hint: l10n.profile_headline_placeholder,
            maxLength: 120,
            onChanged: vm.setHeadline,
          ),
          const SizedBox(height: 12),
          AppTextArea(
            label: l10n.profile_bio_label,
            controller: _bio,
            hint: l10n.profile_bio_placeholder,
            maxLines: 5,
            maxLength: 4000,
            onChanged: vm.setBio,
          ),
          const SizedBox(height: 12),
          _buildImageField(
            context,
            state,
            vm,
            kind: ProfileImageKind.avatar,
            label: l10n.profile_avatar_label,
            url: state.avatarUrl,
          ),
          const SizedBox(height: 12),
          _buildImageField(
            context,
            state,
            vm,
            kind: ProfileImageKind.cover,
            label: l10n.profile_cover_label,
            url: state.coverUrl.isEmpty ? null : state.coverUrl,
          ),
          // SwitchListTile = ListTile داخليًا: بلا Material خاصة
          // به يخفي DecoratedBox البطاقة حبره (فحص فلاتر في
          // الـdebug) — فالغلاف هنا إلزامي.
          Material(
            color: Colors.transparent,
            child: SwitchListTile(
              title: Text(l10n.profile_is_public_label),
              subtitle: Text(l10n.profile_is_public_hint),
              value: state.isPublic,
              onChanged: vm.setIsPublic,
              contentPadding: EdgeInsets.zero,
            ),
          ),
          const SizedBox(height: 8),
          AppButton(
            label: l10n.profile_save_action,
            onPressed: state.saving ? null : () => vm.save(),
            loading: state.saving,
            full: true,
          ),
        ],
      ),
    );
  }

  Widget _buildSectionsCard(BuildContext context, ProfileManageData data) {
    final l10n = AppLocalizations.of(context);
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          AppListRow(
            leading: const Icon(Icons.article_outlined),
            title: l10n.profile_section_posts,
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () => context.push('/profile-page/posts'),
          ),
          const Divider(height: 1),
          AppListRow(
            leading: const Icon(Icons.collections_bookmark_outlined),
            title: l10n.profile_section_content,
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () => context.push('/profile-page/content'),
          ),
          const Divider(height: 1),
          AppListRow(
            leading: const Icon(Icons.star_outline),
            title: l10n.profile_section_ratings,
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () => context.push('/profile-page/ratings'),
          ),
        ],
      ),
    );
  }

  Widget _buildActionsCard(
    BuildContext context,
    ProfileManageState state,
    ProfileManageViewModel vm,
    String? publicUrl,
  ) {
    final l10n = AppLocalizations.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppButton(
            label: l10n.profile_view_page,
            icon: Icons.open_in_new,
            variant: AppButtonVariant.soft,
            full: true,
            onPressed: state.displayHandle.isEmpty
                ? null
                : () => context.push('/t/${state.displayHandle}'),
          ),
          const SizedBox(height: 8),
          AppButton(
            label: l10n.profile_copy_link,
            icon: Icons.link,
            variant: AppButtonVariant.soft,
            full: true,
            onPressed: publicUrl == null ? null : () => vm.copyPublicLink(),
          ),
          const SizedBox(height: 8),
          AppButton(
            label: l10n.profile_share,
            icon: Icons.share_outlined,
            variant: AppButtonVariant.soft,
            full: true,
            onPressed: publicUrl == null || state.sharing
                ? null
                : () => vm.sharePublicLink(),
          ),
        ],
      ),
    );
  }

  /// حقل صورة (شخصية/غلاف) — مرآة `ProfileImageField.tsx`: معاينة
  /// + رفع/تغيير + حذف عند وجود قيمة؛ بلا حقل رابط (أمر مالك
  /// 2026-11-30 «بلاش اللينكات»)؛ الحفظ تلقائي في الفيوموديل.
  Widget _buildImageField(
    BuildContext context,
    ProfileManageState state,
    ProfileManageViewModel vm, {
    required ProfileImageKind kind,
    required String label,
    required String? url,
  }) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final theme = Theme.of(context);
    final uploading = state.uploadingImage == kind;
    final busy = state.uploadingImage != null;
    final safeUrl = safeImageUrl(url);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 13.5, height: 1.6, color: colors.muted),
        ),
        const SizedBox(height: 6),
        if (safeUrl != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(
              safeUrl,
              height: kind == ProfileImageKind.cover ? 120 : 72,
              width: kind == ProfileImageKind.cover ? double.infinity : 72,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                height: kind == ProfileImageKind.cover ? 120 : 72,
                color: colors.soft,
                child: const Icon(Icons.image_outlined),
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        Row(
          children: [
            AppButton(
              label: uploading
                  ? l10n.profile_img_uploading
                  : (url == null || url.isEmpty
                      ? l10n.profile_img_upload
                      : l10n.profile_img_change),
              icon: Icons.upload_outlined,
              variant: AppButtonVariant.soft,
              loading: uploading,
              onPressed: busy ? null : () => vm.uploadImage(kind),
            ),
            if (url != null && url.isNotEmpty) ...[
              const SizedBox(width: 8),
              AppButton(
                label: l10n.profile_delete_action,
                variant: AppButtonVariant.ghost,
                onPressed: busy ? null : () => vm.removeImage(kind),
              ),
            ],
          ],
        ),
        const SizedBox(height: 4),
        Text(
          l10n.profile_cover_hint,
          style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
        ),
      ],
    );
  }

  /// بطاقة قفل الباقة الكلي — مرآة قفل النموذج في الويب (0106):
  /// تحل محل النموذج كله عند entitled=false صريحًا فقط؛ الأقسام
  /// والهيكل يبقون (تجهيز المحتوى متاح).
  Widget _buildPlanLockCard(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final theme = Theme.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.lock_outline, color: colors.warnText),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.profile_plan_locked_title,
                  style: theme.textTheme.titleSmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            l10n.profile_plan_locked_body,
            style: theme.textTheme.bodyMedium?.copyWith(color: colors.muted),
          ),
        ],
      ),
    );
  }
}
