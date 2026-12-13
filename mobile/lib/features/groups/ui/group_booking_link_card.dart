import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/data/supabase_service.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/enrol/domain/enrol_models.dart';
import 'package:mister/features/groups/ui/group_access_provider.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

/// بيانات بطاقة رابط حجز المجموعة — رابط السنتر + اسم المركز
/// للمشاركة (brand_name من الإعدادات وإلا display_name).
typedef _BookingData = ({EnrolmentLink? link, String? centreName});

final _bookingDataProvider =
    FutureProvider.family<_BookingData, String>((ref, teacherId) async {
  final link = await ref.watch(enrolRepositoryProvider).myLink(teacherId);
  String? centreName;
  try {
    final settings = await ref.watch(settingsRepositoryProvider).get(teacherId);
    final brand = settings.brandName?.trim();
    if (brand != null && brand.isNotEmpty) centreName = brand;
  } catch (_) {
    // اسم المركز للمشاركة فقط — فشله لا يحجب الرابط.
  }
  if (centreName == null) {
    try {
      final workspace =
          await ref.watch(teacherRepositoryProvider).currentWorkspace();
      centreName = workspace.displayName;
    } catch (_) {
      centreName = null;
    }
  }
  return (link: link, centreName: centreName);
});

/// بطاقة «رابط حجز المجموعة» — مرآة `GroupBookingLinkCard.tsx`:
/// نفس رمز السنتر + `&g=<groupId>`، للمالك فقط، والمؤرشفة بلا
/// بطاقة. حالاتها: تحميل/لا رابط سنتر/رابط بلا نص محفوظ/رابط
/// قابل للنسخ والمشاركة واتساب. بلا أصل ويب مهيأ (`WEB_ORIGIN`
/// فارغ) لا يُبنى رابط فيظهر مسار «بلا نص» المصمم لا خطأ خام.
class GroupBookingLinkCard extends ConsumerStatefulWidget {
  const GroupBookingLinkCard({
    required this.groupId,
    required this.groupName,
    required this.archived,
    super.key,
  });

  final String groupId;
  final String groupName;
  final bool archived;

  @override
  ConsumerState<GroupBookingLinkCard> createState() =>
      _GroupBookingLinkCardState();
}

class _GroupBookingLinkCardState extends ConsumerState<GroupBookingLinkCard> {
  bool _copied = false;
  bool _copyFailed = false;

  @override
  Widget build(BuildContext context) {
    if (widget.archived) return const SizedBox.shrink();
    final access = ref.watch(groupAccessProvider);
    final teacherId = ref.watch(currentTeacherIdProvider).valueOrNull;
    final isOwner = access.valueOrNull?.isOwner ?? false;
    if (!isOwner || teacherId == null) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.appColors;
    final data = ref.watch(_bookingDataProvider(teacherId));

    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.link, size: 22, color: colors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.enrol_group_link_title,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              l10n.enrol_group_link_intro(widget.groupName),
              style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
            ),
            const SizedBox(height: 12),
            if (data.isLoading)
              const LoadingState()
            else if (data.hasError)
              _settingsButton(context)
            else
              _body(context, data.requireValue),
          ],
        ),
      ),
    );
  }

  Widget _settingsButton(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppButton(
      label: l10n.enrol_group_link_open_settings,
      icon: Icons.settings_outlined,
      variant: AppButtonVariant.soft,
      onPressed: () => context.push('/enrol'),
    );
  }

  Widget _body(BuildContext context, _BookingData value) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = context.appColors;
    final link = value.link;
    if (link == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.enrol_group_link_no_link,
            style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
          ),
          const SizedBox(height: 12),
          AppButton(
            label: l10n.enrol_group_link_open_settings,
            icon: Icons.settings_outlined,
            onPressed: () => context.push('/enrol'),
          ),
        ],
      );
    }
    final origin = AppConfig.webOrigin;
    final token = link.tokenPlain;
    final groupLink = (token != null && token.isNotEmpty && origin.isNotEmpty)
        ? buildGroupEnrolLink(origin, token, widget.groupId)
        : null;
    if (groupLink == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: colors.soft,
              border: Border.all(color: colors.border),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              l10n.enrol_card_raw_link_note,
              style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
            ),
          ),
          const SizedBox(height: 12),
          _settingsButton(context),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: colors.soft,
            border: Border.all(color: colors.border),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: SelectableText(
              groupLink,
              style: theme.textTheme.bodySmall,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            AppButton(
              label:
                  _copied ? l10n.enrol_card_copied : l10n.enrol_card_copy_link,
              icon: _copied ? Icons.check : Icons.copy_outlined,
              variant: AppButtonVariant.soft,
              onPressed: () => _copy(context, groupLink),
            ),
            AppButton(
              label: l10n.enrol_card_share_whatsapp,
              icon: Icons.chat_outlined,
              variant: AppButtonVariant.soft,
              onPressed: () =>
                  _shareWhatsApp(context, groupLink, value.centreName),
            ),
          ],
        ),
        if (_copyFailed) ...[
          const SizedBox(height: 8),
          Text(
            l10n.enrol_card_copy_error,
            style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
          ),
        ],
      ],
    );
  }

  Future<void> _copy(BuildContext context, String link) async {
    final l10n = AppLocalizations.of(context);
    try {
      await Clipboard.setData(ClipboardData(text: link));
      if (!mounted) return;
      setState(() {
        _copied = true;
        _copyFailed = false;
      });
      if (context.mounted) {
        showAppSuccessToast(context, l10n.enrol_card_copied);
      }
      Future<void>.delayed(const Duration(seconds: 2), () {
        if (mounted) setState(() => _copied = false);
      });
    } catch (_) {
      if (mounted) setState(() => _copyFailed = true);
    }
  }

  Future<void> _shareWhatsApp(
    BuildContext context,
    String link,
    String? centreName,
  ) async {
    final l10n = AppLocalizations.of(context);
    final name = (centreName != null && centreName.trim().isNotEmpty)
        ? l10n.enrol_api_share_centre_part(centreName.trim())
        : '';
    // ترتيب وسائط gen-l10n أبجدي: (link, name).
    final message = l10n.enrol_api_share_msg(link, name);
    await launchUrl(
      Uri.parse(enrolShareWaUrl(message)),
      mode: LaunchMode.externalApplication,
    );
  }
}
