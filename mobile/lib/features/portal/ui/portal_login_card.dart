import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/features/portal/domain/models/portal.dart';
import 'package:mister/l10n/app_localizations.dart';

/// Shared sign-in form for student/guardian access and exam entry.
class PortalLoginCard extends StatefulWidget {
  const PortalLoginCard({
    required this.role,
    required this.login,
    required this.chooseCentre,
    this.embedded = false,
    super.key,
  });

  final PortalAccountRole role;
  final bool embedded;
  final Future<List<PortalLoginChoice>> Function(
    String username,
    String password,
  ) login;
  final Future<void> Function(
    String username,
    String password,
    String accountId,
  ) chooseCentre;

  @override
  State<PortalLoginCard> createState() => _PortalLoginCardState();
}

class _PortalLoginCardState extends State<PortalLoginCard> {
  final _username = TextEditingController();
  final _password = TextEditingController();
  String? _error;
  bool _busy = false;
  List<PortalLoginChoice> _choices = const [];
  String? _choosingId;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final choices = await widget.login(
        _username.text.trim(),
        _password.text,
      );
      if (mounted) setState(() => _choices = choices);
    } on AppError catch (e) {
      if (mounted) {
        setState(
          () => _error = localizeAppError(AppLocalizations.of(context), e),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _chooseCentre(PortalLoginChoice choice) async {
    if (_choosingId != null) return;
    setState(() => _choosingId = choice.accountId);
    try {
      await widget.chooseCentre(
        _username.text.trim(),
        _password.text,
        choice.accountId,
      );
    } on AppError catch (error) {
      if (!mounted) return;
      setState(() {
        _choices = const [];
        _error = localizeAppError(AppLocalizations.of(context), error);
      });
    } finally {
      if (mounted) setState(() => _choosingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (_choices.isNotEmpty) {
      return AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.portal_login_choose_centre_title,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(l10n.portal_login_choose_centre_hint),
            const SizedBox(height: 12),
            for (final choice in _choices)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: Colors.transparent,
                  shape: RoundedRectangleBorder(
                    side: BorderSide(color: context.appColors.border),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    key: ValueKey(choice.accountId),
                    title: Text(choice.teacherName),
                    subtitle: choice.studentName == null ||
                            choice.studentName!.isEmpty
                        ? null
                        : Text(
                            l10n.portal_login_choose_student_name(
                              choice.studentName!,
                            ),
                          ),
                    trailing: _choosingId == choice.accountId
                        ? Text(l10n.portal_login_logging_in)
                        : const Icon(LucideIcons.chevron_left, size: 18),
                    enabled: _choosingId == null,
                    onTap: () => _chooseCentre(choice),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            AppButton(
              variant: AppButtonVariant.ghost,
              label: l10n.portal_login_choose_back,
              onPressed: _choosingId == null
                  ? () => setState(() => _choices = const [])
                  : null,
            ),
          ],
        ),
      );
    }
    final guardian = widget.role == PortalAccountRole.guardian;
    final form = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!widget.embedded) ...[
          Text(
            l10n.portal_login_title,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            l10n.portal_login_intro,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: context.appColors.muted,
                ),
          ),
        ],
        const SizedBox(height: 16),
        AppTextField(
          controller: _username,
          label: guardian
              ? l10n.portal_login_username_guardian
              : l10n.portal_login_username_code,
          hint: guardian
              ? l10n.portal_login_username_guardian_placeholder
              : l10n.portal_login_username_code_placeholder,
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
    return widget.embedded ? form : AppCard(child: form);
  }
}
