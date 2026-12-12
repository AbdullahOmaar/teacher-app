import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/widgets/page_tool_bar.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/auth/data/auth_gateway.dart' show isDemoEmail;
import 'package:mister/features/settings/ui/delete_account_dialog.dart';
import 'package:mister/features/settings/ui/settings_sections.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شروط ظهور سلسلة الحذف — مرآة `useDeleteEntryVisible` في الويب
/// (`DeleteAccountEntry.tsx`): مساحة عمل مملوكة للمستخدم + بريد
/// جلسة قائم غير تجريبي. أي فشل ⇒ مخفي (fail-closed).
final deleteEntryVisibleProvider = FutureProvider<bool>((ref) async {
  try {
    final gateway = ref.read(authGatewayProvider);
    final uid = gateway.currentUserId;
    final email = gateway.currentUserEmail;
    if (uid == null || email == null || isDemoEmail(email)) return false;
    final workspace =
        await ref.read(teacherRepositoryProvider).currentWorkspace();
    return workspace.ownerUserId == uid;
  } catch (_) {
    return false;
  }
});

/// شاشة «إعدادات متقدمة» — مرآة `AdvancedPage` في الويب
/// (`CardPages.tsx`): صفحة فرعية بـ`ownerOnly`؛ غير المالك يرى
/// كارت «للمالك فقط» (`OwnerOnlyCard` في الويب، ونصّه
/// `settings.subOwnerOnlyTitle/Body`)، والمالك يرى «منطقة الخطر»
/// ومدخل حذف الحساب فقط.
class AdvancedSettingsView extends ConsumerWidget {
  const AdvancedSettingsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final visible = ref.watch(deleteEntryVisibleProvider);
    return Scaffold(
      body: SafeArea(
        child: visible.when(
          loading: () => const LoadingState(),
          error: (_, __) => _OwnerOnlyBody(title: l10n.settings_advanced_title),
          data: (isOwner) => isOwner
              ? SingleChildScrollView(
                  padding:
                      const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 24),
                  child: SettingsAdvancedSection(
                    onDeleteAccount: () => showDialog<void>(
                      context: context,
                      builder: (context) => const DeleteAccountDialog(),
                    ),
                  ),
                )
              : _OwnerOnlyBody(title: l10n.settings_advanced_title),
        ),
      ),
    );
  }
}

/// بطاقة «للمالك فقط» — نظير `OwnerOnlyCard` في الويب.
class _OwnerOnlyBody extends StatelessWidget {
  const _OwnerOnlyBody({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageToolBar(title: title),
          const SizedBox(height: 16),
          Expanded(
            child: Center(
              child: EmptyState(
                icon: Icons.lock_outline,
                title: l10n.settings_plan_owner_only_title,
                hint: l10n.settings_plan_owner_only_body,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
