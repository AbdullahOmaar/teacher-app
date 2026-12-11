# المراجع الرسمي للكود — مين بيفحص، وإيه اللي يحصل لو حصته خلصت

> كتبت الوثيقة يوم 2026-12-11 بعد ما مراجعة Codex وقفت على PR #352 برسالة
> «You have reached your Codex usage limits for code reviews» والبوابة على `main`
> كانت مفتوحة أصلاً بلا أي فحص مطلوب. المصدر: إعدادات الريبو + تعليقات الـPRs.

## المراجع الرسمي

**CodeRabbit** (تطبيق `coderabbitai`) هو المراجع الآلي الرسمي على كل PR.
بيشتغل على كل الـPRs بغض النظر عن المسارات، وبيرجّع check اسمه `CodeRabbit`.

**GitGuardian Security Checks** (تطبيق `gitguardian`) هو حارس الأسرار، وcheck-ه
إلزامي كذلك.

الاتنين دول هما الـrequired status checks على `main`.

## مراجعين تانيين — مساعدين، مش بوابة

| المراجع | امتى بيشتغل | ليه مش required على main |
|---|---|---|
| `chatgpt-codex-connector` | كل PR، لكن بحصة شهرية | حصته بتخلص، فمينفعش يكون بوابة |
| Semgrep + Gitleaks + OSV | جوه وظيفة `security-scan` في `ci.yml` | `ci.yml` بيتجاهل `mobile/**` و`docs/**` و`**/*.md` |
| `flutter-check` | لما `mobile/**` يتغيّر بس | تغييرات الويب ما بتشغّلهوش |
| CI الويب (`check-and-test`, `e2e-smoke`) | لما ملفات الويب تتغيّر بس | تغييرات `mobile/**` ما بتشغّلهوش |

السبب في استبعاد الوظايف دي من قائمة الـrequired: كل واحدة منهم مربوطة بمسارات
(`paths` / `paths-ignore`)، فلو اتطلبت على `main` هتفضل «Expected» على النوع
التاني من الـPRs وتقفل الدمج للأبد. الفحص المطلوب لازم يكون فحص بيشتغل على كل PR.

## إيه اللي يحصل لما حصة أي مراجع تخلص

1. **Codex خلصت حصته:** مفيش تغيير في البوابة. CodeRabbit بيكمّل، والدمج عادي
   بعد ما check-ه ينجح. (حصل فعليًا على PR #352 و PR #407.)
2. **CodeRabbit نفسه وقع أو وقف:** البوابة بتقف، والدمج بيتمنع لحد ما يرجع.
   ده مقصود: مراجع واحد شغال أحسن من بوابة مفتوحة.
3. **GitGuardian وقع:** نفس المنطق، الدمج بيتمنع لحد ما يرجع.
4. **المدير (owner) فقط** عنده bypass على الحماية دي، عشان لو الفحوصات نفسها
   اتكسرت ما يتجمّدش الشغل بالكامل. أي استخدام للـbypass لازم يتكتب سببه في
   تعليق على الـPR. مفيش bypass لأي حساب تاني.

## إعدادات القاعدة الحالية على `main`

- Branch name pattern: `main`
- Require status checks to pass before merging: مفتوح
- Required checks: `CodeRabbit`, `GitGuardian Security Checks`
- Require branches to be up to date before merging: مقفول (عشان ما نعطّلش الشغل)
- Required approvals: ٠ (البوابة هي الفحوصات، مش موافقة بشرية)
- Do not allow bypassing the above settings: مقفول (المدير يقدر يتجاوز)
- Allow force pushes / Allow deletions: مقفولين

## خطوات إعادة الفحص

1. افتح PR صغير على `main`.
2. قبل ما الفحوصات تخلص، لازم زرار الدمج يبقى مقفول برسالة required status check.
3. بعد ما `CodeRabbit` و`GitGuardian Security Checks` ينجحوا، الدمج يتفتح.
