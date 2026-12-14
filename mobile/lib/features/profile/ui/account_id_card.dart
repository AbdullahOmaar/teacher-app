import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/l10n/app_localizations.dart';

/// بطاقة «اسم مستخدمي» — نظير `AccountIdCard.tsx` في الويب: المعرّف
/// اللي المدرّس بيشاركه عشان مدرّس تاني يضيفه مساعد في فريقه هو
/// اسم المستخدم (@handle) نفسه، وزر النسخ بينسخه زي ما هو معروض.
class AccountIdCard extends ConsumerWidget {
  const AccountIdCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final workspace = ref.watch(currentWorkspaceHandleProvider);
    return workspace.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (handle) => AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.settings_account_id_label,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: colors.muted),
            ),
            const SizedBox(height: 6),
            if (handle == null || handle.isEmpty)
              Text(
                l10n.settings_account_handle_unset,
                style: Theme.of(context).textTheme.bodySmall,
              )
            else
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsetsDirectional.symmetric(
                        horizontal: 8,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: colors.soft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '@$handle',
                        textDirection: TextDirection.ltr,
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  AppButton(
                    label: l10n.settings_copy,
                    variant: AppButtonVariant.soft,
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: '@$handle'));
                      if (!context.mounted) return;
                      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                        SnackBar(content: Text(l10n.settings_copied)),
                      );
                    },
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// اسم مستخدم المساحة الحالية (`handle`) — null = لسه ما اختارش.
final currentWorkspaceHandleProvider = FutureProvider<String?>((ref) async {
  final workspace = await ref.watch(teacherRepositoryProvider).currentWorkspace();
  return workspace.handle;
});
