import 'package:flutter/material.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_subpage.dart';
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
import 'package:mister/features/platform_admin/ui/sections/whatsapp_section.dart';
import 'package:mister/l10n/app_localizations.dart';

/// صفحات لوحة الأدمن المستقلة — مرآة صفحات الويب `/admin/plans` و
/// `/admin/audit` و`/admin/sections` (الدفعة 1 من توسيع الأدمن،
/// 3A-949): كل صفحة تعرض قسمها بس، بنفس ترتيب `AdminSectionsPage`
/// في الويب، بدل الشاشة المكدّسة الواحدة.
class AdminPlansPageView extends StatelessWidget {
  const AdminPlansPageView({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PlatformAdminSubPage(
      title: l10n.platform_admin_nav_plans,
      children: const [AdminPlansSection()],
    );
  }
}

class AdminAuditPageView extends StatelessWidget {
  const AdminAuditPageView({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PlatformAdminSubPage(
      title: l10n.platform_admin_nav_audit,
      children: const [AdminAuditSection()],
    );
  }
}

/// «أقسام اللوحة» — كل الأقسام اللي لسه مالهاش صفحة مستقلة، بنفس
/// ترتيب الويب (النظرة العامة ← حالة النظام ← المؤشرات ← القوالب ←
/// قائمة السماح ← الأجهزة ← الإعلانات ← التذاكر ← Excel ← واتساب).
class AdminSectionsPageView extends StatelessWidget {
  const AdminSectionsPageView({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PlatformAdminSubPage(
      title: l10n.platform_admin_nav_sections,
      children: const [
        AdminOverviewSection(),
        SizedBox(height: 16),
        AdminSystemStatusSection(),
        SizedBox(height: 16),
        AdminIndicatorsSection(),
        SizedBox(height: 16),
        AdminTemplatesSection(),
        SizedBox(height: 16),
        AdminAllowlistSection(),
        SizedBox(height: 16),
        AdminDevicesSection(),
        SizedBox(height: 16),
        AdminAnnouncementsSection(),
        SizedBox(height: 16),
        AdminTicketsSection(),
        SizedBox(height: 16),
        AdminExcelSection(),
        SizedBox(height: 16),
        AdminWhatsappSection(),
        SizedBox(height: 16),
        AdminFoundationNoteCard(),
      ],
    );
  }
}
