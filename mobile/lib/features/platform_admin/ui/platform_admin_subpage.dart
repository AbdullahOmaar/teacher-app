import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_sections_view_model.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// صفحة فرعية في لوحة أدمن المنصة — نفس بوابة `PlatformAdminView`
/// (بلا جلسة ⇒ تحويل لـ`/login`، بلا صفة أدمن ⇒ شاشة رفض مصممة)،
/// لكن بمحتوى قسم واحد زي صفحات الويب المستقلة:
/// `/admin/plans` · `/admin/audit` · `/admin/sections`.
class PlatformAdminSubPage extends ConsumerStatefulWidget {
  const PlatformAdminSubPage({
    required this.title,
    required this.children,
    this.baseLocation = '/platform-admin',
    super.key,
  });

  final String title;
  final List<Widget> children;

  /// مسار العودة (اللوحة الأم).
  final String baseLocation;

  @override
  ConsumerState<PlatformAdminSubPage> createState() =>
      _PlatformAdminSubPageState();
}

class _PlatformAdminSubPageState extends ConsumerState<PlatformAdminSubPage> {
  bool _started = false;
  bool _redirectedToLogin = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final gate = ref.watch(platformAdminViewModelProvider).gate;

    if (gate == AdminGateState.signedOut && !_redirectedToLogin) {
      _redirectedToLogin = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          context.go(
            '/login?deepLink=${Uri.encodeComponent(widget.baseLocation)}',
          );
        }
      });
    }
    if (gate == AdminGateState.allowed && !_started) {
      _started = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(platformAdminSectionsViewModelProvider.notifier).start();
      });
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: l10n.shell_back,
          onPressed: () => context.canPop()
              ? context.pop()
              : context.go(widget.baseLocation),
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
        AdminGateState.allowed => ListView(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 24),
            children: widget.children,
          ),
      },
    );
  }
}

/// بطاقة «ملاحظة التأسيس» — ذيل صفحة «أقسام اللوحة» في الويب.
class AdminFoundationNoteCard extends StatelessWidget {
  const AdminFoundationNoteCard({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppCard(
      child: Text(
        l10n.platform_admin_foundation_note,
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }
}
