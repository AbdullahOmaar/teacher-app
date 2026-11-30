import 'package:mister/l10n/app_localizations.dart';

/// ترجمة مفتاح رسالة نجاح من شاشات الصفحة العامة — مرآة
/// `_messageText` في شاشة مفتاح المساعد (نفس النمط: مفتاح ⇒
/// نصه المترجم؛ غير المعروف ⇒ سلسلة فارغة فلا يظهر شيء).
String profileMessageText(AppLocalizations l10n, String key) {
  return switch (key) {
    'profile_saved_toast' => l10n.profile_saved_toast,
    'profile_link_copied' => l10n.profile_link_copied,
    'profile_share_copied' => l10n.profile_share_copied,
    _ => '',
  };
}
