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
import 'package:mister/features/profile/ui/profile_l10n.dart';
import 'package:mister/features/profile/ui/profile_lessons_view_model.dart';
import 'package:mister/features/profile/ui/profile_media_widgets.dart';
import 'package:mister/l10n/app_localizations.dart';

String lessonKindLabel(AppLocalizations l10n, ProfileLessonKind kind) =>
    switch (kind) {
      ProfileLessonKind.video => l10n.profile_lesson_kind_video,
      ProfileLessonKind.pdf => l10n.profile_lesson_kind_pdf,
      ProfileLessonKind.article => l10n.profile_lesson_kind_article,
    };

/// مدير دروس عنصر محتوى — مرآة `LessonsManager.tsx` (0113):
/// قائمة بطاقات (عنوان + نوع + نشر/مسودة + مدة)، ضغط = معاينة،
/// قائمة إجراءات: تعديل/نشر/نقل/حذف، ومحرّر بنوع وحدود الويب.
/// غياب المخطط ⇒ حالة «قريبًا» المصممة لا خطأ خام.
class ProfileLessonsSheet extends ConsumerWidget {
  const ProfileLessonsSheet({required this.parent, super.key});

  final ProfileContent parent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(profileLessonsViewModelProvider(parent));
    final vm = ref.read(profileLessonsViewModelProvider(parent).notifier);
    return AppSheetScaffold(
      title: l10n.profile_lessons_title(parent.title),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        child: switch (state.status) {
          UiInitial() || UiLoading() => const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: LoadingState(),
            ),
          UiError(error: final e) => e.arbKey == 'common_schema_missing'
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: EmptyState(
                    icon: Icons.schedule_outlined,
                    title: l10n.profile_coming_soon_title,
                    hint: l10n.profile_coming_soon_hint,
                  ),
                )
              : ErrorState(
                  message: localizeAppError(l10n, e),
                  onRetry: vm.load,
                ),
          UiData() => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppButton(
                  label: l10n.profile_lesson_new,
                  icon: Icons.add,
                  full: true,
                  onPressed: () => _openEditor(context, vm, null),
                ),
                const SizedBox(height: 12),
                if (state.items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      l10n.profile_lessons_empty,
                      textAlign: TextAlign.center,
                    ),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: state.items.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) => _LessonCard(
                        lesson: state.items[index],
                        index: index,
                        total: state.items.length,
                        vm: vm,
                      ),
                    ),
                  ),
                if (state.errorKey != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    localizeErrorKey(l10n, state.errorKey!),
                    style: TextStyle(color: context.appColors.badText),
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
            ),
        },
      ),
    );
  }

  Future<void> _openEditor(
    BuildContext context,
    ProfileLessonsViewModel vm,
    ProfileLesson? lesson,
  ) =>
      showAppSheet<void>(
        context,
        child: _LessonFormSheet(parent: parent, vm: vm, lesson: lesson),
      );
}

class _LessonCard extends ConsumerWidget {
  const _LessonCard({
    required this.lesson,
    required this.index,
    required this.total,
    required this.vm,
  });

  final ProfileLesson lesson;
  final int index;
  final int total;
  final ProfileLessonsViewModel vm;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return AppCard(
      child: InkWell(
        onTap: () => showAppSheet<void>(
          context,
          child: LessonPreviewSheet(
            title: lesson.title,
            kind: lesson.kind,
            externalUrl: lesson.externalUrl,
            body: lesson.body,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(lesson.title, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      AppBadge(
                        label: lessonKindLabel(l10n, lesson.kind),
                        tone: AppBadgeTone.neutral,
                      ),
                      AppBadge(
                        label: lesson.isPublished
                            ? l10n.profile_published_chip
                            : l10n.profile_draft_chip,
                        tone: lesson.isPublished
                            ? AppBadgeTone.ok
                            : AppBadgeTone.neutral,
                      ),
                      if (lesson.durationLabel != null &&
                          lesson.durationLabel!.isNotEmpty)
                        Text(
                          lesson.durationLabel!,
                          textDirection: TextDirection.ltr,
                          style: theme.textTheme.bodySmall,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.more_vert),
              tooltip: l10n.profile_lesson_actions,
              onPressed: () => _openActions(context, ref),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openActions(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final action = await showAppSheet<String>(
      context,
      child: AppSheetScaffold(
        title: l10n.profile_lesson_actions,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: Text(l10n.profile_edit_action),
              onTap: () => Navigator.of(context).pop('edit'),
            ),
            ListTile(
              leading: Icon(
                lesson.isPublished
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
              ),
              title: Text(
                lesson.isPublished
                    ? l10n.profile_unpublish_action
                    : l10n.profile_publish_action,
              ),
              onTap: () => Navigator.of(context).pop('toggle'),
            ),
            ListTile(
              leading: const Icon(Icons.arrow_upward),
              title: Text(l10n.profile_move_up),
              enabled: index > 0,
              onTap: () => Navigator.of(context).pop('up'),
            ),
            ListTile(
              leading: const Icon(Icons.arrow_downward),
              title: Text(l10n.profile_move_down),
              enabled: index < total - 1,
              onTap: () => Navigator.of(context).pop('down'),
            ),
            ListTile(
              leading: Icon(
                Icons.delete_outline,
                color: context.appColors.badText,
              ),
              title: Text(l10n.profile_delete_action),
              onTap: () => Navigator.of(context).pop('delete'),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    if (!context.mounted || action == null) return;
    switch (action) {
      case 'edit':
        await showAppSheet<void>(
          context,
          child: _LessonFormSheet(
            parent: vm.parent,
            vm: vm,
            lesson: lesson,
          ),
        );
      case 'toggle':
        await vm.togglePublished(lesson);
      case 'up':
        await vm.move(lesson, -1);
      case 'down':
        await vm.move(lesson, 1);
      case 'delete':
        final confirmed = await showDangerConfirmSheet(
          context,
          title: l10n.profile_lesson_delete_confirm_title,
          lines: [l10n.profile_lesson_delete_confirm_body, lesson.title],
          confirmLabel: l10n.profile_delete_action,
          entityName: lesson.title,
        );
        if (confirmed) await vm.delete(lesson);
    }
    if (context.mounted) {
      final message =
          ref.read(profileLessonsViewModelProvider(vm.parent)).messageKey;
      if (message != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(profileMessageText(l10n, message))),
        );
      }
    }
  }
}

/// محرّر درس — النوع أولًا (قائمة التشغيل: فيديو فقط)، عنوان
/// ≤160، نص مقال ≤40000 أو رابط (فيديو: يوتيوب؛ PDF: رفع/رابط)،
/// مدة ≤40، نشر/مسودة. حدود الويب حرفيًا.
class _LessonFormSheet extends ConsumerStatefulWidget {
  const _LessonFormSheet({
    required this.parent,
    required this.vm,
    required this.lesson,
  });

  final ProfileContent parent;
  final ProfileLessonsViewModel vm;
  final ProfileLesson? lesson;

  @override
  ConsumerState<_LessonFormSheet> createState() => _LessonFormSheetState();
}

class _LessonFormSheetState extends ConsumerState<_LessonFormSheet> {
  late ProfileLessonKind _kind =
      widget.lesson?.kind ?? ProfileLessonKind.video;
  late final TextEditingController _title =
      TextEditingController(text: widget.lesson?.title ?? '');
  late final TextEditingController _url =
      TextEditingController(text: widget.lesson?.externalUrl ?? '');
  late final TextEditingController _body =
      TextEditingController(text: widget.lesson?.body ?? '');
  late final TextEditingController _duration =
      TextEditingController(text: widget.lesson?.durationLabel ?? '');
  late bool _isPublished = widget.lesson?.isPublished ?? false;
  String? _formErrorKey;

  bool get _playlist => widget.parent.kind == ProfileContentKind.playlist;

  @override
  void dispose() {
    _title.dispose();
    _url.dispose();
    _body.dispose();
    _duration.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final theme = Theme.of(context);
    final state = ref.watch(profileLessonsViewModelProvider(widget.parent));
    final kinds = _playlist
        ? const [ProfileLessonKind.video]
        : ProfileLessonKind.values;
    return AppSheetScaffold(
      title: widget.lesson == null
          ? l10n.profile_lesson_new
          : l10n.profile_lesson_edit,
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
                  for (final kind in kinds)
                    AppChip(
                      label: lessonKindLabel(l10n, kind),
                      selected: _kind == kind,
                      onSelected: (_) => setState(() => _kind = kind),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: l10n.profile_lesson_title_label,
                controller: _title,
                maxLength: 160,
              ),
              const SizedBox(height: 12),
              if (_kind == ProfileLessonKind.article)
                AppTextArea(
                  label: l10n.profile_lesson_body_label,
                  controller: _body,
                  maxLines: 8,
                  maxLength: 40000,
                )
              else ...[
                if (_kind == ProfileLessonKind.pdf) ...[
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
                            final url = await widget.vm.pickAndUploadPdf();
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
                  label: l10n.profile_lesson_url_label,
                  controller: _url,
                  hint: _kind == ProfileLessonKind.video
                      ? l10n.profile_lesson_url_hint_video
                      : null,
                  keyboardType: TextInputType.url,
                ),
              ],
              const SizedBox(height: 12),
              AppTextField(
                label: l10n.profile_lesson_duration_label,
                controller: _duration,
                hint: '12:30',
                maxLength: 40,
              ),
              const SizedBox(height: 4),
              Text(
                l10n.profile_lesson_duration_hint,
                style:
                    theme.textTheme.bodySmall?.copyWith(color: colors.muted),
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
                  localizeErrorKey(l10n, _formErrorKey ?? state.errorKey!),
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: colors.badText),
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
                        final items = state.items;
                        final sortOrder = widget.lesson?.sortOrder ??
                            (items.isEmpty
                                ? 0
                                : items
                                        .map((l) => l.sortOrder)
                                        .reduce((a, b) => a > b ? a : b) +
                                    1);
                        String? trimmedOrNull(String value) =>
                            value.trim().isEmpty ? null : value.trim();
                        final saved = await widget.vm.save(
                          existing: widget.lesson,
                          input: LessonInput(
                            courseId: widget.parent.id,
                            title: _title.text.trim(),
                            kind: _kind,
                            externalUrl: _kind == ProfileLessonKind.article
                                ? null
                                : trimmedOrNull(_url.text),
                            body: _kind == ProfileLessonKind.article
                                ? _body.text.trim()
                                : null,
                            durationLabel: trimmedOrNull(_duration.text),
                            isPublished: _isPublished,
                            sortOrder: sortOrder,
                          ),
                        );
                        if (saved && context.mounted) {
                          Navigator.of(context).pop();
                        } else if (mounted) {
                          setState(() {
                            _formErrorKey = ref
                                .read(
                                  profileLessonsViewModelProvider(
                                    widget.parent,
                                  ),
                                )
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
