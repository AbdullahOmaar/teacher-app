import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/router/deep_link.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_sheet.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/l10n/app_localizations.dart';

/// مدخل ولي الأمر/الطالب من شاشة الدخول — الويب يصل للبوابات
/// بالرابط الموقّع أو بحساب (اسم دخول + كلمة سر) داخل صفحة
/// البوابة نفسها؛ هنا نفس الطريقين: الصق الرابط فيُحلَّل بأشكال
/// الويب حرفيًا ويفتح السطح القائم، أو ادخل بحسابك فيفتح خطوة
/// الدخول في وضع البوابة. رابط غير صالح = رسالة مصممة في الحقل،
/// لا خطأ خام (مرآة D147).
Future<void> showPortalEntrySheet(BuildContext context) {
  return showAppSheet<void>(
    context,
    child: const PortalEntrySheet(),
  );
}

class PortalEntrySheet extends StatefulWidget {
  const PortalEntrySheet({super.key});

  @override
  State<PortalEntrySheet> createState() => _PortalEntrySheetState();
}

class _PortalEntrySheetState extends State<PortalEntrySheet> {
  final _link = TextEditingController();
  String? _linkError;

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  void _openLink() {
    final l10n = AppLocalizations.of(context);
    final parsed = parseDeepLink(_link.text);
    if (parsed == null) {
      setState(() => _linkError = l10n.auth_portal_link_invalid);
      return;
    }
    Navigator.of(context).pop();
    context.go(parsed.location);
  }

  void _openAccount(String role) {
    Navigator.of(context).pop();
    context.go('/portal-mode?role=$role');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return AppSheetScaffold(
      title: l10n.auth_portal_entry_title,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.auth_portal_entry_hint,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: colors.muted),
            ),
            const SizedBox(height: 16),
            AppTextField(
              label: l10n.auth_portal_link_label,
              controller: _link,
              hint: l10n.auth_portal_link_placeholder,
              error: _linkError,
              keyboardType: TextInputType.url,
            ),
            const SizedBox(height: 12),
            AppButton(
              label: l10n.auth_portal_link_open,
              full: true,
              onPressed: _openLink,
            ),
            const SizedBox(height: 20),
            AppButton(
              label: l10n.auth_portal_guardian_account,
              variant: AppButtonVariant.soft,
              full: true,
              onPressed: () => _openAccount('guardian'),
            ),
            const SizedBox(height: 8),
            AppButton(
              label: l10n.auth_portal_student_account,
              variant: AppButtonVariant.soft,
              full: true,
              onPressed: () => _openAccount('student'),
            ),
          ],
        ),
      ),
    );
  }
}
