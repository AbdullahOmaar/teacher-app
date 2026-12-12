import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/page_tool_bar.dart';
import 'package:mister/features/new_features/domain/new_features.dart';
import 'package:mister/features/new_features/ui/new_badge_view.dart';
import 'package:mister/features/new_features/ui/new_features_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// «المزيد» — مرآة `src/features/settings/MorePage.tsx` في الويب:
/// قائمة تنقّل واحدة داخل بطاقة، كل صف: مربّع أيقونة ٤٠×٤٠ (خلفية
/// `soft` + أيقونة `primary`)، عنوان ١٥ semibold، وسهم ختامي،
/// وارتفاع الصف ٦٤ على الأقل مع فاصل بين الصفوف.
///
/// ترتيب الصفوف هو ترتيب `MENU` في الويب حرفياً.
///
/// **صفّان مؤجّلان عن قصد** حتى يوصلا كشاشتين: «المصروفات والأرباح»
/// (وجهته `/money`، على فرع منفصل) و«بوابة ولي الأمر» (وجهته
/// `/portal-links`، لا مقابل لها في فلاتر — إعدادات البوابة تعيش في
/// `/settings`). إضافتهما سطر واحد لكل واحدة عند وصول الوجهة؛
/// إظهارهما الآن يعني زراً ميتاً، وهو ممنوع بقواعد البيت.
class MoreView extends ConsumerWidget {
  const MoreView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final rows = <_MoreRowData>[
      _MoreRowData(
        icon: Icons.calendar_month_outlined,
        label: l10n.settings_more_schedule,
        path: '/schedule',
      ),
      _MoreRowData(
        icon: Icons.groups_outlined,
        label: l10n.settings_more_groups,
        path: '/groups',
      ),
      _MoreRowData(
        icon: Icons.edit_note_outlined,
        label: l10n.settings_more_grades,
        path: '/grades',
      ),
      _MoreRowData(
        icon: Icons.fact_check_outlined,
        label: l10n.settings_more_homework,
        path: '/homework',
      ),
      _MoreRowData(
        icon: Icons.menu_book_outlined,
        label: l10n.settings_more_quran,
        path: '/quran',
      ),
      _MoreRowData(
        icon: Icons.auto_awesome_outlined,
        label: l10n.assistant_title,
        path: '/assistant',
      ),
      _MoreRowData(
        icon: Icons.bar_chart_outlined,
        label: l10n.settings_more_analytics,
        path: '/analytics',
      ),
      // صف «بوابة ولي الأمر»: الويب يوجّهه إلى `/portal-links`؛ ولا
      // مقابل لها في فلاتر (إعدادات البوابة تعيش داخل `/settings`)،
      // فالوجهة تحويل مؤقت موثّق حتى تصل شاشة الروابط.
      _MoreRowData(
        icon: Icons.account_box_outlined,
        label: l10n.settings_more_portal,
        path: '/settings',
      ),
      _MoreRowData(
        icon: Icons.campaign_outlined,
        label: l10n.support_announcements_title,
        path: '/announcements',
      ),
      _MoreRowData(
        icon: Icons.settings_outlined,
        label: l10n.settings_more_settings,
        path: '/settings',
      ),
    ];
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 24),
      children: [
        PageToolBar(title: l10n.shell_title_more),
        const SizedBox(height: 8),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++)
                _MoreRow(
                  data: rows[i],
                  showDivider: i < rows.length - 1,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MoreRowData {
  const _MoreRowData({
    required this.icon,
    required this.label,
    required this.path,
  });

  final IconData icon;
  final String label;
  final String path;
}

class _MoreRow extends ConsumerWidget {
  const _MoreRow({required this.data, required this.showDivider});

  final _MoreRowData data;
  final bool showDivider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final theme = Theme.of(context);
    // شارة «جديد» (مرآة `NewBadge` في الويب): تظهر لصف مسجَّل في سجل
    // الخصائص وغير مشاهد بعد. قبل معرفة الحالة (null) لا شارة إطلاقاً.
    final seen = ref.watch(newFeaturesViewModelProvider);
    final feature = featureForPath(data.path);
    final showNewBadge =
        feature != null && seen != null && !seen.contains(feature.id);
    return InkWell(
      onTap: () => context.push(data.path),
      child: Container(
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 8),
        decoration: BoxDecoration(
          border: showDivider
              ? Border(
                  bottom: BorderSide(color: colors.border),
                )
              : null,
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: colors.soft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(data.icon, size: 24, color: colors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                data.label,
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (showNewBadge) ...[
              const NewBadge(),
              const SizedBox(width: 6),
            ],
            Icon(Icons.chevron_left, size: 20, color: colors.muted),
          ],
        ),
      ),
    );
  }
}
