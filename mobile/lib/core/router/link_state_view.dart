import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/l10n/app_localizations.dart';

/// حالات الروابط المصممة — لا خطأ خام أبدًا لرابط ميت أو سطح
/// لم يصل بعد (أمر مالك 2026-11-26؛ مرآة D147 في الويب).

/// مسار غير معروف (404 الويب بنصوصه حرفيًا) — زر الرجوع يمرّ
/// بالسبلاش فيوجّهه حارس الجلسة: مسجّل للرئيسية وغير مسجّل للدخول.
class LinkNotFoundView extends StatelessWidget {
  const LinkNotFoundView({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: EmptyState(
            icon: Icons.link_off,
            title: l10n.common_not_found_title,
            hint: l10n.common_not_found_hint,
            actionLabel: l10n.common_not_found_home,
            onAction: () => context.go('/splash'),
          ),
        ),
      ),
    );
  }
}

/// تعيين كلمة السر من رابط عميق — نقطة ربط #377 (الشاشة الكاملة
/// هناك بمعاملات الرابط نفسها). لحد ما تدمج: حالة مصممة صادقة
/// وزر لشاشة الدخول (منها يُطلب رابط استعادة جديد)، لا خطأ خام.
class ResetPasswordLinkView extends StatelessWidget {
  const ResetPasswordLinkView({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: EmptyState(
            icon: Icons.lock_reset,
            title: l10n.auth_reset_soon_title,
            hint: l10n.auth_reset_soon_body,
            actionLabel: l10n.auth_back_to_sign_in,
            onAction: () => context.go('/login'),
          ),
        ),
      ),
    );
  }
}
