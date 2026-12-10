import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_chip.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/profile/data/profile_models.dart';
import 'package:mister/features/profile/ui/profile_content_view_model.dart';
import 'package:mister/features/profile/ui/profile_lessons_view.dart';
import 'package:mister/features/profile/ui/profile_l10n.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شاشة إدارة محتوى الصفحة (F3-T5 — عقود v3.3 §9-3).
///
/// مرآة `ProfileContentPage.tsx`: نوع (مقال/كتاب/كورس/قائمة
/// تشغيل) + عنوان ≤160 + وصف ≤1000 + نص مقال ≤40000 / رابط خارجي
/// لغير المقال + نشر/مسودة؛ والتحقق عبر `validateContentInput`
/// (يرجع مفتاح ARB)؛ و`kind` قابل للتعديل.
class ProfileContentView extends ConsumerWidget {
  const ProfileContentView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(profileContentViewModelProvider);
    final vm = ref.read(profileContentViewModelProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.profile_content_manage_title)),
      floatingActionButton: FloatingActionButton(
        tooltip: l10n.profile_new_content,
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
        UiData() => state.items.isEmpty
            ? Center(
                child: EmptyState(
                  icon: Icons.collections_bookmark_outlined,
                  title: l10n.profile_empty_manage_content,
                  actionLabel: l10n.profile_new_content,
                  onAction: () => _openEditor(context, vm, null),
                ),
              )
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: state.items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (context, index) =>
                    _ContentCard(item: state.items[index], vm: vm),
              ),
      },
    );
  }

  Future<void> _openEditor(
    BuildContext context,
    ProfileContentViewModel vm,
    ProfileContent? item,
  ) async {
    await showAppSheet<void>(
      context,
      child: _ContentFormSheet(vm: vm, item: item),
    );
  }
}

String _kindLabel(AppLocalizations l10n, ProfileContentKind kind) =>
    switch (kind) {
      ProfileContentKind.article => l10n.profile_kind_article,
      ProfileContentKind.book => l10n.profile_kind_book,
      ProfileContentKind.course => l10n.profile_kind_course,
      ProfileContentKind.playlist => l10n.profile_kind_playlist,
    };

class _ContentCard extends ConsumerWidget {
  const _ContentCard({required this.item, required this.vm});

  final ProfileContent item;
  final ProfileContentViewModel vm;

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
                child: Text(item.title, style: theme.textTheme.titleMedium),
              ),
              AppBadge(
                label: item.isPublished
                    ? l10n.profile_published_chip
                    : l10n.profile_draft_chip,
                tone: item.isPublished ? AppBadgeTone.ok : AppBadgeTone.neutral,
              ),
              // الحذف هنا لا في صف الأزرار: «إلغاء النشر» +
              // «تعديل» + أيقونة الحذف تفوق 375px معًا.
              IconButton(
                icon: Icon(Icons.delete_outline, color: colors.badText),
                tooltip: l10n.profile_delete_action,
                onPressed: () => _confirmDelete(context, ref, vm, item),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            _kindLabel(l10n, item.kind),
            style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
          ),
          if (item.description != null && item.description!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              item.description!,
              style: theme.textTheme.bodyMedium,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (item.kind == ProfileContentKind.article && item.body != null) ...[
            const SizedBox(height: 6),
            Text(
              item.body!,
              style: theme.textTheme.bodyMedium,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (item.kind != ProfileContentKind.article &&
              item.externalUrl != null) ...[
            const SizedBox(height: 6),
            Text(
              item.externalUrl!,
              style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textDirection: TextDirection.ltr,
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              TextButton(
                onPressed: () => vm.togglePublished(item),
                child: Text(
                  item.isPublished
                      ? l10n.profile_unpublish_action
                      : l10n.profile_publish_action,
                ),
              ),
              TextButton(
                onPressed: () => showAppSheet<void>(
                  context,
                  child: _ContentFormSheet(vm: vm, item: item),
                ),
                child: Text(l10n.profile_edit_action),
              ),
              if (item.kind == ProfileContentKind.course ||
                  item.kind == ProfileContentKind.playlist)
                TextButton(
                  onPressed: () => showAppSheet<void>(
                    context,
                    child: ProfileLessonsSheet(parent: item),
                  ),
                  child: Text(l10n.profile_lessons_manage),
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
    ProfileContentViewModel vm,
    ProfileContent item,
  ) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDangerConfirmSheet(
      context,
      title: l10n.profile_delete_content_confirm_title,
      lines: [l10n.profile_delete_content_confirm_body, item.title],
      confirmLabel: l10n.profile_delete_action,
      entityName: item.title,
    );
    if (confirmed) {
      vm.requestDelete(item.id);
      await vm.confirmDelete();
      if (context.mounted) {
        final message = ref.read(profileContentViewModelProvider).messageKey;
        if (message != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(profileMessageText(l10n, message))),
          );
        }
      }
    }
  }
}

/// ورقة محرر عنصر المحتوى — النوع أولًا (يبدّل الحقل التالي:
/// نص مقال / رابط خارجي) + عنوان + وصف + نشر/مسودة.
class _ContentFormSheet extends ConsumerStatefulWidget {
  const _ContentFormSheet({required this.vm, required this.item});

  final ProfileContentViewModel vm;
  final ProfileContent? item;

  @override
  ConsumerState<_ContentFormSheet> createState() => _ContentFormSheetState();
}

class _ContentFormSheetState extends ConsumerState<_ContentFormSheet> {
  late ProfileContentKind _kind =
      widget.item?.kind ?? ProfileContentKind.article;
  late final TextEditingController _title =
      TextEditingController(text: widget.item?.title ?? '');
  late final TextEditingController _description =
      TextEditingController(text: widget.item?.description ?? '');
  late final TextEditingController _body =
      TextEditingController(text: widget.item?.body ?? '');
  late final TextEditingController _url =
      TextEditingController(text: widget.item?.externalUrl ?? '');
  late bool _isPublished = widget.item?.isPublished ?? false;
  String? _formErrorKey;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _body.dispose();
    _url.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final theme = Theme.of(context);
    final vm = widget.vm;
    final state = ref.watch(profileContentViewModelProvider);
    final isArticle = _kind == ProfileContentKind.article;
    return AppSheetScaffold(
      title: widget.item == null
          ? l10n.profile_new_content
          : l10n.profile_edit_content,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.profile_kind_label, style: theme.textTheme.bodySmall),
              const SizedBox(height: 6),
              AppChipRow(
                children: [
                  for (final kind in ProfileContentKind.values)
                    AppChip(
                      label: _kindLabel(l10n, kind),
                      selected: _kind == kind,
                      onSelected: (_) => setState(() => _kind = kind),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: l10n.profile_content_title_label,
                controller: _title,
                maxLength: 160,
              ),
              const SizedBox(height: 12),
              AppTextArea(
                label: l10n.profile_content_desc_label,
                controller: _description,
                maxLines: 2,
                maxLength: 1000,
              ),
              const SizedBox(height: 12),
              if (isArticle)
                AppTextArea(
                  label: l10n.profile_content_body_label,
                  controller: _body,
                  maxLines: 8,
                  maxLength: 40000,
                )
              else ...[
                if (_kind == ProfileContentKind.book) ...[
                  AppButton(
                    label: state.uploading
                        ? l10n.profile_book_uploading
                        : l10n.profile_book_upload_action,
                    icon: Icons.upload_file_outlined,
                    variant: AppButtonVariant.soft,
                    loading: state.uploading,
                    onPressed: state.uploading
                        ? null
                        : () async {
                            final url = await vm.pickAndUploadBookPdf();
                            if (url != null && mounted) {
                              setState(() => _url.text = url);
                            }
                          },
                  ),
                  if (state.uploadedName != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      l10n.profile_book_uploaded(state.uploadedName!),
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: colors.okText),
                    ),
                  ],
                  const SizedBox(height: 12),
                ],
                AppTextField(
                  label: l10n.profile_content_url_label,
                  controller: _url,
                  hint: _kind == ProfileContentKind.book
                      ? l10n.profile_content_url_hint_book
                      : l10n.profile_content_url_hint,
                  keyboardType: TextInputType.url,
                ),
              ],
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
                          existing: widget.item,
                          input: ContentInput(
                            kind: _kind,
                            title: _title.text,
                            description: _description.text.trim().isEmpty
                                ? null
                                : _description.text,
                            body: isArticle ? _body.text : null,
                            externalUrl: isArticle ? null : _url.text,
                            isPublished: _isPublished,
                          ),
                        );
                        if (saved && context.mounted) {
                          Navigator.of(context).pop();
                        } else {
                          setState(() {
                            _formErrorKey = ref
                                .read(profileContentViewModelProvider)
                                .errorKey;
                          });
                        }
                      },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
