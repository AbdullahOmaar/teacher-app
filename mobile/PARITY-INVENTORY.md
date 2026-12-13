# جرد الويب مقابل فلاتر — ١٣ ديسمبر ٢٠٢٦

مرآة كاملة لمسارات الويب على تطبيق فلاتر. **المنهج:** مسارات الويب من `src/App.tsx` على `main`
(`63d599a`) — ٧١ مسار و٦٥ مكوّن شاشة · مسارات فلاتر من `mobile/lib/core/router/app_router.dart`
(٥٣ مسار) · وجود الشاشة متأكَّد من شجرة `mobile/lib` + مفاتيح `app_ar.arb`، مش من اسم الفرع.

## جرد الويب الكامل — ١٣ ديسمبر ٢٠٢٦

**المنهج:** مسارات الويب من `src/App.tsx` على `main` (`63d599a`) — ٧١ مسار و٦٥ مكوّن شاشة ·
مسارات فلاتر من `mobile/lib/core/router/app_router.dart` (٥٣ مسار) · وجود الشاشة متأكَّد من
شجرة `mobile/lib` + مفاتيح `app_ar.arb`، مش من اسم الفرع.

### الجدول

| المجال | مسارات الويب | فلاتر |
|---|---|---|
| دخول وعام | `/login` · `/reset-password` · `/privacy` · `*` (404) | ✅ الأربعة (reset عبر deep link، مش مسار مستقل) |
| بوابات عامة | `/portal` · `/portal/:studentId` · `/student-portal` · `/exam` · `/book` · `/centre` · `/t/:slug` | ✅ portal · student-portal · exam · book · 🟡 `/portal/:studentId` · ❌ `/centre` · ❌ `/t/:slug` |
| الشل | `index` · `/attendance` · `/homework` · `/quran` · `/assistant` · `/feedback` · `/support` · `/announcements` | ✅ الكل ما عدا ❌ `/attendance` (موجود `/attendance/:sessionId` بس) |
| طلبة ومال | `/students` · `/students/:id` · `/invoices` · `/invoices/:id` · `/money` · `/money/month` · `/money/day` · `/money/ledger` | ✅ الكل · 🟡 تبويبات `/students/:id` |
| مجموعات وجدول | `/groups` · `/groups/:id` · `/schedule` · `/grades` · `/assessments` · `/assessments/:id` | ✅ ما عدا 🟡 `/assessments` و🟡 بنك الأسئلة في `/assessments/:id` |
| إشعارات وأدوات | `/notifications` · `/export` · `/backup` · `/activity-log` · `/analytics` · `/at-risk` | ✅ الكل |
| إعدادات | `/settings` + ١٨ صفحة فرعية | ✅ ١٠ مسارات مستقلة · 🟡 brand · mascot · print-font · about · whatsapp · account (أقسام في صفحة واحدة) · 🟡 delete-account (dialog) · ❌ `/settings/install` |
| أدمن المنصة | `/admin` · teachers · teachers/:id · plans · audit · sections · team | ✅ الستة · ❌ `/admin/team` |
| بروفايل | `/profile` · `/profile-page` · posts · content · ratings | ✅ الأربعة · ❌ `/profile` · 🟡 الدروس |
| روابط البوابة | `/portal-links` | ❌ ناقص |

✅ = موجود ومقاس · 🟡 = موجود بشكل مختلف عن الويب (قسم جوه صفحة، أو ناقص جزء) · ❌ = ناقص.

### الناقص

`/attendance` · `/portal-links` · `/admin/team` · `/centre` · `/t/:slug` · `/profile` ·
`/settings/install` · تبويبات `/students/:id` · بنك الأسئلة/منشئ الامتحان · دروس البروفايل ·
تدفق التسجيل/الـonboarding (مفاتيحه في الـARB من غير شاشة) — بالإضافة لتفكيك ٧ شاشات إعدادات
من صفحة `/settings` الواحدة لمسارات مستقلة زي الويب.

### فروع `feat/flutter-parity-*` (٣٩)

- **ميتة/مدمجة بالكامل (٤):** `d3-d6` · `epay-push` · `reset-404` · `settings-partials`.
- **فيها كوميت واحد غير مدمج (٣٤)**، إجمالي ~٦٧ ألف سطر إضافة. الشاشات الناقصة فوق موجودة في:
  `portal-links-page` · `attendance-picker` · `admin-team` · `profile-lessons` · `signup-onboarding` ·
  `student-tabs` · `assessment-detail` · `settings-permissions` · `money-ledger` · `portal-sections` ·
  `portal-access-deeplink`.
- الباقي ميكانيكي (ريبوهات/كتابات/سلوك): `insights-repos` · `homework-grades-repos` · `invoice-writes` ·
  `schedule-actions` · `groups` · `home` · `students-fixes` · `login-details` · `plan-card` ·
  `portal-proof` · `d130-d7` · `d145` · `d147` · `d143-d144` · `d132a` · `d132b` · `admin-complete` ·
  `attendance-tools` · `assistant-previews` · `homework-behavior` · `portal-links-fixes` ·
  `portal-links` · `money`.
- كل فرع متفرّع من حالة ١٠ ديسمبر وبيلمس نفس الملفات (`providers.dart` · `supabase_service.dart` ·
  `app_router.dart` · `app_ar.arb`) — الدمج واحد واحد مع `analyze` + السويت بعد كل واحد.

### الترتيب

١. الشاشات الناقصة (١١ فرع) · ٢. تفكيك الإعدادات لمسارات + `/settings/install` · ٣. البوابات العامة
(`/centre` · `/t/:slug` · `/profile`) · ٤. الدمج الميكانيكي للـ٢٣ الباقيين · ٥. حذف الأربعة الميتة ·
٦. e2e لكل دور (مدرس · طالب · ولي أمر · أدمن) · ٧. APK (مش برودكشن).
