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
import 'package:mister/features/platform_admin/ui/sections/team_section.dart';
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
  final _scrollController = ScrollController();
  final _keys = <String, GlobalKey>{
    'dashboard': GlobalKey(),
    'teachers': GlobalKey(),
    'plans': GlobalKey(),
    'audit': GlobalKey(),
    'sections': GlobalKey(),
    'team': GlobalKey(),
  };
  bool _sectionsStarted = false;
  bool _redirectedToLogin = false;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollTo(String key) {
    final context = _keys[key]?.currentContext;
    if (context == null) return;
    Scrollable.ensureVisible(
      context,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOut,
      alignment: 0.02,
    );
  }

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
        AdminGateState.allowed => _PanelBody(
            scrollController: _scrollController,
            keys: _keys,
            onNav: _scrollTo,
          ),
      },
    );
  }
}

class _PanelBody extends StatelessWidget {
  const _PanelBody({
    required this.scrollController,
    required this.keys,
    required this.onNav,
  });

  final ScrollController scrollController;
  final Map<String, GlobalKey> keys;
  final ValueChanged<String> onNav;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    Widget anchored(String key, Widget child) => Container(
          key: keys[key],
          child: child,
        );
    return ListView(
      controller: scrollController,
      padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 24),
      children: [
        Text(l10n.platform_admin_intro),
        const SizedBox(height: 12),
        AppChipRow(
          children: [
            AppChip(
              label: l10n.platform_admin_nav_dashboard,
              selected: false,
              onSelected: (_) => onNav('dashboard'),
            ),
            AppChip(
              label: l10n.platform_admin_nav_teachers,
              selected: false,
              onSelected: (_) => onNav('teachers'),
            ),
            AppChip(
              label: l10n.platform_admin_nav_plans,
              selected: false,
              onSelected: (_) => onNav('plans'),
            ),
            AppChip(
              label: l10n.platform_admin_nav_audit,
              selected: false,
              onSelected: (_) => onNav('audit'),
            ),
            AppChip(
              label: l10n.platform_admin_nav_sections,
              selected: false,
              onSelected: (_) => onNav('sections'),
            ),
            AppChip(
              label: l10n.platform_admin_nav_team,
              selected: false,
              onSelected: (_) => onNav('team'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        const AdminNewDeviceBanner(),
        const SizedBox(height: 14),
        anchored('sections', const AdminOverviewSection()),
        const SizedBox(height: 16),
        anchored('dashboard', const AdminDashboardSection()),
        const SizedBox(height: 16),
        const AdminSystemStatusSection(),
        const SizedBox(height: 16),
        const AdminIndicatorsSection(),
        const SizedBox(height: 16),
        anchored('teachers', const AdminWorkspacesSection()),
        const SizedBox(height: 16),
        const AdminTemplatesSection(),
        const SizedBox(height: 16),
        anchored('plans', const AdminPlansSection()),
        const SizedBox(height: 16),
        const AdminAllowlistSection(),
        const SizedBox(height: 16),
        const AdminDevicesSection(),
        const SizedBox(height: 16),
        const AdminAnnouncementsSection(),
        const SizedBox(height: 16),
        const AdminTicketsSection(),
        const SizedBox(height: 16),
        anchored('audit', const AdminAuditSection()),
        const SizedBox(height: 16),
        anchored('team', const AdminTeamSection()),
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
      ],
    );
  }
}
