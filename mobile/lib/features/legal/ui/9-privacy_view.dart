import 'package:flutter/material.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/l10n/app_localizations.dart';

/// «سياسة الخصوصية» — مرآة `src/features/legal/PrivacyPage.tsx` في الويب.
///
/// النص منقول حرفياً من قاموس الويب (`src/i18n/ar/legal.ts`،
/// `legal.privacy`) إلى ARB بنفس المفاتيح وبادئة `legal_privacy_`،
/// فمفيش نص مكتوب هنا ومفيش تحرير صياغة: أي تعديل على النص قرار مالك.
///
/// الشكل: عنوان الشاشة، سطر توضيحي، بطاقة واحدة فيها ثمانية أقسام
/// (عنوان قسم + فقرات + نقاط + فقرة ختامية)، وسطر تذييل
/// «للتواصل: … — آخر تحديث: …».
class PrivacyView extends StatelessWidget {
  const PrivacyView({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final sections = <_PrivacySection>[
      _PrivacySection(
        title: l10n.legal_privacy_s1t,
        paragraphs: [l10n.legal_privacy_s1p],
        bullets: [l10n.legal_privacy_s1b1, l10n.legal_privacy_s1b2, l10n.legal_privacy_s1b3, l10n.legal_privacy_s1b4],
        afterBullets: [l10n.legal_privacy_s1p2],
      ),
      _PrivacySection(
        title: l10n.legal_privacy_s2t,
        bullets: [l10n.legal_privacy_s2b1, l10n.legal_privacy_s2b2, l10n.legal_privacy_s2b3, l10n.legal_privacy_s2b4, l10n.legal_privacy_s2b5],
        afterBullets: [l10n.legal_privacy_s2p],
      ),
      _PrivacySection(
        title: l10n.legal_privacy_s3t,
        bullets: [l10n.legal_privacy_s3b1, l10n.legal_privacy_s3b2, l10n.legal_privacy_s3b3, l10n.legal_privacy_s3b4],
        afterBullets: [l10n.legal_privacy_s3p],
      ),
      _PrivacySection(
        title: l10n.legal_privacy_s4t,
        bullets: [l10n.legal_privacy_s4b1, l10n.legal_privacy_s4b2, l10n.legal_privacy_s4b3],
      ),
      _PrivacySection(
        title: l10n.legal_privacy_s5t,
        bullets: [l10n.legal_privacy_s5b1, l10n.legal_privacy_s5b2, l10n.legal_privacy_s5b3, l10n.legal_privacy_s5b4],
      ),
      _PrivacySection(
        title: l10n.legal_privacy_s6t,
        paragraphs: [l10n.legal_privacy_s6p],
      ),
      _PrivacySection(
        title: l10n.legal_privacy_s7t,
        paragraphs: [l10n.legal_privacy_s7p],
      ),
      _PrivacySection(
        title: l10n.legal_privacy_s8t,
        paragraphs: [l10n.legal_privacy_s8p],
      ),
    ];

    return Scaffold(
      // الويب صفحة عامة بلا شريط: العنوان h1 كبير في المتن. فالشريط هنا
      // سهم رجوع فقط، والعنوان يُرسم في المتن بنفس ترتيب الويب.
      appBar: AppBar(backgroundColor: colors.bg, elevation: 0),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Text(
            l10n.legal_privacy_title,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              height: 1.4,
              color: colors.text,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.legal_privacy_subtitle,
            style: TextStyle(fontSize: 13.5, height: 1.6, color: colors.muted),
          ),
          const SizedBox(height: 16),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < sections.length; i++) ...[
                  if (i > 0) const SizedBox(height: 20),
                  sections[i],
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            '${l10n.legal_privacy_contactLabel} '
            '${l10n.legal_privacy_contactValue} '
            '${l10n.legal_privacy_updated}',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, height: 1.6, color: colors.muted),
          ),
        ],
      ),
    );
  }
}

/// قسم واحد داخل البطاقة: عنوان + فقرات + نقاط + فقرة بعد النقاط.
class _PrivacySection extends StatelessWidget {
  const _PrivacySection({
    required this.title,
    this.paragraphs = const [],
    this.bullets = const [],
    this.afterBullets = const [],
  });

  final String title;
  final List<String> paragraphs;
  final List<String> bullets;
  final List<String> afterBullets;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final body = TextStyle(fontSize: 14, height: 1.75, color: colors.text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w600,
            height: 1.5,
            color: colors.text,
          ),
        ),
        for (final p in paragraphs) ...[
          const SizedBox(height: 8),
          Text(p, style: body),
        ],
        if (bullets.isNotEmpty) ...[
          const SizedBox(height: 8),
          for (final b in bullets)
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.only(top: 8, end: 8),
                    child: Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: colors.muted,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  Expanded(child: Text(b, style: body)),
                ],
              ),
            ),
        ],
        for (final p in afterBullets) ...[
          const SizedBox(height: 8),
          Text(p, style: body),
        ],
      ],
    );
  }
}
