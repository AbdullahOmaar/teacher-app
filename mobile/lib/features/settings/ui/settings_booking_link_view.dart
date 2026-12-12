import 'package:flutter/material.dart';
import 'package:mister/core/widgets/page_tool_bar.dart';
import 'package:mister/features/enrol/ui/enrol_view.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شاشة «صفحة الحجز العامة» — مرآة مسار الويب `/settings/booking-link`
/// (`BookingLinkPage` في `CardPages.tsx`): صفحة فرعية بعنوان
/// `settings.sectionEnrol`، وجوّاها بطاقة الرابط نفسها المستخدمة في
/// `/enrol` (مصدر واحد — `EnrolView` في وضع مدمج). بوابة المالك
/// داخل البطاقة نفسها (`state.isOwner`) كما في الويب.
class SettingsBookingLinkView extends StatelessWidget {
  const SettingsBookingLinkView({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 0),
              child: PageToolBar(title: l10n.settings_section_enrol),
            ),
            const Expanded(child: EnrolView(embedded: true)),
          ],
        ),
      ),
    );
  }
}
