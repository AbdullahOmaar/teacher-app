import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_panel_models.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_labels.dart';
import 'package:mister/l10n/app_localizations.dart';

/// ملخص إدخالات قالب للعرض — مرآة `templateEntriesSummary` في
/// الويب: أسماء مفاتيح الإدخالات مفصولة بفاصل الأيام في القاموس.
String templateEntriesSummary(
  AppLocalizations l10n,
  TemplateEntitlements entitlements,
) {
  final parts = <String>[
    for (final key in entitlements.features.keys)
      overrideKeyLabel(l10n, OverrideKind.feature, key.wire),
    for (final key in entitlements.limits.keys)
      overrideKeyLabel(l10n, OverrideKind.limit, key.wire),
    for (final key in entitlements.settings.keys)
      overrideKeyLabel(l10n, OverrideKind.setting, key.wire),
  ];
  return parts.join(l10n.format_days_separator);
}

/// نص قيمة تجاوز للعرض — مرآة `OverridesBlock` في الويب: خاصية
/// مفعّل/مقفول، حد برقمه أو «بلا حد»، إعداد باسم قناته.
String overrideValueText(
  AppLocalizations l10n,
  OverrideKind kind,
  Object? value,
) {
  return switch (kind) {
    OverrideKind.feature =>
      value == true
          ? l10n.platform_admin_override_value_on
          : l10n.platform_admin_override_value_off,
    OverrideKind.limit => value == null
        ? l10n.platform_admin_limit_unlimited
        : '${(value as num).toInt()}',
    OverrideKind.setting =>
      ConfirmationChannel.fromWire(value) != null
          ? confirmationChannelLabel(
              l10n,
              ConfirmationChannel.fromWire(value)!,
            )
          : '$value',
  };
}
