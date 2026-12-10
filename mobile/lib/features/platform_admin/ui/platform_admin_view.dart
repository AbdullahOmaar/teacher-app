import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_chip.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_sections_view_model.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_view_model.dart';
import 'package:mister/features/platform_admin/ui/sections/allowlist_section.dart';
import 'package:mister/features/platform_admin/ui/sections/announcements_section.dart';
import 'package:mister/features/platform_admin/ui/sections/audit_section.dart';
import 'package:mister/features/platform_admin/ui/sections/dashboard_sections.dart';
import 'package:mister/features/platform_admin/ui/sections/devices_section.dart';
import 'package:mister/features/platform_admin/ui/sections/excel_section.dart';
import 'package:mister/features/platform_admin/ui/sections/plans_section.dart';
import 'package:mister/features/platform_admin/ui/sections/system_status_section.dart';
import 'package:mister/features/platform_admin/ui/sections/templates_section.dart';
import 'package:mister/features/platform_admin/ui/sections/tickets_section.dart';
import 'package:mister/features/platform_admin/ui/sections/workspaces_section.dart';
import 'package:mister/features/platform_admin/ui/widgets/admin_panel_section.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شاشة أدمن المنصة — مرآة `PlatformAdminPage.tsx` + البوابة
/// `RequirePlatformAdmin.tsx` (عقود §9-4 v3.9 — F3-T7):
/// بلا جلسة ⇒ تحويل لـ`/login` بحالة `deepLink`؛ جلسة بلا صفة
/// أدمن ⇒ شاشة رفض مصممة (بلا خطأ خام)؛ أدمن ⇒ اللوحة بأقسامها
/// المستقلة التحميل. بلا تحقق بخطوتين إطلاقًا (قرار مالك
/// 2026-11-28).
class PlatformAdminView extends ConsumerStatefulWidget {
  const PlatformAdminView({super.key});

  @override
  ConsumerState<PlatformAdminView> createState() =>
      _PlatformAdminViewState();
}

class _PlatformAdminViewState extends ConsumerState<PlatformAdminView> {
  bool _sectionsStarted = false;
  bool _redirectedToLogin = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final gate = ref.watch(platformAdminViewModelProvider).gate;

    if (gate == AdminGateState.signedOut && !_redirectedToLogin) {
      _redirectedToLogin = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          context.go('/login?deepLink=${Uri.encodeComponent('/platform-admin')}');
        }
      });
    }
    if (gate == AdminGateState.allowed && !_sectionsStarted) {
      _sectionsStarted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(platformAdminSectionsViewModelProvider.notifier).start();
      });
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.platform_admin_page_title),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: l10n.shell_back,
          onPressed: () => context.canPop()
              ? context.pop()
              : context.go('/settings'),
        ),
      ),
      body: switch (gate) {
        AdminGateState.loading => const LoadingState(),
        AdminGateState.signedOut => const LoadingState(),
        AdminGateState.denied => Center(
            child: EmptyState(
              icon: Icons.shield_outlined,
              title: l10n.platform_admin_denied_title,
              hint: l10n.platform_admin_denied_hint,
              actionLabel: l10n.platform_admin_back_home,
              onAction: () => context.go('/home'),
            ),
          ),
        AdminGateState.allowed => const _PanelBody(),
      },
    );
  }
}

/// هيكل صفحات الأدمن — مرآة `AdminLayout.tsx` في الويب: رأس
/// ثابت (مقدمة + «رجوع للتطبيق» دائم) وتنقّل ثابت بصفحات
/// مستقلة (لوحة/مدرسون/باقات/تدقيق/أقسام) بدل سكرول واحد
/// برقائق تمرير. صفحة فريق الأدمن ليست في main بعد (PR #380
/// عند QA) — نقطة ربط مسماة لا فجوة صامتة.
class _PanelBody extends StatefulWidget {
  const _PanelBody();

  @override
  State<_PanelBody> createState() => _PanelBodyState();
}

class _PanelBodyState extends State<_PanelBody> {
  int _page = 0;

  Widget _pageList(List<Widget> children) => ListView(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 24),
        children: children,
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final nav = <(String, int)>[
      (l10n.platform_admin_nav_dashboard, 0),
      (l10n.platform_admin_nav_teachers, 1),
      (l10n.platform_admin_nav_plans, 2),
      (l10n.platform_admin_nav_audit, 3),
      (l10n.platform_admin_nav_sections, 4),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: Text(l10n.platform_admin_intro)),
                  TextButton.icon(
                    onPressed: () => context.go('/home'),
                    icon: const Icon(Icons.exit_to_app),
                    label: Text(l10n.platform_admin_nav_exit_to_app),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              AppChipRow(
                children: [
                  for (final (label, index) in nav)
                    AppChip(
                      label: label,
                      selected: _page == index,
                      onSelected: (_) => setState(() => _page = index),
                    ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: _page,
            children: [
              _pageList(const [
                AdminNewDeviceBanner(),
                SizedBox(height: 14),
                AdminDashboardSection(),
              ]),
              _pageList(const [AdminWorkspacesSection()]),
              _pageList(const [AdminPlansSection()]),
              _pageList(const [AdminAuditSection()]),
              _pageList([
                const AdminNewDeviceBanner(),
                const SizedBox(height: 14),
                const AdminOverviewSection(),
                const SizedBox(height: 16),
                const AdminSystemStatusSection(),
                const SizedBox(height: 16),
                const AdminIndicatorsSection(),
                const SizedBox(height: 16),
                const AdminTemplatesSection(),
                const SizedBox(height: 16),
                const AdminAllowlistSection(),
                const SizedBox(height: 16),
                const AdminDevicesSection(),
                const SizedBox(height: 16),
                const AdminAnnouncementsSection(),
                const SizedBox(height: 16),
                const AdminTicketsSection(),
                const SizedBox(height: 16),
                const AdminExcelSection(),
                const SizedBox(height: 16),
                AdminPanelSection(
                  title: l10n.platform_admin_whatsapp_title,
                  state: PanelSectionState.comingSoon,
                  onRetry: () {},
                  comingSoonHint:
                      '${l10n.platform_admin_whatsapp_coming_soon} — '
                      '${l10n.platform_admin_whatsapp_coming_soon_hint}',
                  childBuilder: (context) => const SizedBox.shrink(),
                ),
                const SizedBox(height: 16),
                AppCard(
                  child: Text(
                    l10n.platform_admin_foundation_note,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ]),
            ],
          ),
        ),
      ],
    );
  }
}
