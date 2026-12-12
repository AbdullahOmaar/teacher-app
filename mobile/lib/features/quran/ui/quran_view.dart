import 'package:flutter/material.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/page_tool_bar.dart';
import 'package:mister/l10n/app_localizations.dart';

/// «الحفظ والقرآن» — مرآة `QuranPage.tsx` في الويب (قرار مالك
/// 2026-11-30 + تشويق مصمم 2026-12-02): سطح نايم بصفحة تشويق
/// «قريبًا» مصممة فقط طبقًا لقاعدة الأسطح النايمة — بطاقة بطل
/// (ميدالية أيقونة دائرية بحلقة زخرفية + شارة «قريباً» + عنوان +
/// نص خافت) ولمحة عرض فقط عمّا يأتي (حفظ / تسميع وتلاوة /
/// متابعة). لا بيانات ولا أفعال ولا عناصر تحكم هنا — محتوى
/// الحفظ والتسميع الحقيقي يُبنى في فيز 3 كما في الويب، فلا ريبو
/// ولا ViewModel (سابقة سطح المعرض: بلا بيانات = بلا طبقة).
class QuranView extends StatelessWidget {
  const QuranView({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settings_more_quran)),
      body: ListView(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 24),
        children: [
          const _HeroCard(),
          const SizedBox(height: 20),
          PageToolBar(title: l10n.quran_features_title),
          const SizedBox(height: 8),
          _FeatureCard(
            icon: Icons.bookmark_added_outlined,
            title: l10n.quran_memorization_title,
            body: l10n.quran_memorization_body,
          ),
          const SizedBox(height: 12),
          _FeatureCard(
            icon: Icons.graphic_eq,
            title: l10n.quran_recitation_title,
            body: l10n.quran_recitation_body,
          ),
          const SizedBox(height: 12),
          _FeatureCard(
            icon: Icons.bar_chart_outlined,
            title: l10n.quran_tracking_title,
            body: l10n.quran_tracking_body,
          ),
          const SizedBox(height: 16),
          Text(
            l10n.quran_coming_soon_hint,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

/// بطاقة التشويق — نمط «قريبًا» الموحّد في الويب موسّعًا بشارة
/// وحلقة زخرفية حول الميدالية (76px حلقة، 56px ميدالية `--soft`).
class _HeroCard extends StatelessWidget {
  const _HeroCard();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 32),
      child: Column(
        children: [
          Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: colors.border),
            ),
            alignment: Alignment.center,
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: colors.soft,
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.menu_book_outlined,
                size: 28,
                color: colors.primary,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              l10n.quran_badge,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: colors.primary,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.quran_coming_soon_title,
            textAlign: TextAlign.center,
            style: textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Text(
              l10n.quran_intro,
              textAlign: TextAlign.center,
              style: textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

/// بطاقة لمحة عمّا يأتي — عرض فقط، بلا أي عنصر تحكم (مرآة الويب:
/// صندوق أيقونة 40px بانحناء 12 على `--soft` + عنوان + نص خافت).
class _FeatureCard extends StatelessWidget {
  const _FeatureCard({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: colors.soft,
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 24, color: colors.primary),
          ),
          const SizedBox(height: 8),
          Text(
            title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            body,
            style: TextStyle(fontSize: 13.5, height: 1.8, color: colors.muted),
          ),
        ],
      ),
    );
  }
}
