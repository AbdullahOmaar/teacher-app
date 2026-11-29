import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_avatar.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/atrisk/domain/models/at_risk.dart';
import 'package:mister/features/atrisk/domain/whatsapp.dart';
import 'package:mister/features/atrisk/ui/atrisk_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

/// قائمة «معرّضون للفقد» (F2-T2) — بطاقة لكل طالب بأسبابه المترجمة
/// محليًا من معطياتها (الويب يبني نص السبب جاهزًا؛ الموبايل يترجم
/// بمفاتيح ARB) + زر متابعة. أخطاء المتابعة توست (‏*_toast).
class AtRiskView extends ConsumerWidget {
  const AtRiskView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(atRiskViewModelProvider);
    final vm = ref.read(atRiskViewModelProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.shell_title_atrisk)),
      body: switch (state) {
        UiLoading<List<AtRiskStudent>>() ||
        UiInitial<List<AtRiskStudent>>() =>
          const LoadingState(),
        UiError<List<AtRiskStudent>>(:final error) => Center(
            child: ErrorState(
              message: localizeAppError(l10n, error),
              onRetry: vm.load,
            ),
          ),
        UiData<List<AtRiskStudent>>(:final value) => _body(context, ref, value),
      },
    );
  }

  Widget _body(BuildContext context, WidgetRef ref, List<AtRiskStudent> students) {
    final l10n = AppLocalizations.of(context);
    if (students.isEmpty) {
      return EmptyState(
        icon: Icons.verified_user_outlined,
        title: l10n.atrisk_page_empty_title,
        hint: l10n.atrisk_page_empty_hint,
      );
    }
    return RefreshIndicator(
      onRefresh: ref.read(atRiskViewModelProvider.notifier).load,
      child: ListView(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 24),
        children: [
          Text(
            l10n.atrisk_card_count(students.length),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          for (final student in students) ...[
            _card(context, ref, student),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }

  Widget _card(BuildContext context, WidgetRef ref, AtRiskStudent student) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppAvatar(name: student.studentName),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      student.studentName,
                      style: theme.textTheme.bodyLarge
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      student.studentCode,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final reason in student.reasons)
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    reason.kind == AtRiskReasonKind.absence
                        ? Icons.event_busy_outlined
                        : Icons.payments_outlined,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(_reasonText(l10n, reason))),
                ],
              ),
            ),
          const SizedBox(height: 10),
          _actionsRow(context, ref, student),
        ],
      ),
    );
  }

  /// صف إجراءات واحد بثلاث خلايا متساوية (68px — مرآة ActionTiles
  /// في الويب): واتساب | ملف الطالب | تمت المتابعة. الصف الأفقي
  /// بالأزرار الكاملة قُصّت تسمياته الطويلة عند 390px في الويب،
  /// والخلايا المكدّسة (أيقونة فوق تسمية) هي النمط الوحيد الذي
  /// تتسع فيه التسميات كاملة بسطر واحد.
  Widget _actionsRow(
    BuildContext context,
    WidgetRef ref,
    AtRiskStudent student,
  ) {
    final l10n = AppLocalizations.of(context);
    final url = _whatsAppUrl(l10n, ref, student);
    return Row(
      children: [
        Expanded(
          child: url == null
              ? _noWhatsappCell(context)
              : _actionCell(
                  context,
                  icon: Icons.message_outlined,
                  label: l10n.atrisk_page_whatsapp_btn,
                  background: context.appColors.ok.withValues(alpha: 0.12),
                  foreground: context.appColors.okText,
                  onTap: () => _openWhatsApp(context, url),
                ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _actionCell(
            context,
            icon: Icons.person_outlined,
            label: l10n.atrisk_page_student_file_btn,
            onTap: () => context.push('/students/${student.studentId}'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _actionCell(
            context,
            icon: Icons.done_all_outlined,
            label: l10n.atrisk_page_followed_up_btn,
            onTap: () async {
              final error = await ref
                  .read(atRiskViewModelProvider.notifier)
                  .markFollowedUp(student.studentId);
              if (!context.mounted) return;
              if (error == null) {
                showAppSuccessToast(
                  context,
                  l10n.atrisk_page_followed_up_toast,
                );
              } else {
                showAppToast(
                  context,
                  l10n.atrisk_page_follow_up_error_toast,
                );
              }
            },
          ),
        ),
      ],
    );
  }

  /// خلية إجراء واحدة (68px): أيقونة فوق تسمية — مرآة ActionTile
  /// في الويب. خلية واتساب خضراء دلالية (‏ok-text مضمون التباين
  /// كما في الويب W6 — R-3)؛ والباقي بخلفية ناعمة ونص أساسي.
  Widget _actionCell(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color? background,
    Color? foreground,
  }) {
    final colors = context.appColors;
    final theme = Theme.of(context);
    final fg = foreground ?? colors.primaryDark;
    return Material(
      color: background ?? colors.soft,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 68,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 22, color: fg),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// خلية بديلة عند غياب رقم واتساب صالح — مرآة الويب حرفيًا
  /// (نص باهت متمركز 68px بدل خلية واتساب).
  Widget _noWhatsappCell(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return Container(
      height: 68,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        l10n.atrisk_page_no_whatsapp,
        textAlign: TextAlign.center,
        style: Theme.of(context)
            .textTheme
            .bodySmall
            ?.copyWith(color: colors.muted),
      ),
    );
  }

  /// رابط واتساب لطالب — مرآة `atRiskWaUrl` في الويب؛ null عند
  /// غياب رقم صالح. اسم السنتر من الفيوموديل (‏`brand_name`)،
  /// والافتراضي من ARB عند غيابه.
  String? _whatsAppUrl(
    AppLocalizations l10n,
    WidgetRef ref,
    AtRiskStudent student,
  ) {
    final centre =
        ref.read(atRiskViewModelProvider.notifier).centreName?.trim();
    final centreName = (centre == null || centre.isEmpty)
        ? l10n.atrisk_api_default_centre
        : centre;
    final contact = resolveGuardianContact(
      student,
      l10n.attendance_guardian_fallback,
    );
    final lines = <String>[
      l10n.atrisk_api_wa_greeting(centreName, contact.name),
      for (final reason in student.reasons)
        _waReasonLine(l10n, student, reason),
      l10n.atrisk_api_wa_closing,
    ];
    return buildAtRiskWhatsAppUrl(
      student: student,
      guardianFallback: l10n.attendance_guardian_fallback,
      message: lines.join('\n'),
    );
  }

  /// سطر رسالة واتساب لسبب واحد — مرآة `atRiskWaUrl` في الويب.
  String _waReasonLine(
    AppLocalizations l10n,
    AtRiskStudent student,
    AtRiskReason reason,
  ) {
    return switch (reason.kind) {
      AtRiskReasonKind.absence => l10n.atrisk_api_wa_absence(
          reason.groupName ?? l10n.atrisk_api_group_fallback,
          student.studentName,
          l10n.atrisk_sessions(reason.streak ?? 0),
        ),
      AtRiskReasonKind.overdue => l10n.atrisk_api_wa_overdue(
          l10n.format_money_amount(_amountText(reason.amount ?? 0)),
          student.studentName,
          l10n.atrisk_months_span(reason.monthsSpan ?? 0),
        ),
    };
  }

  /// فتح رابط واتساب خارج التطبيق — الفشل توست مهذب، لا خطأ خام.
  Future<void> _openWhatsApp(BuildContext context, String url) async {
    final launched = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!launched && context.mounted) {
      showAppToast(
        context,
        AppLocalizations.of(context).atrisk_wa_open_failed_toast,
      );
    }
  }

  /// مبلغ بلا كسور زائدة (800 لا 800.0) — كتنسيق الويب.
  String _amountText(double amount) => amount == amount.roundToDouble()
      ? '${amount.toInt()}'
      : '$amount';

  /// نص السبب من معطياته بمفاتيح ARB — الويب يبنيه جاهزًا في
  /// buildAtRiskReasons؛ هنا الترجمة محلية بالكامل.
  String _reasonText(AppLocalizations l10n, AtRiskReason reason) {
    return switch (reason.kind) {
      AtRiskReasonKind.absence =>
        l10n.atrisk_reason_absence(
              l10n.atrisk_sessions(reason.streak ?? 0),
            ) +
            (reason.groupName == null
                ? ''
                : l10n.atrisk_page_reason_group(reason.groupName!)),
      AtRiskReasonKind.overdue => l10n.atrisk_reason_overdue(
          l10n.format_money_amount(_amountText(reason.amount ?? 0)),
          reason.monthsSpan == null
              ? ''
              : l10n.atrisk_months_span(reason.monthsSpan!),
        ),
    };
  }
}
