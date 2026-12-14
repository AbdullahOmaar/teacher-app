import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/theme/appearance_providers.dart';
import 'package:mister/core/widgets/app_logo.dart';
import 'package:mister/features/entitlements/domain/feature_registry.dart';
import 'package:mister/features/entitlements/ui/feature_gate.dart';
import 'package:mister/features/auth/ui/identity_gate.dart';
import 'package:mister/l10n/app_localizations.dart';

/// قشرة التطبيق — مرآة `src/components/layout/AppShell.tsx` في الويب:
///
/// **الشريط السفلي:** أربعة تبويبات بنفس ترتيب الويب وأيقوناته:
/// الرئيسية · الطلاب · الفواتير · المزيد. «المجموعات» و«الجدول» ليسا
/// تبويبين — في الويب هما وجهتان تحت تبويب «المزيد»، وكذلك هنا.
///
/// **الشريط العلوي:** رجوع في الشاشات الفرعية، ثم العلامة، ثم العنوان،
/// ثم — في الجذور فقط كما الويب — جرس الإشعارات ومبدّل المظهر والأفاتار.
///
/// ملاحظات نطاق (مقيسة على الويب، مش منقولة بعد):
/// - عدّاد الجرس: الويب يرسم رقم التنبيهات فوق الأيقونة. لا يوجد هنا
///   مصدر موثوق للعدد، والقرار (٣:٢٩ م) أن تُبقى الأيقونة بلا رقم على
///   أن يُثبَّت رقم مزيف أو ثابت. العدّاد بند داخل نموذج حالة الخصائص.
/// - وجهة الأفاتار: الويب `/profile`؛ **تحويل مؤقت** إلى `/settings`
///   حتى تصل شاشة البروفايل (قرار ٣:٢٩ م: لا شاشة بروفايل مخترعة).
class AppShell extends ConsumerWidget {
  const AppShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  String _titleFor(AppLocalizations l10n, String path) {
    if (path.startsWith('/students/')) return l10n.shell_title_student;
    if (path.startsWith('/students')) return l10n.shell_title_students;
    if (path.startsWith('/groups')) return l10n.shell_title_groups;
    if (path.startsWith('/schedule')) return l10n.shell_title_schedule;
    if (path.startsWith('/invoices')) return l10n.shell_nav_invoices;
    if (path.startsWith('/more')) return l10n.shell_nav_more;
    // كل صفحات `/settings/*` تعيش جوّه القشرة تحت «المزيد» زي الويب.
    if (path.startsWith('/settings')) return l10n.shell_title_settings;
    // صفحة المدرّس الحالي — عنوانها في الويب «الصفحة الشخصية».
    if (path == '/profile') return l10n.shell_title_profile;
    if (path.startsWith('/export')) return l10n.export_screenTitle;
    return l10n.shell_title_home;
  }

  bool _isDetail(String path) {
    final segments = path.split('/').where((s) => s.isNotEmpty).length;
    return segments > 1;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final path = GoRouterState.of(context).uri.path;
    final brightness = Theme.of(context).brightness;
    final isRoot = !_isDetail(path);

    return Scaffold(
      appBar: AppBar(
        leading: isRoot
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back),
                tooltip: l10n.shell_back,
                onPressed: () => context.pop(),
              ),
        titleSpacing: isRoot ? 16 : 0,
        title: Row(
          children: [
            const AppLogo(size: 26),
            const SizedBox(width: 10),
            Expanded(child: Text(_titleFor(l10n, path))),
          ],
        ),
        actions: [
          if (isRoot)
            IconButton(
              icon: const Icon(Icons.notifications_none),
              tooltip: l10n.shell_notifications,
              onPressed: () => context.push('/notifications'),
            ),
          IconButton(
            icon: Icon(
              brightness == Brightness.dark
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
            ),
            tooltip: l10n.shell_toggle_theme,
            onPressed: () {
              ref.read(themeModeProvider.notifier).state =
                  brightness == Brightness.dark
                      ? ThemeMode.light
                      : ThemeMode.dark;
            },
          ),
          IconButton(
            icon: CircleAvatar(
              radius: 14,
              backgroundColor: colors.soft,
              child: Text(
                l10n.shell_avatar_fallback,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: colors.primaryDark,
                ),
              ),
            ),
            tooltip: l10n.shell_settings,
            onPressed: () => context.push('/settings'),
          ),
          const SizedBox(width: 4),
        ],
      ),
      // حارس الفيتشر (0100): مفتاح المسار من سجل الفيتشرز، والحالة
      // المحسومة خادمياً تُرسم كما هي — نفس موضع الحارس في قشرة الويب.
      // بوابة الهوية (مرآة AppShell في الويب): حساب محذوف ← شاشة
      // الحذف، بلا ملف مدرّس ← إكمال الحساب، غير ذلك المحتوى.
      body: IdentityGate(
        child: switch (featureKeyForPath(path)) {
          final key? => FeatureGate(featureKey: key, child: navigationShell),
          _ => navigationShell,
        },
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: (index) {
          navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          );
        },
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home),
            label: l10n.shell_nav_home,
          ),
          NavigationDestination(
            icon: const Icon(Icons.people_outline),
            selectedIcon: const Icon(Icons.people),
            label: l10n.shell_nav_students,
          ),
          NavigationDestination(
            icon: const Icon(Icons.receipt_long_outlined),
            selectedIcon: const Icon(Icons.receipt_long),
            label: l10n.shell_nav_invoices,
          ),
          NavigationDestination(
            icon: const Icon(Icons.grid_view_outlined),
            selectedIcon: const Icon(Icons.grid_view),
            label: l10n.shell_nav_more,
          ),
        ],
      ),
    );
  }
}
