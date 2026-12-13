// كتلة إدارة حساب دخول البوابة جهة المدرس — مرآة PortalAccountBlock
// في accessUi.tsx عند 375px: عنوان + مقدمة، بطاقة حالة (مفعّل/
// موقوف + اسم الدخول + آخر دخول + إيقاف/تفعيل + خروج من كل
// الأجهزة)، نموذج تعيين/إعادة ضبط كلمة سر بتحقق حي 6..72، وبطاقة
// «كلمة السر جاهزة» بزر إرسال البيانات واتساب. تُضمَّن في شيت رابط
// البوابة (PR #376) وشيت رابط الطالب كما في الويب حرفيًا.
// View رفيع: الحالة والعمليات في PortalAccountBlockViewModel.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/supabase_service.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/portal/domain/models/portal.dart';
import 'package:mister/features/portal/domain/portal_helpers.dart';
import 'package:mister/features/portal/ui/portal_account_block_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

/// كتلة حساب الدخول — نفس برمترات الويب: [targetId] هو guardian_id
/// أو student_id بحسب الدور (null = الهدف غير معروف بعد)،
/// [usernameHint] اسم الدخول المتوقع للعرض، [phone] رقم واتساب
/// إرسال البيانات، [portalPath] مسار البوابة في رابط الرسالة.
class PortalAccountBlock extends ConsumerStatefulWidget {
  const PortalAccountBlock({
    required this.teacherId,
    required this.role,
    required this.targetId,
    required this.usernameHint,
    required this.phone,
    required this.portalPath,
    super.key,
  });

  final String teacherId;
  final PortalAccountRole role;
  final String? targetId;
  final String? usernameHint;
  final String? phone;
  final String portalPath;

  @override
  ConsumerState<PortalAccountBlock> createState() =>
      _PortalAccountBlockState();
}

class _PortalAccountBlockState extends ConsumerState<PortalAccountBlock> {
  final _passwordController = TextEditingController();

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  PortalAccountBlockArgs get _args => (
        teacherId: widget.teacherId,
        role: widget.role,
        targetId: widget.targetId,
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final provider = portalAccountBlockViewModelProvider(_args);
    final state = ref.watch(provider);
    final vm = ref.read(provider.notifier);
    final password = _passwordController.text;
    final problem =
        password.isEmpty ? null : portalPasswordProblem(password);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.key_outlined, size: 20, color: colors.primary),
            const SizedBox(width: 8),
            Text(
              l10n.portal_account_title,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          l10n.portal_account_intro,
          style: TextStyle(fontSize: 13.5, color: colors.muted),
        ),
        const SizedBox(height: 12),
        if (widget.targetId == null)
          Text(
            l10n.portal_account_no_guardian_yet,
            style: TextStyle(fontSize: 13.5, color: colors.muted),
          )
        else
          switch (state) {
            UiInitial<PortalAccountBlockData>() ||
            UiLoading<PortalAccountBlockData>() =>
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(child: CircularProgressIndicator()),
              ),
            UiError<PortalAccountBlockData>() => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.portal_account_error_generic,
                    style: TextStyle(fontSize: 13.5, color: colors.badText),
                  ),
                  const SizedBox(height: 8),
                  AppButton(
                    label: l10n.common_retry,
                    variant: AppButtonVariant.soft,
                    onPressed: vm.load,
                  ),
                ],
              ),
            UiData<PortalAccountBlockData>(:final value) =>
              _body(context, value, vm, problem),
          },
      ],
    );
  }

  Widget _body(
    BuildContext context,
    PortalAccountBlockData data,
    PortalAccountBlockViewModel vm,
    PortalPasswordProblem? problem,
  ) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final account = data.account;
    final password = _passwordController.text;
    final waUrl = (data.justSetUsername != null &&
            data.justSetPassword != null)
        ? portalCredentialsWaUrl(
            widget.phone,
            widget.role == PortalAccountRole.guardian
                ? l10n.portal_api_credentials_wa_guardian(
                    data.justSetPassword!,
                    '${AppConfig.webOrigin}${widget.portalPath}',
                    data.justSetUsername!,
                  )
                : l10n.portal_api_credentials_wa_student(
                    data.justSetPassword!,
                    '${AppConfig.webOrigin}${widget.portalPath}',
                    data.justSetUsername!,
                  ),
          )
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (account != null) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    AppBadge(
                      label: account.isActive
                          ? l10n.portal_account_active
                          : l10n.portal_account_disabled,
                      tone: account.isActive
                          ? AppBadgeTone.ok
                          : AppBadgeTone.bad,
                    ),
                    Text.rich(
                      TextSpan(
                        text: '${l10n.portal_account_username_label}: ',
                        children: [
                          TextSpan(
                            text: account.username,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      style: const TextStyle(fontSize: 13.5),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  account.lastLoginAt != null
                      ? l10n.portal_account_last_login(
                          _formatDateTime(l10n, account.lastLoginAt!),
                        )
                      : l10n.portal_account_never_logged_in,
                  style: TextStyle(fontSize: 12, color: colors.muted),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    AppButton(
                      label: account.isActive
                          ? l10n.portal_account_disable
                          : l10n.portal_account_enable,
                      icon: account.isActive
                          ? Icons.person_off_outlined
                          : Icons.person_add_alt_outlined,
                      variant: AppButtonVariant.soft,
                      loading: data.togglingActive,
                      onPressed: data.togglingActive
                          ? null
                          : () async {
                              final error = await vm.toggleActive();
                              if (error != null && context.mounted) {
                                showAppToast(
                                  context,
                                  l10n.portal_account_error_generic,
                                );
                              }
                            },
                    ),
                    AppButton(
                      label: l10n.portal_account_revoke_sessions,
                      icon: Icons.logout_outlined,
                      variant: AppButtonVariant.soft,
                      loading: data.revokingSessions,
                      onPressed: data.revokingSessions
                          ? null
                          : () async {
                              final error = await vm.revokeSessions();
                              if (!context.mounted) return;
                              if (error != null) {
                                showAppToast(
                                  context,
                                  l10n.portal_account_error_generic,
                                );
                              } else {
                                showAppSuccessToast(
                                  context,
                                  l10n.portal_account_sessions_revoked_toast,
                                );
                              }
                            },
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        AppTextField(
          label: l10n.portal_account_password_label,
          controller: _passwordController,
          hint: widget.usernameHint != null
              ? l10n.portal_account_password_for_hint(widget.usernameHint!)
              : null,
          onChanged: (_) {
            vm.clearJustSet();
            setState(() {});
          },
        ),
        if (problem != null)
          FieldError(message: l10n.portal_account_password_problem),
        const SizedBox(height: 10),
        AppButton(
          label: data.saving
              ? l10n.portal_account_saving
              : account != null
                  ? l10n.portal_account_reset_password
                  : l10n.portal_account_set_password,
          icon: Icons.key_outlined,
          full: true,
          loading: data.saving,
          onPressed: data.saving || password.isEmpty || problem != null
              ? null
              : () async {
                  final error = await vm.setPassword(password);
                  if (!context.mounted) return;
                  if (error != null) {
                    showAppToast(
                      context,
                      l10n.portal_account_error_generic,
                    );
                  } else {
                    _passwordController.clear();
                    setState(() {});
                  }
                },
        ),
        if (data.justSetUsername != null) ...[
          const SizedBox(height: 12),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.check_circle_outline,
                      size: 18,
                      color: colors.okText,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      l10n.portal_account_saved_title,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text.rich(
                  TextSpan(
                    text: '${l10n.portal_account_username_label}: ',
                    children: [
                      TextSpan(
                        text: data.justSetUsername,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                  style: const TextStyle(fontSize: 13.5),
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.portal_account_saved_note,
                  style: TextStyle(fontSize: 12, color: colors.muted),
                ),
                if (waUrl != null) ...[
                  const SizedBox(height: 10),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: AppButton(
                      label: l10n.portal_account_send_whatsapp,
                      icon: Icons.chat_outlined,
                      onPressed: () async {
                        final launched = await launchUrl(
                          Uri.parse(waUrl),
                          mode: LaunchMode.externalApplication,
                        );
                        if (!launched && context.mounted) {
                          showAppToast(
                            context,
                            l10n.portal_account_error_generic,
                          );
                        }
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  /// «السبت 15 نوفمبر 2026، 4:00 م» — مرآة formatDateTimeAr في الويب
  /// بأدوات التنسيق القائمة (لا DateFormat).
  String _formatDateTime(AppLocalizations l10n, String iso) {
    final date = DateTime.tryParse(iso)?.toLocal();
    if (date == null) return iso;
    final time =
        '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}:00';
    return '${formatFullDate(l10n, date)}، ${formatTimeOfDay(time)}';
  }
}
