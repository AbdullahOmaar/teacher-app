import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/profile/data/profile_models.dart';
import 'package:mister/features/profile/ui/profile_l10n.dart';
import 'package:mister/features/profile/ui/profile_posts_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شاشة إدارة منشورات الصفحة (F3-T5 — عقود v3.3 §9-3).
///
/// مرآة `ProfilePostsPage.tsx`: قائمة + محرر (عنوان ≤160 + نص
/// ≤20000 + نشر/مسودة) + تبديل نشر/إلغاء نشر + حذف عبر ورقة
/// تأكيد خطرة + حالة فراغ + `savedToast` عند النجاح.
class ProfilePostsView extends ConsumerWidget {
  const ProfilePostsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(profilePostsViewModelProvider);
    final vm = ref.read(profilePostsViewModelProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.profile_posts_manage_title)),
      floatingActionButton: FloatingActionButton(
        tooltip: l10n.profile_new_post,
        onPressed: () => _openEditor(context, vm, null),
        child: const Icon(Icons.add),
      ),
      body: switch (state.status) {
        UiInitial() => const LoadingState(),
        UiLoading() => const LoadingState(),
        UiError(error: final e) => Center(
            child: ErrorState(
              message: localizeAppError(l10n, e),
              onRetry: vm.load,
            ),
          ),
        UiData() => state.posts.isEmpty
            ? Center(
                child: EmptyState(
                  icon: Icons.article_outlined,
                  title: l10n.profile_empty_manage_posts,
                  actionLabel: l10n.profile_new_post,
                  onAction: () => _openEditor(context, vm, null),
                ),
              )
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: state.posts.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (context, index) =>
                    _PostCard(post: state.posts[index], vm: vm),
              ),
      },
    );
  }

  Future<void> _openEditor(
    BuildContext context,
    ProfilePostsViewModel vm,
    ProfilePost? post,
  ) async {
    await showAppSheet<void>(
      context,
      child: _PostFormSheet(vm: vm, post: post),
    );
  }
}

class _PostCard extends ConsumerWidget {
  const _PostCard({required this.post, required this.vm});

  final ProfilePost post;
  final ProfilePostsViewModel vm;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final theme = Theme.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(post.title, style: theme.textTheme.titleMedium),
              ),
              AppBadge(
                label: post.isPublished
                    ? l10n.profile_published_chip
                    : l10n.profile_draft_chip,
                tone: post.isPublished ? AppBadgeTone.ok : AppBadgeTone.neutral,
              ),
              // الحذف هنا لا في صف الأزرار: «إلغاء النشر» +
              // «تعديل» + أيقونة الحذف تفوق 375px معًا.
              IconButton(
                icon: Icon(Icons.delete_outline, color: colors.badText),
                tooltip: l10n.profile_delete_action,
                onPressed: () => _confirmDelete(context, ref, vm, post),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            post.body,
            style: theme.textTheme.bodyMedium,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              TextButton(
                onPressed: () => vm.togglePublished(post),
                child: Text(
                  post.isPublished
                      ? l10n.profile_unpublish_action
                      : l10n.profile_publish_action,
                ),
              ),
              TextButton(
                onPressed: () => showAppSheet<void>(
                  context,
                  child: _PostFormSheet(vm: vm, post: post),
                ),
                child: Text(l10n.profile_edit_action),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    ProfilePostsViewModel vm,
    ProfilePost post,
  ) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDangerConfirmSheet(
      context,
      title: l10n.profile_delete_post_confirm_title,
      lines: [l10n.profile_delete_post_confirm_body, post.title],
      confirmLabel: l10n.profile_delete_action,
      entityName: post.title,
    );
    if (confirmed) {
      vm.requestDelete(post.id);
      await vm.confirmDelete();
      if (context.mounted) {
        final message = ref.read(profilePostsViewModelProvider).messageKey;
        if (message != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(profileMessageText(l10n, message))),
          );
        }
      }
    }
  }
}

/// ورقة محرر المنشور — عنوان + نص + نشر/مسودة؛ والتحقق قبل
/// الكتابة (العنوان والنص) يعرض مفتاح الخطأ مترجمًا داخل الورقة.
class _PostFormSheet extends ConsumerStatefulWidget {
  const _PostFormSheet({required this.vm, required this.post});

  final ProfilePostsViewModel vm;
  final ProfilePost? post;

  @override
  ConsumerState<_PostFormSheet> createState() => _PostFormSheetState();
}

class _PostFormSheetState extends ConsumerState<_PostFormSheet> {
  late final TextEditingController _title =
      TextEditingController(text: widget.post?.title ?? '');
  late final TextEditingController _body =
      TextEditingController(text: widget.post?.body ?? '');
  late bool _isPublished = widget.post?.isPublished ?? false;
  String? _formErrorKey;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final theme = Theme.of(context);
    final vm = widget.vm;
    final state = ref.watch(profilePostsViewModelProvider);
    return AppSheetScaffold(
      title:
          widget.post == null ? l10n.profile_new_post : l10n.profile_edit_post,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppTextField(
              label: l10n.profile_post_title_label,
              controller: _title,
              maxLength: 160,
            ),
            const SizedBox(height: 12),
            AppTextArea(
              label: l10n.profile_post_body_label,
              controller: _body,
              maxLines: 8,
              maxLength: 20000,
            ),
            Material(
              color: Colors.transparent,
              child: SwitchListTile(
                title: Text(l10n.profile_published_chip),
                value: _isPublished,
                onChanged: (value) => setState(() => _isPublished = value),
                contentPadding: EdgeInsets.zero,
              ),
            ),
            if (_formErrorKey != null || state.errorKey != null) ...[
              const SizedBox(height: 8),
              Text(
                localizeErrorKey(
                  l10n,
                  _formErrorKey ?? state.errorKey!,
                ),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.badText,
                ),
                textAlign: TextAlign.center,
              ),
            ],
            const SizedBox(height: 12),
            AppButton(
              label: l10n.profile_save_action,
              loading: state.saving,
              full: true,
              onPressed: state.saving
                  ? null
                  : () async {
                      final saved = await vm.save(
                        existing: widget.post,
                        input: PostInput(
                          title: _title.text,
                          body: _body.text,
                          isPublished: _isPublished,
                        ),
                      );
                      if (saved && context.mounted) {
                        Navigator.of(context).pop();
                      } else {
                        setState(() {
                          _formErrorKey =
                              ref.read(profilePostsViewModelProvider).errorKey;
                        });
                      }
                    },
            ),
          ],
        ),
      ),
    );
  }
}
