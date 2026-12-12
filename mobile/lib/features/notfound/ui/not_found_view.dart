import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/mascot_image.dart';
import 'package:mister/l10n/app_localizations.dart';

/// صفحة 404 — مرآة `NotFoundPage` في الويب (خطة الهوية P-5):
/// دُفّي بوضع الأوبس + «الصفحة دي مش في الدفتر» + زر رجوع
/// للرئيسية. تُركَّب من errorBuilder الراوتر لأي مسار مجهول —
/// وحارس الجلسة يحوّل غير المسجّل من الرئيسية للدخول كالمعتاد،
/// فلا طريق مسدود ولا فراغ ولا خطأ خام.
class NotFoundView extends StatelessWidget {
  const NotFoundView({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 384),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(
                    child: MascotImage(pose: MascotPose.oops, size: 96),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    l10n.common_not_found_title,
                    style: theme.textTheme.titleMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l10n.common_not_found_hint,
                    style: theme.textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  AppButton(
                    label: l10n.common_not_found_home,
                    icon: Icons.home,
                    onPressed: () => context.go('/home'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
