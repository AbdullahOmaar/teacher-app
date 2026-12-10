import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/l10n/app_localizations.dart';

/// مهلة إعادة الإرسال — تطابق حد خادم البريد بين كل إرسالين
/// (60 ث — مرآة `RESEND_SECONDS` في الويب).
const codeResendSeconds = 60;

/// إدخال كود تحقق بريدي من 6 أرقام (3A-904) — مرآة مكوّن
/// `CodeEntry` في الويب: يُركَّب فقط بعد إرسال كود فعلي فيبدأ
/// العدّاد من 60 عند التركيب — وهو نفس حد الخادم بين الإرسالين
/// فلا وعد كاذب. التحقق وإعادة الإرسال يتشاركان قفل انشغال
/// واحدًا فلا يتداخلان (3A-914).
class CodeEntry extends StatefulWidget {
  const CodeEntry({
    required this.email,
    required this.hint,
    required this.verifyLabel,
    required this.onVerify,
    required this.onResend,
    required this.onBack,
    required this.backLabel,
    super.key,
  });

  /// البريد الذي وصله الكود — يُعرَض كما هو تحت التلميح (LTR).
  final String email;

  /// نص الإرشاد أعلى الحقل (بعتنا كودًا على بريدك…).
  final String hint;

  /// نص زر التأكيد (يختلف بين التسجيل والاستعادة).
  final String verifyLabel;

  /// التحقق من الكود — يرمي AppError مصممًا عند الفشل.
  final Future<void> Function(String code) onVerify;

  /// إعادة إرسال كود جديد لنفس البريد — يرمي AppError عند الفشل.
  final Future<void> Function() onResend;

  /// الرجوع لتعديل البريد/الخطوة السابقة.
  final VoidCallback onBack;
  final String backLabel;

  @override
  State<CodeEntry> createState() => _CodeEntryState();
}

class _CodeEntryState extends State<CodeEntry> {
  final _code = TextEditingController();
  bool _busy = false;
  AppError? _error;
  String? _notice;
  int _resendIn = codeResendSeconds;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startCountdown();
  }

  void _startCountdown() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _resendIn = _resendIn > 0 ? _resendIn - 1 : 0;
        if (_resendIn == 0) _timer?.cancel();
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final code = _code.text.trim();
    setState(() => _error = null);
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(
        () => _error = const AppError(
            kind: AppErrorKind.validation, arbKey: 'auth_err_code_length',),
      );
      return;
    }
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onVerify(code);
      // النجاح يغيّر الجلسة/الشاشة عند المتصل — لا حالة محلية هنا
    } on AppError catch (e) {
      if (mounted) setState(() => _error = e);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = const AppError(
              kind: AppErrorKind.auth, arbKey: 'auth_err_otp_invalid',),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onResend();
      if (!mounted) return;
      _code.clear();
      setState(() {
        _resendIn = codeResendSeconds;
        _notice = AppLocalizations.of(context).auth_email_code_resent_notice;
      });
      _startCountdown();
    } on AppError catch (e) {
      if (mounted) setState(() => _error = e);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = const AppError(
              kind: AppErrorKind.unknown, arbKey: 'auth_resend_failed',),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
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
            style: TextStyle(fontSize: 13.5, height: 1.6, color: colors.primaryDark),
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
        if (_notice != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: colors.soft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              _notice!,
              style: TextStyle(
                  fontSize: 13.5, height: 1.6, color: colors.primaryDark,),
            ),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 12),
          FormError(message: localizeAppError(l10n, _error!)),
        ],
        const SizedBox(height: 16),
        Directionality(
          textDirection: TextDirection.ltr,
          child: AppTextField(
            label: l10n.auth_code_label,
            controller: _code,
            hint: '••••••',
            keyboardType: TextInputType.number,
            enabled: !_busy,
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
        ),
        const SizedBox(height: 16),
        AppButton(
          label: _busy ? l10n.auth_verifying : widget.verifyLabel,
          full: true,
          loading: _busy,
          onPressed: _busy ? null : _verify,
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: TextButton(
                onPressed: _busy ? null : widget.onBack,
                child: Text(widget.backLabel),
              ),
            ),
            if (_resendIn > 0)
              Flexible(
                child: Text(
                  l10n.auth_resend_in(_resendIn),
                  textAlign: TextAlign.end,
                  style: TextStyle(fontSize: 13.5, color: colors.muted),
                ),
              )
            else
              Flexible(
                child: TextButton(
                  onPressed: _busy ? null : _resend,
                  child: Text(l10n.auth_resend_code),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
