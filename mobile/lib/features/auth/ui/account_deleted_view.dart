import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شاشة «الحساب محذوف» المصممة (مهاجرة 0075) — مرآة
/// `AccountDeletedScreen` في الويب: تظهر عندما يُعلَّم السنتر
/// الأساسي بـ deleted_at بينما ما زالت هناك جلسة حية (شبكة
/// أمان: الأصل أن الخادم قطع الجلسات وحظر الدخول). لا بيانات
/// تُعرض إطلاقًا — شرح الحذف وتاريخ التصفية النهائية (30 يومًا
/// من deleted_at، نفس عقد المهاجرة) وزر خروج.
class AccountDeletedView extends ConsumerWidget {
  const AccountDeletedView({required this.deletedAt, super.key});

  final DateTime deletedAt;

  static const int graceDays = 30;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final purgeDate = deletedAt.add(const Duration(days: graceDays));

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.delete_outline, size: 22, color: colors.badText),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.settings_account_deleted_title,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              l10n.settings_account_deleted_body(
                formatFullDate(l10n, deletedAt),
                formatFullDate(l10n, purgeDate),
              ),
              style: TextStyle(
                fontSize: 13.5,
                height: 1.6,
                color: colors.muted,
              ),
            ),
            const SizedBox(height: 20),
            AppButton(
              label: l10n.settings_account_deleted_sign_out,
              variant: AppButtonVariant.ghost,
              full: true,
              onPressed: () =>
                  ref.read(authRepositoryProvider).signOut(),
            ),
          ],
        ),
      ),
    );
  }
}
