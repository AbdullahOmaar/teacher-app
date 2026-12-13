import 'package:flutter/material.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/features/profile/data/profile_models.dart';
import 'package:mister/features/profile/data/profile_validators.dart';
import 'package:mister/features/profile/ui/profile_lessons_view.dart';
import 'package:mister/features/profile/ui/profile_media_widgets.dart';
import 'package:mister/l10n/app_localizations.dart';

/// بطاقة كورس/قائمة: بدروس منشورة = عدّ + إجمالي مدة + «افتح
/// الكورس» (مشغّل)؛ بلا دروس = وسائط الرابط الخارجي (مرآة الويب).
class PublishedCourseCard extends StatelessWidget {
  const PublishedCourseCard({required this.item, super.key});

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
              style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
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
                style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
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
