import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
// خط IBM Plex Sans Arabic مضمّن محلياً (woff2 عبر @fontsource) —
// بلا أي اعتماد على Google Fonts، فيعمل أوفلاين ومع PWA (بحث UIUX §4/§5)
import '@fontsource/ibm-plex-sans-arabic/400.css'
import '@fontsource/ibm-plex-sans-arabic/500.css'
import '@fontsource/ibm-plex-sans-arabic/600.css'
import '@fontsource/ibm-plex-sans-arabic/700.css'
// خطوط طباعة المستندات الاختيارية (مهمة 12 — ج16-1 / lib/printFonts):
// مضمّنة محلياً بنفس قرار الأوفلاين، والمتصفح لا يجلب ملفات أي خط إلا
// حين يُعرض نص به فعلاً (معاينة الإعدادات أو منطقة طباعة مختارة).
import '@fontsource/cairo/400.css'
import '@fontsource/cairo/700.css'
import '@fontsource/cairo/800.css'
import '@fontsource/tajawal/400.css'
import '@fontsource/tajawal/700.css'
import '@fontsource/tajawal/800.css'
import '@fontsource/almarai/400.css'
import '@fontsource/almarai/700.css'
import '@fontsource/almarai/800.css'
import '@fontsource/amiri/400.css'
import '@fontsource/amiri/700.css'
import './index.css'
import App from './App.tsx'
import { getLocale } from './i18n/locale.ts'
import { ensureEnDict } from './i18n/t.ts'
import { ErrorBoundary } from './components/ui/ErrorBoundary.tsx'
import { installGlobalErrorHandlers } from './lib/errorReporter.ts'
import { startWebVitals } from './lib/webVitals.ts'
import { runVersionGuard, startUpdateWatcher } from './lib/versionGuard.ts'
import { installStaleChunkRecovery } from './lib/staleChunk.ts'
// التقاط beforeinstallprompt مبكراً لبطاقة التثبيت في الإعدادات (خطوة 11)
import './lib/installPrompt'

// قياس أخطاء الإنتاج الداخلي (مهمة 11 — فجوة 21): ملتقطا النافذة
// العامان (خطأ غير مُعالج + وعد مرفوض) بجانب بلاغات حدّ الخطأ نفسه
installGlobalErrorHandlers()

// قياسات أداء الويب الحية (PR-08 — P-21): مراقبة LCP/CLS/INP/FCP/TTFB
// وإبلاغ داخلي صامت بنفس فلسفة مُرسِل الأخطاء
startWebVitals()

// حارس النسخة (3A-903): شفاء ذاتي للنسخ المثبتة القديمة — يقارن ختم
// بناء العميل بما يخدمه الخادم (version.json) ويعيد تحميلاً شافياً
// واحداً عند الاختلاف. إنتاج فقط، وفشله صامت موثّق فلا يكسر بدء
// التشغيل أبداً (انظر lib/versionGuard).
if (import.meta.env.PROD) {
  // شفاء الشانك القديم (D141): تاب مفتوح وقت النشر يفشل تحميل
  // الشانك فيه → إعادة تحميل واحدة لكل بناء، ثم رسالة «حدّث الصفحة»
  installStaleChunkRecovery()
  void runVersionGuard()
  // مراقب التحديث الصامت أثناء الجلسة (التحديث الذاتي — قرار
  // المالك 2026-12-01 ~14:13): تنزيل خلفي لعامل خدمة جديد كل
  // ساعة وعند العودة للواجهة فتُفعَّل النسخة الجديدة عند الفتح
  // البارد التالي — بلا شريط ولا زر ولا إعادة تحميل أثناء الجلسة
  startUpdateWatcher()
}

/**
 * إقلاع التطبيق — عند لغة إنجليزية محفوظة (MR-D65) يُنتظَر قاموسها
 * الكسول قبل أول تصيير حتى لا تومض أي سلسلة عربية؛ فشل جلبه لا يكسر
 * الإقلاع أبداً: تسقط t() للعربية ويكمل التطبيق (لا شاشة بيضاء).
 * بالعربية (الافتراضي) يُصيَّر فوراً كما كان دائماً.
 */
async function bootstrap() {
  if (getLocale() === 'en') {
    try {
      await ensureEnDict()
    } catch {
      // ابتلاع موثّق بقرار: قاموس مفقود لا يساوي تطبيقاً ميتاً —
      // العربية هي لغة السقوط المصممة في t() نفسها.
    }
  }
  createRoot(document.getElementById('root')!).render(
    <StrictMode>
      {/* حدّ خطأ جذري (3A-302): أي انهيار تصيير يعرض رسالة عامة + تحديث
          بدل شاشة بيضاء — انظر components/ui/ErrorBoundary.tsx */}
      <ErrorBoundary>
        <App />
      </ErrorBoundary>
    </StrictMode>,
  )
}
void bootstrap()

/*
 * تسجيل Service Worker للـ PWA (خطوة 11) — إنتاج فقط (في التطوير يمنع
 * الـ SW التحديث الفوري للكود ويشتت التصحيح). ملف public/sw.js يدوي
 * ومحافظ: قشرة + أصول ثابتة فقط، لا كاش لأي API/Supabase أبداً،
 * والتنقلات Network-First فلا نسخة قديمة بعد أي نشر (انظر ترويسة sw.js).
 * فشل التسجيل غير قاتل: التطبيق يعمل كاملاً بدونه (بلا أوفلاين للقشرة).
 */
if (import.meta.env.PROD && 'serviceWorker' in navigator) {
  window.addEventListener('load', () => {
    // updateViaCache: 'none' (MR-D34): فحوص تحديث العامل لا تمر بكاش
    // HTTP أبداً — نص العامل نفسه يُجلب من الشبكة دائماً فلا عامل قديم
    // يبقى مخفياً خلف ترويسات وسيطة
    navigator.serviceWorker
      .register('/sw.js', { updateViaCache: 'none' })
      // فحص تحديث صريح للعامل عند كل فتح (التحديث الذاتي — أمر
      // المالك 2026-12-01): التسجيل نفسه يفحص، وهذا تأكيد صريح
      // موثّق للمطلب فلا اعتماد على ضمنيات المتصفح
      .then((registration) => registration.update())
      .catch(() => {
        // تجاهل متعمّد: لا SW = تجربة ويب عادية
      })
  })
}
