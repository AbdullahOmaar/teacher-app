// بطاقة «إثباتات دفع معلّقة» في الرئيسية — مرآة `PendingProofsCard`
// في الويب حرفيًا: للمالك فقط، ولا تظهر إلا عند وجود معلّقات،
// وتقود لصفحة الفواتير حيث قسم المراجعة. فشل تحميلها صامت (بطاقة
// تكميلية — لا تكسر الرئيسية أبدًا).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/l10n/app_localizations.dart';

/// عدد الإثباتات المعلّقة للمالك الحالي — null عند «لا بطاقة»
/// (غير مالك/خطأ/لا معلّقات بعد التحميل).
final _pendingProofsCountProvider =
    FutureProvider.autoDispose<int?>((ref) async {
  try {
    final teacherId = await ref.watch(currentTeacherIdProvider.future);
    final workspace =
        await ref.watch(teacherRepositoryProvider).currentWorkspace();
    final uid = ref.watch(authGatewayProvider).currentUserId;
    if (uid == null || workspace.ownerUserId != uid) return null;
    final pending =
        await ref.watch(paymentProofsRepositoryProvider).pending(teacherId);
    return pending.length;
  } catch (_) {
    return null;
  }
});

class PendingProofsCard extends ConsumerWidget {
  const PendingProofsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final count = ref.watch(_pendingProofsCountProvider).valueOrNull;
    if (count == null || count == 0) return const SizedBox.shrink();
    return AppCard(
      child: InkWell(
        onTap: () => context.push('/invoices'),
        child: Row(
          children: [
            const Icon(Icons.receipt_long_outlined, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${l10n.home_proofs_title} · '
                    '${l10n.home_proofs_count(count)}',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l10n.home_proofs_hint,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios, size: 16),
          ],
        ),
      ),
    );
  }
}
