/*
 * Service Worker — تطبيق المدرس (Phase 2، الخطوة 11)
 *
 * الاختيار: SW يدوي بسيط بدل vite-plugin-pwa/Workbox — احتياجنا ضيّق جداً
 * (قشرة تطبيق + أصول ثابتة) وقواعدنا صارمة (لا كاش لأي API أبداً)، فمكتبة
 * كاملة كانت ستضيف runtime وحزمة وتكويناً بلا مقابل، بينما ملف واحد صريح
 * يجعل كل قاعدة قابلة للمراجعة سطراً بسطر.
 *
 * الاستراتيجيات (مقصودة ومحافظة):
 * 1) التنقلات (فتح/تحديث أي صفحة): Network-First دائماً — نحاول الشبكة
 *    أولاً ونحدّث نسخة /index.html المخزنة، ولا نرجع للكاش إلا عند فشل
 *    الشبكة فعلاً (أوفلاين). هكذا لا يرى المستخدم نسخة قديمة من التطبيق
 *    بعد أي نشر جديد ما دام متصلاً — وهو خطر الـ SW الأشهر.
 * 2) الأصول الثابتة same-origin (JS/CSS مجزأة الأسماء بالبناء، الخطوط
 *    المحلية، الصور/الأيقونات): Stale-While-Revalidate — تُعرض من الكاش
 *    فوراً وتتحدث في الخلفية؛ أسماؤها المُجزّأة تجعل أي نسخة قديمة
 *    يتيمة بلا مرجع بعد تحديث index.html، فلا خطر تقادم فعلياً.
 * 3) لا اعتراض إطلاقاً لـ: أي طلب غير GET، وأي أصل خارجي (cross-origin)
 *    — وفي مقدمته *.supabase.co (بيانات/جلسات Supabase) وأي API آخر —
 *    فتلك تذهب للشبكة مباشرة كما لو لم يوجد SW، ولا تُخزَّن أي بيانات
 *    اعتماد أو جلسات أو بيانات طلاب في الكاش أبداً.
 * 4) التحديث الفوري: skipWaiting عند التثبيت + clients.claim عند التفعيل
 *    + حذف كل كاشات النسخ السابقة، فنسخة SW جديدة تحل فوراً بلا انتظار
 *    إغلاق كل التبويبات، ومع Network-First للتنقلات يصل النشر الجديد
 *    للمستخدم في أول تحديث صفحة وهو متصل.
 */

/*
 * اسم الكاش مربوط ببصمة البناء (إصلاح 2026-12-11).
 *
 * الاسم الثابت السابق كان يسمح بأن تعود قشرة /index.html المخزنة للخدمة
 * بعد فشل شبكة أثناء نشر، فتشير إلى حزمة JS من بناء سابق — ولو لم تعد
 * موجودة يبقى التطبيق على شاشة الإقلاع بلا نهاية. ربط الاسم بالبصمة
 * يجعل قشرة بناء قديم مستحيلة الخدمة بعد بناء جديد.
 *
 * البصمة تُحقن وقت البناء (vite.config.ts — closeBundle يكتبها في
 * dist/sw.js). الحقن ضروري: عامل الخدمة لا يُعاد تثبيته إلا إذا تغيّر
 * نص sw.js نفسه، وهو ثابت — فقراءة البصمة وقت التثبيت فقط كانت ستُبقي
 * الاسم من أول تثبيت إلى الأبد. بحقنها يتغيّر نص العامل مع كل بناء
 * فيُثبَّت الجديد ويحل محل القديم بكاشه الخاص.
 */
const CACHE_PREFIX = 'teacher-app-shell-'
const FALLBACK_CACHE_NAME = CACHE_PREFIX + 'v2'
const BUILD_STAMP = '__BUILD_STAMP__'
const HAS_STAMP = /^[0-9A-Za-z]+$/.test(BUILD_STAMP)
const CACHE_NAME = HAS_STAMP ? CACHE_PREFIX + BUILD_STAMP : FALLBACK_CACHE_NAME

/** قشرة التطبيق المُخزّنة عند التثبيت — أصول ثابتة فقط، بلا أي بيانات */
const SHELL_URLS = [
  '/',
  '/index.html',
  '/manifest.webmanifest',
  '/favicon.png',
  '/apple-touch-icon.png',
  '/logo.svg',
  // صورة سبلاش الإقلاع (دُفّي — MASCOT-PLAN §٦): تُخزّن مع القشرة حتى
  // يرسم السبلاش فوراً وبلا شبكة من أول زيارة تالية
  '/mascot/doffy-splash.webp',
  '/icon-192.png',
  '/icon-512.png',
  '/icon-maskable-512.png',
  // أيقونة الإشعار الصغيرة (Badge): سيلويت دُفّي أبيض على شفاف —
  // أندرويد يرسم الـbadge بقناة الألفا فقط (3A-330)
  '/badge-96.png',
]

self.addEventListener('install', (event) => {
  event.waitUntil(
    caches
      .open(CACHE_NAME)
      .then((cache) => cache.addAll(SHELL_URLS))
      .then(() => self.skipWaiting()),
  )
})

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((keys) =>
        // نمسح كل قشرة سابقة (أي اسم تحت البادئة ليس قشرة هذا البناء)،
        // ولا نلمس أي كاش لا يخصّنا
        Promise.all(
          keys
            .filter((k) => k !== CACHE_NAME && k.startsWith(CACHE_PREFIX))
            .map((k) => caches.delete(k)),
        ),
      )
      .then(() => self.clients.claim()),
  )
})

/*
 * رسالة تخطّي الانتظار من زر «تحديث التطبيق» (MR-D34): التثبيت أعلاه
 * يستدعي skipWaiting أصلاً، لكن لو وصل عامل جديد لحالة الانتظار في
 * أي مسار آخر، يقود الزر التفعيل صراحةً بهذه الرسالة وينتظر
 * controllerchange قبل التنقّل — فلا تنقّل على عامل قديم أبداً.
 */
self.addEventListener('message', (event) => {
  if (event.data && event.data.type === 'SKIP_WAITING') {
    void self.skipWaiting()
  }
})

async function networkFirstNavigation(request) {
  const cache = await caches.open(CACHE_NAME)
  try {
    const fresh = await fetch(request)
    // نحدّث نسخة القشرة المخزنة لتعمل أوفلاين لاحقاً بأحدث إصدار وصلنا
    if (fresh.ok) {
      await cache.put('/index.html', fresh.clone())
    }
    return fresh
  } catch {
    // أوفلاين فعلاً: قشرة التطبيق المخزنة (SPA تتولى التوجيه داخلياً)
    const shell = (await cache.match('/index.html')) || (await cache.match('/'))
    return shell || Response.error()
  }
}

async function staleWhileRevalidate(request) {
  const cache = await caches.open(CACHE_NAME)
  const cached = await cache.match(request)
  const network = fetch(request)
    .then((res) => {
      if (res.ok) {
        void cache.put(request, res.clone())
      }
      return res
    })
    .catch(() => cached)
  return cached || network
}

self.addEventListener('fetch', (event) => {
  const { request } = event
  if (request.method !== 'GET') return

  let url
  try {
    url = new URL(request.url)
  } catch {
    return
  }

  // أي أصل خارجي — Supabase وأي API/خطوط/خدمات خارجية — لا اعتراض ولا كاش
  if (url.origin !== self.location.origin) return
  // الـ SW نفسه لا يُخزَّن ولا يُعترض
  if (url.pathname === '/sw.js') return

  if (request.mode === 'navigate') {
    event.respondWith(networkFirstNavigation(request))
    return
  }

  const isStaticAsset =
    url.pathname.startsWith('/assets/') ||
    SHELL_URLS.includes(url.pathname) ||
    ['script', 'style', 'font', 'image', 'manifest'].includes(request.destination)
  if (isStaticAsset) {
    event.respondWith(staleWhileRevalidate(request))
  }
  // أي GET آخر من نفس الأصل: يمر للشبكة كما هو بلا تدخل
})

/*
 * إشعارات Web Push (Phase 4 — الخطوة 1) — إضافة فقط:
 * المعالجان التاليان لا يمسّان أي سلوك تخزين/اعتراض قائم أعلاه إطلاقاً
 * (لا علاقة لهما بحدث fetch). الحمولة JSON من Edge Function ‏send-push
 * بالشكل {title, body, url, tag, icon} — أي حمولة ناقصة/تالفة تسقط
 * لقيم افتراضية آمنة بدل كسر عرض الإشعار.
 */
self.addEventListener('push', (event) => {
  let data = {}
  try {
    data = event.data ? event.data.json() : {}
  } catch {
    data = {}
  }
  const title = typeof data.title === 'string' && data.title ? data.title : 'تطبيق المدرس'
  const options = {
    body: typeof data.body === 'string' ? data.body : '',
    icon: typeof data.icon === 'string' && data.icon ? data.icon : '/icon-192.png',
    badge: '/badge-96.png',
    tag: typeof data.tag === 'string' && data.tag ? data.tag : undefined,
    dir: 'rtl',
    lang: 'ar',
    data: { url: typeof data.url === 'string' && data.url ? data.url : '/' },
  }
  event.waitUntil(self.registration.showNotification(title, options))
})

self.addEventListener('notificationclick', (event) => {
  event.notification.close()
  const rawTarget =
    event.notification.data && typeof event.notification.data.url === 'string'
      ? event.notification.data.url
      : '/'
  // وجهات داخلية فقط: مسار يبدأ بـ / (لا // بروتوكول-نسبي ولا روابط خارجية) —
  // حتى لو وصلت حمولة إشعار شاذة لا تفتح رابطاً خارجياً (مراجعة أمان C-07)
  const target = rawTarget.startsWith('/') && !rawTarget.startsWith('//') ? rawTarget : '/'
  event.waitUntil(
    self.clients
      .matchAll({ type: 'window', includeUncontrolled: true })
      .then((windows) => {
        // نافذة مفتوحة أصلاً: ركّزها وانتقل داخلها بدل فتح تبويب جديد
        for (const win of windows) {
          if ('focus' in win) {
            return win.focus().then((focused) => {
              if (focused && 'navigate' in focused) {
                return focused.navigate(target).catch(() => undefined)
              }
              return undefined
            })
          }
        }
        return self.clients.openWindow(target)
      }),
  )
})
