import 'package:flutter/material.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/l10n/app_localizations.dart';

/// ملاحظات المنصة — حالة «قريبًا» المصممة فقط.
///
/// لا مفاتيح `feedback_*` في ARB الموبايل أصلًا (قاموس الويب
/// ‏`ar/feedback.ts` فيه 26 مفتاحًا ولم يُستورَد)، ولا واجهة
/// ‏`FeedbackRepository` في عقود v2.0 §8 أصلًا — فلا نموذج إرسال
/// يُبنى هنا. العنوان منقول حرفيًا من `feedback.pageTitle` في
/// الويب باستثناء موثّق؛ والجسم حالة «قريبًا» بمفتاح ARB قائم.
class FeedbackView extends StatelessWidget {
  const FeedbackView({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('ملاحظاتك لفريق مستر')),
      body: Center(
        child: EmptyState(
          icon: Icons.feedback_outlined,
          title: l10n.students_detail_coming_soon_title,
        ),
      ),
    );
  }
}
