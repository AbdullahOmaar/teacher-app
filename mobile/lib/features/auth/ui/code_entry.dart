import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/l10n/app_localizations.dart';

/// إدخال كود تحقق بريدي من 6 أرقام — مرآة `CodeEntry` في الويب
/// (3A-904): تلميح + البريد + عدّاد إعادة إرسال 60 ثانية (نفس حد
/// خادم البريد بين الإرسالين فلا وعد كاذب) + أخطاء مصممة.
/// التحقق وإعادة الإرسال عند المتصل (الفيوموديل) — المكوّن يملك
/// الحقل والعدّاد والملاحظة فقط، وخطأ التحقق يصله جاهزًا مترجمًا.
class CodeEntry extends StatefulWidget {
  const CodeEntry({
    required this.email,
    required this.hint,
    required this.verifyLabel,
    required this.busy,
    required this.errorMessage,
    required this.onVerify,
    required this.onResend,
    required this.onBack,
    required this.backLabel,
    super.key,
  });

  final String email;
  final String hint;
  final String verifyLabel;
  final bool busy;

  /// خطأ التحقق/إعادة الإرسال مترجمًا بمفتاحه — null بلا خطأ.
  final String? errorMessage;
  final ValueChanged<String> onVerify;

  /// إعادة الإرسال — true عند النجاح فيبدأ العدّاد وتظهر الملاحظة.
  final Future<bool> Function() onResend;
  final VoidCallback onBack;
  final String backLabel;

  @override
  State<CodeEntry> createState() => _CodeEntryState();
}

class _CodeEntryState extends State<CodeEntry> {
  static const _resendSeconds = 60;

  final _code = TextEditingController();
  String? _lengthError;
  bool _resent = false;
  int _resendIn = _resendSeconds;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startCountdown();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  void _startCountdown() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() {
        _resendIn = _resendIn > 0 ? _resendIn - 1 : 0;
        if (_resendIn == 0) timer.cancel();
      });
    });
  }

  void _verify() {
    final l10n = AppLocalizations.of(context);
    final code = _code.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _lengthError = l10n.auth_err_code_length);
      return;
    }
    setState(() => _lengthError = null);
    widget.onVerify(code);
  }

  Future<void> _resend() async {
    final ok = await widget.onResend();
    if (!ok || !mounted) return;
    setState(() {
      _code.clear();
      _resent = true;
      _resendIn = _resendSeconds;
    });
    _startCountdown();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final error = _lengthError ?? widget.errorMessage;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: colors.soft,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            widget.hint,
            style: TextStyle(fontSize: 13.5, height: 1.6, color: colors.primary),
          ),
        ),
        const SizedBox(height: 8),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Text(
            widget.email,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: colors.muted),
          ),
        ),
        if (_resent) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: colors.soft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              l10n.auth_email_code_resent_notice,
              style:
                  TextStyle(fontSize: 13.5, height: 1.6, color: colors.primary),
            ),
          ),
        ],
        if (error != null) ...[
          const SizedBox(height: 12),
          FormError(message: error),
        ],
        const SizedBox(height: 16),
        AppTextField(
            label: l10n.auth_code_label,
            textDirection: TextDirection.ltr,
            controller: _code,
            hint: '••••••',
            keyboardType: TextInputType.number,
            enabled: !widget.busy,
            onChanged: (value) {
              final digits = value.replaceAll(RegExp(r'\D'), '');
              final clipped =
                  digits.length > 6 ? digits.substring(0, 6) : digits;
              if (clipped != value) {
                _code.value = TextEditingValue(
                  text: clipped,
                  selection: TextSelection.collapsed(offset: clipped.length),
                );
              }
            },
        ),
        const SizedBox(height: 16),
        AppButton(
          label: widget.busy ? l10n.auth_verifying : widget.verifyLabel,
          full: true,
          loading: widget.busy,
          icon: Icons.check,
          onPressed: widget.busy ? null : _verify,
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            AppButton(
              label: widget.backLabel,
              variant: AppButtonVariant.ghost,
              onPressed: widget.busy ? null : widget.onBack,
            ),
            if (_resendIn > 0)
              Flexible(
                child: Text(
                  l10n.auth_resend_in('$_resendIn'),
                  textAlign: TextAlign.end,
                  style: TextStyle(fontSize: 13.5, color: colors.muted),
                ),
              )
            else
              AppButton(
                label: l10n.auth_resend_code,
                variant: AppButtonVariant.ghost,
                onPressed: widget.busy ? null : _resend,
              ),
          ],
        ),
      ],
    );
  }
}
