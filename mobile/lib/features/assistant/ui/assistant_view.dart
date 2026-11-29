import 'package:flutter/material.dart';
import 'package:mister/core/theme/app_colors.dart';

/// المساعد الذكي — **سطح «مطفأ حاليًا» المصمم فقط** (عقود v2.0 §8-3).
///
/// التفعيل قرار مالك منفصل؛ `AssistantService.send` لا يُستدعى
/// إطلاقًا من هذا السطح ما دام المساعد مطفأً — لا حقل إدخال ولا
/// زر إرسال ولا محاكاة إجابة.
///
/// فجوة مفاتيح مُبلَّغة باسمها: لا مفاتيح `assistant_*` في ARB
/// الموبايل أصلًا (قاموس الويب `ar/assistant.ts` فيه
/// ‏`assistant.title` / `assistant.disabledTitle` /
/// ‏`assistant.disabledBody` / `assistant.intro` ولم تُستورَد)؛
/// فالنصوص الثلاثة هنا منقولة **حرفيًا** من قاموس الويب نفسه —
/// باستثناء موثّق على نمط عناوين المعرض — حتى تنزل مفاتيح
/// ‏`assistant_title` / `assistant_disabled_title` /
/// ‏`assistant_disabled_body` في ARB.
class AssistantView extends StatelessWidget {
  const AssistantView({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('المساعد الذكي')),
      body: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.fromSTEB(24, 32, 24, 32),
        child: Column(
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: colors.soft,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.smart_toy_outlined,
                size: 36,
                color: colors.primary,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'المساعد مطفأ حالياً',
              style: theme.textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'المساعد الذكي لسه مش مفعّل من المنصة للسنتر ده. '
              'أول ما يتفعّل هتقدر تسأله وتنفّذ من هنا.',
              style: theme.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Text(
              'اسأل عن بيانات سنترك أو اطلب إجراءً — القراءات بتتنفذ '
              'فوراً، وأي كتابة بتتعرض عليك الأول ومش بتتنفذ إلا بعد تأكيدك.',
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
