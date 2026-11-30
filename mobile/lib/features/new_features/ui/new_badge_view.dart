// شارة «جديد» — مرآة `NewBadge` في الويب.
// تظهر عند مداخل الخصائص غير المشاهَدة (صفوف الإعدادات).
import 'package:flutter/material.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شارة «جديد» صغيرة (عرض فقط، غير تفاعلية).
class NewBadge extends StatelessWidget {
  const NewBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppBadge(label: l10n.whatsnew_badge, tone: AppBadgeTone.primary);
  }
}
