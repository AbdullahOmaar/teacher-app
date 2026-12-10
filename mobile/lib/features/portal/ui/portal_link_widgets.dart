// مكوّنات شيتَي روابط البوابة المشتركة — مرآة TokenRow.tsx +
// accessUi.tsx (LinkDurationField/PortalAccountBlock) في الويب.
// النصوص تصل جاهزة من الشيت المستدعي (مفاتيح مختلفة لكل بوابة).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_chip.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/features/portal/domain/models/portal.dart';
import 'package:mister/features/portal/domain/portal_helpers.dart';
import 'package:mister/features/portal/domain/token_lifecycle.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

/// فتح رابط خارجي (واتساب) — الفشل صامت مهذب، لا خطأ خام.
Future<void> openExternalUrl(String url) async {
  try {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (_) {}
}

/// نصوص صف رابط جاهزة بمفاتيح البوابة المستدعية — `TokenRowTexts`.
class TokenRowTexts {
  const TokenRowTexts({
    required this.statusLabel,
    required this.createdLine,
    required this.lastUsedLine,
    required this.revokedLine,
    required this.revokeConfirm,
    required this.revokeAction,
  });

  final String statusLabel;
  final String createdLine;
  final String lastUsedLine;
  final String Function(String date) revokedLine;
  final String revokeConfirm;
  final String revokeAction;
}

/// صف رابط واحد — `TokenRow.tsx` حرفيًا: شارة حالة + إلغاء للنشط
/// فقط (بتأكيد) + سطور الإنشاء/آخر استخدام/الإلغاء الآمنة (D4).
class PortalTokenRowWidget extends StatelessWidget {
  const PortalTokenRowWidget({
    required this.token,
    required this.texts,
    required this.revoking,
    required this.onRevoke,
    super.key,
  });

  final PortalTokenRow token;
  final TokenRowTexts texts;
  final bool revoking;
  final VoidCallback onRevoke;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final status = token.status();
    final revokedAt = displayRevokedAt(token);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppBadge(
                label: texts.statusLabel,
                tone: switch (status) {
                  TokenStatus.active => AppBadgeTone.ok,
                  TokenStatus.expired => AppBadgeTone.warn,
                  TokenStatus.revoked => AppBadgeTone.bad,
                },
              ),
              const Spacer(),
              if (status == TokenStatus.active)
                TextButton(
                  onPressed: revoking
                      ? null
                      : () async {
                          final confirmed = await showDialog<bool>(
                            context: context,
                            builder: (context) => AlertDialog(
                              content: Text(texts.revokeConfirm),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.of(context).pop(false),
                                  child: Text(
                                    AppLocalizations.of(context).groups_cancel,
                                  ),
                                ),
                                TextButton(
                                  onPressed: () =>
                                      Navigator.of(context).pop(true),
                                  child: Text(texts.revokeAction),
                                ),
                              ],
                            ),
                          );
                          if (confirmed == true) onRevoke();
                        },
                  child: Text(
                    texts.revokeAction,
                    style: TextStyle(color: colors.badText),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            [
              texts.createdLine,
              texts.lastUsedLine,
              if (revokedAt != null) texts.revokedLine(revokedAt),
            ].join('\n'),
            style: TextStyle(color: colors.muted, fontSize: 13.5, height: 1.6),
          ),
        ],
      ),
    );
  }
}

/// اختيار مدة صلاحية الرابط — `LinkDurationField`: مقترحات جاهزة +
/// مدة مخصصة مضبوطة 1..365.
class LinkDurationField extends StatefulWidget {
  const LinkDurationField({
    required this.value,
    required this.onChanged,
    super.key,
  });

  final int value;
  final ValueChanged<int> onChanged;

  @override
  State<LinkDurationField> createState() => _LinkDurationFieldState();
}

class _LinkDurationFieldState extends State<LinkDurationField> {
  bool _customMode = false;
  late final TextEditingController _controller =
      TextEditingController(text: '${widget.value}');

  @override
  void didUpdateWidget(LinkDurationField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value &&
        _controller.text != '${widget.value}') {
      _controller.text = '${widget.value}';
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final isPreset = ttlPresetDays.contains(widget.value);
    final showCustom = _customMode || !isPreset;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.portal_duration_label,
            style: TextStyle(
              color: colors.muted,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          AppChipRow(
            children: [
              for (final days in ttlPresetDays)
                AppChip(
                  label: l10n.portal_duration_days('$days'),
                  selected: !showCustom && widget.value == days,
                  onSelected: (_) {
                    setState(() => _customMode = false);
                    widget.onChanged(days);
                  },
                ),
              AppChip(
                label: l10n.portal_duration_custom_chip,
                selected: showCustom,
                onSelected: (_) => setState(() => _customMode = true),
              ),
            ],
          ),
          if (showCustom) ...[
            const SizedBox(height: 8),
            AppTextField(
              label: l10n.portal_duration_label,
              controller: _controller,
              keyboardType: TextInputType.number,
              onChanged: (text) =>
                  widget.onChanged(clampTtlDays(int.tryParse(text))),
            ),
          ],
          const SizedBox(height: 6),
          Text(
            l10n.portal_duration_save_note,
            style: TextStyle(color: colors.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

/// بطاقة شرح «عنده كلمة سر» (D2) — تحل محل عرض التوليد كله.
class PasswordSetCard extends StatelessWidget {
  const PasswordSetCard({required this.title, required this.body, super.key});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.soft,
        border: Border.all(color: colors.primary.withValues(alpha: 0.3)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.key_outlined, size: 18, color: colors.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(body, style: const TextStyle(fontSize: 13.5, height: 1.6)),
        ],
      ),
    );
  }
}

/// بطاقة الرابط الجديد — يظهر مرة واحدة: نسخ + واتساب + ملاحظة الضياع.
class FreshLinkCard extends StatefulWidget {
  const FreshLinkCard({
    required this.title,
    required this.link,
    required this.copyLabel,
    required this.copiedLabel,
    required this.note,
    this.whatsappUrl,
    this.whatsappLabel,
    super.key,
  });

  final String title;
  final String link;
  final String copyLabel;
  final String copiedLabel;
  final String note;
  final String? whatsappUrl;
  final String? whatsappLabel;

  @override
  State<FreshLinkCard> createState() => _FreshLinkCardState();
}

class _FreshLinkCardState extends State<FreshLinkCard> {
  bool _copied = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.okSoft,
        border: Border.all(color: colors.ok.withValues(alpha: 0.4)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.check, size: 18, color: colors.okText),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  widget.title,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: colors.card,
              border: Border.all(color: colors.border),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: SelectableText(
                widget.link,
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              AppButton(
                label: _copied ? widget.copiedLabel : widget.copyLabel,
                icon: _copied ? Icons.check : Icons.copy_outlined,
                variant: AppButtonVariant.soft,
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: widget.link));
                  if (!mounted) return;
                  setState(() => _copied = true);
                  Future<void>.delayed(const Duration(seconds: 2), () {
                    if (mounted) setState(() => _copied = false);
                  });
                },
              ),
              if (widget.whatsappUrl != null && widget.whatsappLabel != null)
                AppButton(
                  label: widget.whatsappLabel!,
                  icon: Icons.chat_outlined,
                  onPressed: () => openExternalUrl(widget.whatsappUrl!),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            widget.note,
            style: TextStyle(color: colors.muted, fontSize: 12, height: 1.6),
          ),
        ],
      ),
    );
  }
}

/// قسم حساب الدخول — `PortalAccountBlock`: حالة الحساب، إيقاف/
/// تفعيل، إبطال الجلسات، تعيين/إعادة ضبط كلمة السر، وإرسال
/// البيانات واتساب بعد الحفظ مباشرة.
class PortalAccountBlock extends StatefulWidget {
  const PortalAccountBlock({
    required this.account,
    required this.targetKnown,
    required this.targetId,
    required this.usernameHint,
    required this.saving,
    required this.justSetUsername,
    required this.justSetPassword,
    required this.whatsappUrl,
    required this.lastLoginLine,
    required this.onSetPassword,
    required this.onToggleActive,
    required this.onRevokeSessions,
    required this.onPasswordEdited,
    super.key,
  });

  final PortalAccount? account;
  final bool targetKnown;
  final String? targetId;
  final String? usernameHint;
  final bool saving;
  final String? justSetUsername;
  final String? justSetPassword;
  final String? whatsappUrl;
  final String lastLoginLine;
  final ValueChanged<String> onSetPassword;
  final VoidCallback onToggleActive;
  final VoidCallback onRevokeSessions;
  final VoidCallback onPasswordEdited;

  @override
  State<PortalAccountBlock> createState() => _PortalAccountBlockState();
}

class _PortalAccountBlockState extends State<PortalAccountBlock> {
  final TextEditingController _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final account = widget.account;
    final problem =
        _password.text.isEmpty ? null : portalPasswordProblem(_password.text);
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.key_outlined, size: 20, color: colors.primary),
              const SizedBox(width: 8),
              Text(
                l10n.portal_account_title,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            l10n.portal_account_intro,
            style: TextStyle(color: colors.muted, fontSize: 13.5, height: 1.6),
          ),
          const SizedBox(height: 12),
          if (widget.targetKnown && widget.targetId == null)
            Text(
              l10n.portal_account_no_guardian_yet,
              style: TextStyle(color: colors.muted, fontSize: 13.5),
            )
          else ...[
            if (account != null)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.bg,
                  border: Border.all(color: colors.border),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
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
                        Text(
                          '${l10n.portal_account_username_label}: ',
                          style: const TextStyle(fontSize: 13.5),
                        ),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            account.username,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      widget.lastLoginLine,
                      style: TextStyle(color: colors.muted, fontSize: 12),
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
                              : Icons.person_outline,
                          variant: AppButtonVariant.soft,
                          onPressed:
                              widget.saving ? null : widget.onToggleActive,
                        ),
                        AppButton(
                          label: l10n.portal_account_revoke_sessions,
                          icon: Icons.logout_outlined,
                          variant: AppButtonVariant.soft,
                          onPressed:
                              widget.saving ? null : widget.onRevokeSessions,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            AppTextField(
              label: l10n.portal_account_password_label,
              controller: _password,
              hint: widget.usernameHint == null
                  ? null
                  : l10n.portal_account_password_for_hint(
                      widget.usernameHint!,
                    ),
              error:
                  problem == null ? null : l10n.portal_account_password_problem,
              onChanged: (_) {
                widget.onPasswordEdited();
                setState(() {});
              },
            ),
            const SizedBox(height: 8),
            AppButton(
              label: widget.saving
                  ? l10n.portal_account_saving
                  : account != null
                      ? l10n.portal_account_reset_password
                      : l10n.portal_account_set_password,
              icon: Icons.key_outlined,
              full: true,
              loading: widget.saving,
              onPressed:
                  widget.saving || _password.text.isEmpty || problem != null
                      ? null
                      : () {
                          final password = _password.text;
                          _password.clear();
                          widget.onSetPassword(password);
                        },
            ),
            if (widget.justSetUsername != null)
              Container(
                margin: const EdgeInsets.only(top: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.okSoft,
                  border: Border.all(color: colors.ok.withValues(alpha: 0.4)),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.check, size: 18, color: colors.okText),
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
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${l10n.portal_account_username_label}: ',
                          style: const TextStyle(fontSize: 13.5),
                        ),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            widget.justSetUsername!,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.portal_account_saved_note,
                      style: TextStyle(color: colors.muted, fontSize: 12),
                    ),
                    if (widget.whatsappUrl != null) ...[
                      const SizedBox(height: 10),
                      AppButton(
                        label: l10n.portal_account_send_whatsapp,
                        icon: Icons.chat_outlined,
                        onPressed: () => openExternalUrl(widget.whatsappUrl!),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
