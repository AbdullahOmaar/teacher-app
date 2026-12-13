import 'package:flutter/material.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/features/profile/data/profile_models.dart';
import 'package:mister/features/profile/data/profile_validators.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

/// وسائط الصفحة الشخصية — مزامنة 2026-12-10.
///
/// الويب يشغّل يوتيوب بمشغّل مضمّن داخل الصفحة؛ التطبيق لا يحمل
/// webview بعد (اعتماد جديد = قرار منفصل — فجوة مسمّاة في الـPR)،
/// فالعرض هنا: صورة مصغّرة حقيقية من يوتيوب + زر «شاهد على
/// يوتيوب» يفتح الرابط خارجيًا. لا خطأ خام أبدًا.

Future<void> openExternalUrl(String url) async {
  if (!isValidExternalUrl(url)) return;
  final uri = Uri.tryParse(url.trim());
  if (uri == null) return;
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// فقرات نص مقال/درس — تقسيم على الأسطر الفارغة كما في الويب.
class ArticleParagraphs extends StatelessWidget {
  const ArticleParagraphs({required this.body, super.key});

  final String body;

  @override
  Widget build(BuildContext context) {
    final paragraphs = body
        .split(RegExp(r'\n\s*\n'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < paragraphs.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          Text(
            paragraphs[i],
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  height: 1.8,
                ),
          ),
        ],
      ],
    );
  }
}

/// بطاقة وسائط رابط خارجي — مرآة `ContentMedia.tsx`: يوتيوب
/// (فيديو/قائمة) بصورة مصغّرة وزر مشاهدة، PDF بزر فتح الكتاب،
/// وأي رابط آخر بزر فتح الرابط.
class ProfileContentMedia extends StatelessWidget {
  const ProfileContentMedia({
    required this.title,
    required this.externalUrl,
    super.key,
  });

  final String title;
  final String? externalUrl;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final url = externalUrl?.trim();
    if (url == null || !isValidExternalUrl(url)) {
      return const SizedBox.shrink();
    }
    final ref = parseYouTubeUrl(url);
    if (ref != null) {
      return _YouTubeCard(title: title, url: url, ref: ref);
    }
    final isPdf = isPdfContentUrl(url);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: AppButton(
        label: isPdf ? l10n.profile_open_pdf : l10n.profile_open_external,
        icon: isPdf ? Icons.picture_as_pdf_outlined : Icons.open_in_new,
        variant: AppButtonVariant.soft,
        onPressed: () => openExternalUrl(url),
      ),
    );
  }
}

class _YouTubeCard extends StatelessWidget {
  const _YouTubeCard({
    required this.title,
    required this.url,
    required this.ref,
  });

  final String title;
  final String url;
  final YouTubeRef ref;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final thumb = youTubeThumbnailUrl(ref);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (thumb != null)
                  Image.network(
                    thumb,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => ColoredBox(
                      color: colors.soft,
                      child: Icon(
                        Icons.play_circle_outline,
                        size: 48,
                        color: colors.muted,
                      ),
                    ),
                  )
                else
                  ColoredBox(
                    color: colors.soft,
                    child: Icon(
                      Icons.playlist_play,
                      size: 48,
                      color: colors.muted,
                    ),
                  ),
                const Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      shape: BoxShape.circle,
                    ),
                    child: Padding(
                      padding: EdgeInsets.all(10),
                      child: Icon(
                        Icons.play_arrow,
                        color: Colors.white,
                        size: 30,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (ref is YouTubePlaylistRef) ...[
          const SizedBox(height: 6),
          Text(
            l10n.profile_yt_playlist,
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: colors.muted),
          ),
        ],
        const SizedBox(height: 8),
        AppButton(
          label: l10n.profile_yt_watch_on_youtube,
          icon: Icons.open_in_new,
          variant: AppButtonVariant.soft,
          onPressed: () => openExternalUrl(url),
        ),
      ],
    );
  }
}

/// ورقة معاينة درس (إدارة/صفحة عامة): فيديو بصورة مصغّرة وزر
/// مشاهدة، PDF بزر فتح، مقال بفقراته — مرآة معاينة الويب.
class LessonPreviewSheet extends StatelessWidget {
  const LessonPreviewSheet({
    required this.title,
    required this.kind,
    required this.externalUrl,
    required this.body,
    super.key,
  });

  final String title;
  final ProfileLessonKind kind;
  final String? externalUrl;
  final String? body;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppSheetScaffold(
      title: l10n.profile_lesson_preview,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              if (kind == ProfileLessonKind.article)
                ArticleParagraphs(body: body ?? '')
              else
                ProfileContentMedia(title: title, externalUrl: externalUrl),
            ],
          ),
        ),
      ),
    );
  }
}
