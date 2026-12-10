// ودجتات دخول البوابات المشتركة — مرآة accessUi.tsx (نموذج الدخول
// ومنتقي السنتر 0099) لتستهلكها بوابة ولي الأمر/الطالب والامتحان
// بنفس الشكل، بلا نموذج ثانٍ. لا Supabase هنا — الاستدعاءات عبر
// callbacks من الفيوموديلات.
import 'package:flutter/material.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/portal/domain/models/portal.dart';
import 'package:mister/l10n/app_localizations.dart';

/// نموذج الدخول باسم الدخول وكلمة السر (PortalLoginForm).
/// الحقول الفاضية تُرفض محليًا برسالة مصممة قبل أي طلب (MR-D93).
class PortalLoginFormFields extends StatefulWidget {
  const PortalLoginFormFields({
    required this.usernameLabel,
    required this.usernamePlaceholder,
    required this.onSubmit,
    super.key,
  });

  final String usernameLabel;
  final String usernamePlaceholder;

  /// يرمي AppError عند الفشل فيعرضه النموذج؛ النجاح/الاختيار بيد المستدعي.
  final Future<void> Function(String username, String password) onSubmit;

  @override
  State<PortalLoginFormFields> createState() => _PortalLoginFormFieldsState();
}

class _PortalLoginFormFieldsState extends State<PortalLoginFormFields> {
  final _username = TextEditingController();
  final _password = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    if (_username.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = l10n.portal_login_required_error);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSubmit(_username.text.trim(), _password.text);
    } on AppError catch (e) {
      if (mounted) {
        setState(() => _error = localizeAppError(l10n, e));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          controller: _username,
          label: widget.usernameLabel,
          hint: widget.usernamePlaceholder,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        AppField(
          label: l10n.portal_login_password,
          child: TextField(
            controller: _password,
            obscureText: true,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          FieldError(message: _error!),
        ],
        const SizedBox(height: 16),
        AppButton(
          label:
              _busy ? l10n.portal_login_logging_in : l10n.portal_login_submit,
          onPressed:
              _busy || _username.text.trim().isEmpty || _password.text.isEmpty
                  ? null
                  : _submit,
        ),
      ],
    );
  }
}

/// منتقي السنتر عند تعدد المطابقات (0099): اسم السنتر + اسم الطالب
/// عنده لحساب الطالب، وزر رجوع لتعديل بيانات الدخول.
class PortalCentrePicker extends StatefulWidget {
  const PortalCentrePicker({
    required this.choices,
    required this.onChoose,
    required this.onBack,
    super.key,
  });

  final List<PortalLoginChoice> choices;

  /// يرمي AppError عند فشل الإكمال فيعرضه المنتقي (والمستدعي يرجع
  /// لنموذج الدخول كما الويب).
  final Future<void> Function(String accountId) onChoose;
  final VoidCallback onBack;

  @override
  State<PortalCentrePicker> createState() => _PortalCentrePickerState();
}

class _PortalCentrePickerState extends State<PortalCentrePicker> {
  String? _choosingId;
  String? _error;

  Future<void> _choose(PortalLoginChoice choice) async {
    if (_choosingId != null) return;
    setState(() {
      _choosingId = choice.accountId;
      _error = null;
    });
    try {
      await widget.onChoose(choice.accountId);
    } on AppError catch (e) {
      if (mounted) {
        setState(
          () => _error = localizeAppError(AppLocalizations.of(context), e),
        );
      }
    } finally {
      if (mounted) setState(() => _choosingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.apartment, size: 20, color: colors.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                l10n.portal_login_choose_centre_title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          l10n.portal_login_choose_centre_hint,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colors.muted,
              ),
        ),
        const SizedBox(height: 12),
        for (final choice in widget.choices) ...[
          AppCard(
            padding: EdgeInsets.zero,
            onTap: _choosingId != null ? null : () => _choose(choice),
            child: Padding(
              padding: const EdgeInsetsDirectional.only(
                start: 14,
                end: 14,
                top: 12,
                bottom: 12,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          choice.teacherName,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        if (choice.studentName != null)
                          Text(
                            l10n.portal_login_choose_student_name(
                              choice.studentName!,
                            ),
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: colors.muted),
                          ),
                      ],
                    ),
                  ),
                  if (_choosingId == choice.accountId)
                    Text(
                      l10n.portal_login_logging_in,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: colors.muted,
                          ),
                    )
                  else
                    Icon(
                      Icons.arrow_forward_ios,
                      size: 16,
                      color: colors.muted,
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (_error != null) ...[
          FieldError(message: _error!),
          const SizedBox(height: 8),
        ],
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: _choosingId != null ? null : widget.onBack,
            child: Text(l10n.portal_login_choose_back),
          ),
        ),
      ],
    );
  }
}
