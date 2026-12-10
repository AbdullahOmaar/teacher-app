import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/l10n/app_localizations.dart';

/// بطاقة «اسم مستخدمي» — مرآة `AccountIdCard` في الويب: المعرّف
/// الذي يشاركه المدرّس ليُضاف مساعدًا هو @handle نفسه؛ وبلا اسم
/// بعد حالة مصممة تقول يختاره من تعديل الملف الشخصي.
class SettingsAccountIdCard extends StatefulWidget {
  const SettingsAccountIdCard({required this.handle, super.key});

  /// اسم مستخدم السنتر المُدار — null = لم يُدَّعَ بعد.
  final String? handle;

  @override
  State<SettingsAccountIdCard> createState() => _SettingsAccountIdCardState();
}

class _SettingsAccountIdCardState extends State<SettingsAccountIdCard> {
  bool _copied = false;

  Future<void> _copy() async {
    final handle = widget.handle;
    if (handle == null) return;
    await Clipboard.setData(ClipboardData(text: '@$handle'));
    if (!mounted) return;
    setState(() => _copied = true);
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final handle = widget.handle;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.settings_account_id_label,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          if (handle != null)
            Row(
              children: [
                Expanded(
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      '@$handle',
                      style: Theme.of(context)
                          .textTheme
                          .bodyLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                AppButton(
                  label: _copied ? l10n.settings_copied : l10n.settings_copy,
                  icon: _copied ? Icons.check : Icons.copy_outlined,
                  variant: AppButtonVariant.soft,
                  onPressed: _copy,
                ),
              ],
            )
          else
            Text(l10n.settings_account_handle_unset),
        ],
      ),
    );
  }
}

/// حالة بطاقة تأكيد البريد — مرآة `EmailConfirmCard` في الويب
/// (3A-904): ذاتية الإخفاء تمامًا لبريد مؤكَّد.
class EmailConfirmState {
  const EmailConfirmState({
    this.visible = false,
    this.email,
    this.showEntry = false,
    this.verified = false,
    this.sendBusy = false,
    this.verifying = false,
    this.sendMsgKey,
    this.sendErrorKey,
    this.codeErrorKey,
  });

  final bool visible;
  final String? email;
  final bool showEntry;
  final bool verified;
  final bool sendBusy;
  final bool verifying;
  final String? sendMsgKey;
  final String? sendErrorKey;
  final String? codeErrorKey;

  EmailConfirmState copyWith({
    bool? visible,
    String? email,
    bool? showEntry,
    bool? verified,
    bool? sendBusy,
    bool? verifying,
    String? sendMsgKey,
    bool clearSendMsg = false,
    String? sendErrorKey,
    bool clearSendError = false,
    String? codeErrorKey,
    bool clearCodeError = false,
  }) =>
      EmailConfirmState(
        visible: visible ?? this.visible,
        email: email ?? this.email,
        showEntry: showEntry ?? this.showEntry,
        verified: verified ?? this.verified,
        sendBusy: sendBusy ?? this.sendBusy,
        verifying: verifying ?? this.verifying,
        sendMsgKey: clearSendMsg ? null : (sendMsgKey ?? this.sendMsgKey),
        sendErrorKey:
            clearSendError ? null : (sendErrorKey ?? this.sendErrorKey),
        codeErrorKey:
            clearCodeError ? null : (codeErrorKey ?? this.codeErrorKey),
      );
}

/// فيوموديل تأكيد البريد: الحالة الطازجة من الخادم أولًا
/// (`fetchEmailConfirmed`) والسقوط لنسخة الجلسة عند فشلها —
/// مرآة الويب حرفيًا. أي فشل في قراءة البوابة نفسها (وضع
/// الوهمي بلا خادم) = بطاقة مخفية، لا خطأ خام.
class EmailConfirmViewModel extends Notifier<EmailConfirmState> {
  @override
  EmailConfirmState build() {
    Future.microtask(load);
    return const EmailConfirmState();
  }

  Future<void> load() async {
    try {
      final gateway = ref.read(authGatewayProvider);
      final email = gateway.currentUserEmail;
      if (email == null) return;
      final fresh = await gateway.fetchEmailConfirmed();
      final unconfirmed = fresh == null
          ? gateway.currentUserEmailUnconfirmed
          : !fresh;
      if (unconfirmed) {
        state = state.copyWith(visible: true, email: email);
      }
    } catch (_) {
      // بلا بوابة مصادقة حية (وضع الوهمي) — البطاقة مخفية.
    }
  }

  void showEntry() => state = state.copyWith(showEntry: true);

  void hideEntry() => state = state.copyWith(showEntry: false);

  Future<void> sendNew() async {
    final email = state.email;
    if (email == null || state.sendBusy) return;
    state = state.copyWith(
      sendBusy: true,
      clearSendMsg: true,
      clearSendError: true,
    );
    try {
      await ref.read(authGatewayProvider).resendConfirmation(email);
      state = state.copyWith(
        sendBusy: false,
        sendMsgKey: 'settings_email_confirm_sent',
        showEntry: true,
      );
    } catch (_) {
      state = state.copyWith(
        sendBusy: false,
        sendErrorKey: 'settings_email_confirm_send_failed',
      );
    }
  }

  Future<void> verify(String code) async {
    final email = state.email;
    if (email == null || state.verifying) return;
    state = state.copyWith(verifying: true, clearCodeError: true);
    try {
      await ref
          .read(authGatewayProvider)
          .confirmSignUpWithCode(email: email, code: code);
      state = state.copyWith(verifying: false, verified: true);
    } on AppError catch (e) {
      state = state.copyWith(verifying: false, codeErrorKey: e.arbKey);
    } catch (_) {
      state = state.copyWith(
        verifying: false,
        codeErrorKey: AppError.unknown().arbKey,
      );
    }
  }
}

final emailConfirmViewModelProvider =
    NotifierProvider<EmailConfirmViewModel, EmailConfirmState>(
  EmailConfirmViewModel.new,
);

/// بطاقة «تأكيد البريد الإلكتروني» — لا تُرسم أصلًا لبريد
/// مؤكَّد (مرآة الويب).
class SettingsEmailConfirmCard extends ConsumerStatefulWidget {
  const SettingsEmailConfirmCard({super.key});

  @override
  ConsumerState<SettingsEmailConfirmCard> createState() =>
      _SettingsEmailConfirmCardState();
}

class _SettingsEmailConfirmCardState
    extends ConsumerState<SettingsEmailConfirmCard> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(emailConfirmViewModelProvider);
    final vm = ref.read(emailConfirmViewModelProvider.notifier);
    if (state.verified) {
      return AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.settings_email_confirm_title,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.check_circle_outline, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text(l10n.settings_email_confirm_done)),
              ],
            ),
          ],
        ),
      );
    }
    if (!state.visible || state.email == null) {
      return const SizedBox.shrink();
    }
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.settings_email_confirm_title,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          if (state.showEntry) ...[
            AppTextField(
              label: l10n.settings_email_confirm_code_hint,
              controller: _code,
              keyboardType: TextInputType.number,
              maxLength: 6,
              error: state.codeErrorKey == null
                  ? null
                  : localizeAppError(
                      l10n,
                      AppError(
                        kind: AppErrorKind.validation,
                        arbKey: state.codeErrorKey!,
                      ),
                    ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: l10n.auth_verify_code,
                    loading: state.verifying,
                    onPressed: state.verifying
                        ? null
                        : () => vm.verify(_code.text),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AppButton(
                    label: l10n.settings_email_confirm_send_new,
                    variant: AppButtonVariant.soft,
                    loading: state.sendBusy,
                    onPressed: state.sendBusy ? null : vm.sendNew,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            AppButton(
              label: l10n.settings_email_confirm_back,
              variant: AppButtonVariant.ghost,
              onPressed: vm.hideEntry,
            ),
          ] else ...[
            Text(l10n.settings_email_confirm_hint),
            const SizedBox(height: 8),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                state.email!,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            if (state.sendMsgKey != null) ...[
              const SizedBox(height: 8),
              Text(l10n.settings_email_confirm_sent),
            ],
            if (state.sendErrorKey != null) ...[
              const SizedBox(height: 8),
              Text(l10n.settings_email_confirm_send_failed),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: l10n.auth_enter_confirmation_code,
                    onPressed: vm.showEntry,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AppButton(
                    label: state.sendBusy
                        ? l10n.settings_email_confirm_sending
                        : l10n.settings_email_confirm_send_new,
                    variant: AppButtonVariant.soft,
                    loading: state.sendBusy,
                    onPressed: state.sendBusy ? null : vm.sendNew,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
