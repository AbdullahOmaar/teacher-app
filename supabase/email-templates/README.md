# قوالب بريد المصادقة — عربي أولاً (MR-D23 — عيب زين دفعة 5ب)

رسائل التحقق التي يرسلها Supabase Auth كانت بالإنجليزية الافتراضية
(تأكيد البريد، الدعوة، رابط الدخول، إعادة التحقق، تغيير البريد) بينما
قالب استعادة كلمة المرور عربي أصلاً على المشروع. هذه الملفات هي المصدر
الوحيد للحقيقة للقوالب — نفس نمط RTL لقالب الاستعادة القائم.

## الملفات والعناوين

| الملف | الموضوع | حقل الإعداد |
| --- | --- | --- |
| confirmation.html | تأكيد بريدك في مستر | mailer_subjects_confirmation / mailer_templates_confirmation_content |
| invite.html | دعوة للانضمام كمساعد في مستر | mailer_subjects_invite / mailer_templates_invite_content |
| magic-link.html | رابط الدخول إلى مستر | mailer_subjects_magic_link / mailer_templates_magic_link_content |
| reauthentication.html | رمز التحقق في مستر | mailer_subjects_reauthentication / mailer_templates_reauthentication_content |
| recovery.html | استعادة كلمة المرور في مستر | mailer_subjects_recovery / mailer_templates_recovery_content |
| email-change.html | تأكيد بريدك الجديد في مستر | mailer_subjects_email_change / mailer_templates_email_change_content |

قالب استعادة كلمة المرور كان عربياً على المشروع فقط وبلا ملف هنا؛ أُضيف `recovery.html` (OS-19) لأن الشاشة تطلب كوداً من ٦ أرقام والقالب الحي كان يبعت رابطاً فقط — المصدر بقى في الريبو، والتطبيق على المشروع لسه خطوة إعداد.

## التطبيق على مشروع

على مشروع الديمو طُبّقت عبر Management API:
`PATCH /v1/projects/{ref}/config/auth` بالحقول العشرة أعلاه (المحتوى
كما في الملفات حرفياً). التحقق: `GET .../config/auth` — أعلام
`mailer_templates_custom_contents` تنقلب true والعناوين عربية.

**على مشروع البرودكشن الجديد: نفس الملفات تُطبَّق عند الإعداد**
(خطة النقل §٧) — القوالب إعداد مشروع لا كود، فلا تنتقل مع الهجرات.
