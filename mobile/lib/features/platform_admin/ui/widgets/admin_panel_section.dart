import 'package:flutter/material.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/l10n/app_localizations.dart';

/// قسم لوحة بعنوان وحالة — مرآة `PanelSection.tsx` في الويب:
/// الحالة من القرار النقي `panelSectionState` (تحميل → «قريبًا»
/// → خطأ → جاهز)؛ والخطأ دائمًا مصمم بمفتاح ARB + إعادة محاولة —
/// ممنوع خطأ خام (قاعدة مالك 2026-11-26).
class AdminPanelSection extends StatelessWidget {
  const AdminPanelSection({
    required this.title,
    required this.state,
    required this.onRetry,
    required this.childBuilder,
    this.comingSoonHint,
    super.key,
  });

  final String title;
  final PanelSectionState state;
  final VoidCallback onRetry;

  /// تلميح «قريبًا» الخاص بالقسم — غيابه = التلميح العام.
  final String? comingSoonHint;

  /// بانٍ كسول: لا يُستدعى إلا في حالة «جاهز» — حتى لا تُقيَّم
  /// تعبيرات `value!` في جسم القسم أصلًا عند غياب البيانات
  /// (مهاجرة غائبة ⇒ «قريبًا» بلا كراش — ميثاق الجودة بند ٢).
  final WidgetBuilder childBuilder;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          switch (state) {
            PanelSectionState.loading => const SkeletonRows(count: 3),
            PanelSectionState.comingSoon =>
              AdminComingSoon(hint: comingSoonHint),
            PanelSectionState.error => ErrorState(
                message: l10n.platform_admin_section_load_error,
                onRetry: onRetry,
              ),
            PanelSectionState.ready => childBuilder(context),
          },
        ],
      ),
    );
  }
}

/// بطاقة «قريبًا» المصممة — مرآة `ComingSoonCard` في الويب
/// (ساعة رملية + عنوان + تلميح).
class AdminComingSoon extends StatelessWidget {
  const AdminComingSoon({this.hint, super.key});

  final String? hint;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration:
                BoxDecoration(color: colors.soft, shape: BoxShape.circle),
            child: Icon(
              Icons.hourglass_empty,
              size: 24,
              color: colors.primary,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            l10n.platform_admin_coming_soon_title,
            style: theme.textTheme.titleSmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            hint ?? l10n.platform_admin_coming_soon_hint,
            style: theme.textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// بطاقة رقم تجميعي — قيمة كبيرة + تسمية (+ سطر سفلي اختياري).
class AdminStatCard extends StatelessWidget {
  const AdminStatCard({
    required this.value,
    required this.label,
    this.footer,
    super.key,
  });

  final String value;
  final String label;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: theme.textTheme.headlineMedium),
          const SizedBox(height: 2),
          Text(label, style: theme.textTheme.bodySmall),
          if (footer != null) ...[
            const SizedBox(height: 6),
            footer!,
          ],
        ],
      ),
    );
  }
}
