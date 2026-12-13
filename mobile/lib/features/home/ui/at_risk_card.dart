// بطاقة «معرّضون للفقد» في الرئيسية — مرآة `AtRiskCard` في الويب
// حرفيًا: تظهر فقط عند وجود حالات فعلية (العدد وأخطر سببين)
// وتفتح صفحة القائمة الكاملة؛ أثناء التحميل هيكل ثابت الارتفاع
// في موضعها فلا قفزة، وعند الخطأ أو الفراغ لا أثر لها.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/atrisk/domain/models/at_risk.dart';
import 'package:mister/l10n/app_localizations.dart';

final _atRiskProvider =
    FutureProvider.autoDispose<List<AtRiskStudent>>((ref) async {
  final teacherId = await ref.watch(currentTeacherIdProvider.future);
  return ref.watch(atRiskRepositoryProvider).fetch(teacherId);
});

class AtRiskCard extends ConsumerWidget {
  const AtRiskCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final async = ref.watch(_atRiskProvider);
    if (async.isLoading) {
      // ارتفاع البطاقة الحقيقية المقاس في الويب (157px + هامشها).
      return const Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: SkeletonBox(height: 157),
      );
    }
    final items = async.valueOrNull ?? const <AtRiskStudent>[];
    if (async.hasError || items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: colors.card,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: () => context.push('/at-risk'),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.warn.withValues(alpha: 0.5)),
              boxShadow: colors.cardShadow,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.warning_amber_outlined,
                      size: 20,
                      color: colors.warnText,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.atrisk_card_title,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.warnSoft,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        l10n.atrisk_card_count(items.length),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: colors.warnText,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                for (final item in items.take(2))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Expanded(
                          child: Text(
                            item.studentName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          item.reasons.isEmpty
                              ? ''
                              : _reasonText(l10n, item.reasons.first),
                          style: TextStyle(
                            fontSize: 13.5,
                            color: colors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 6),
                Text(
                  l10n.atrisk_card_hint,
                  style: TextStyle(fontSize: 12, color: colors.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// نص السبب الأول من معطياته — نفس تركيب صفحة المعرّضين.
  String _reasonText(AppLocalizations l10n, AtRiskReason reason) {
    return switch (reason.kind) {
      AtRiskReasonKind.absence => l10n.atrisk_reason_absence(
          l10n.atrisk_sessions(reason.streak ?? 0),
        ),
      AtRiskReasonKind.overdue => l10n.atrisk_reason_overdue(
          formatMoney(l10n, reason.amount ?? 0),
          reason.monthsSpan == null
              ? ''
              : l10n.atrisk_months_span(reason.monthsSpan!),
        ),
    };
  }
}
