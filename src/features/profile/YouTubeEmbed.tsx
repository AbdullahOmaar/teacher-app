import { useEffect, useId, useRef, useState } from 'react'
import { ExternalLink, ListVideo, Maximize2, Minimize2, Play } from 'lucide-react'
import { t } from '../../i18n'
import { lockBodyScroll } from '../../lib/scrollLock'
import { parseYouTubeUrl, youTubeEmbedUrl, youTubeThumbnailUrl } from './youtube'

/**
 * مشغّل يوتيوب مدمج بنمط الـFacade (قرار مالك 2026-12-01 15:24 +
 * بند المحتوى التفاعلي 15:31 — النمط القياسي عالميًا: ‏lite-youtube):
 * الكارت بيعرض الصورة المصغّرة للمحتوى نفسه + زر تشغيل، والمشغّل
 * الحقيقي (iframe) بيتحمّل عند الضغط بس — أخف بكتير على الصفحة
 * (مشغّل جاهز = ~1MB قبل أي ضغطة) والطالب يشاهد جوه الصفحة من غير
 * ما يخرج. قوائم التشغيل مالهاش مصغّرة رسمية فبيتعرض لها غلاف
 * مصمم بأيقونة قائمة. رابط مش يوتيوب ⇒ null والمستدعي بيكمل
 * ببديله العادي.
 *
 * بديل الحجب (عيب مالك 2026-12-03 — فيديو أظهر رسالة يوتيوب
 * «المحتوى محظور»): بعض الفيديوهات ممنوعة من التضمين بقرار
 * أصحابها، فالمشغّل بيبعت خطأ onError (‏101/150) عبر قناة رسائل
 * الـIFrame API نفسها (postMessage من أصل youtube.com بعد مصافحة
 * listening على الـiframe بـenablejsapi=1). عند أي خطأ من المشغّل
 * بنبدّل فوراً للبديل المحترم: الغلاف + زر «شاهد على يوتيوب»
 * بيفتح الرابط الأصلي — رسالة الحجب الخام لا تصل للمشاهد أبداً.
 *
 * مؤقّت الجاهزية (بند مالك 18، 2026-12-03 18:16 — تكرار بند 8):
 * في نمط حجب تاني يوتيوب بيقدّم وثيقة خطأ جوه الـiframe نفسه
 * («This content is blocked») فالمشغّل لا يبقى API أصلاً — لا
 * onError ولا onReady بيوصلوا، وبديل onError لوحده بيستنّى حدثًا
 * مش جاي. فمع تشغيل المشغّل بيشتغل مؤقّت جاهزية: أي حدث صالح من
 * المشغّل (onReady/onStateChange...) دليل حياة وبيفكّ المؤقّت
 * نهائيًا لهذا التشغيل، وانعدام أي حدث لحد انقضاء المؤقّت =
 * المشغّل ميت ⇒ نفس البديل المحترم. الواجهة الأولى (الـFacade)
 * برّه هذا كله ولم تُمسّ — الحجب بيظهر عند التشغيل فقط، والإصلاح
 * محصور في نافذة ما بعد الضغطة (تصحيح مالك 18:16).
 */

/** مهلة إثبات حياة المشغّل بعد ضغطة التشغيل: صفحة التضمين +
 * مصافحة الـAPI بتكتمل عادة في أقل من ثانيتين حتى على اتصال
 * متواضع، فخمس ثوانٍ هامش بأكثر من الضعف — وفي أسوأ حال (اتصال
 * بطيء جدًا) التبديل الخاطئ بيروح لبديل محترم لا لطريق مسدود. */
// (عيب المالك 2026-12-11 3:25: «ولما أشغّله بيقولي شاهد على يوتيوب»)
// ٥ ثوانٍ كانت قصيرة على شبكة موبايل بطيئة أو سفاري (الـiframe بيتأخر
// في المصافحة) فالمشغّل السليم كان بيتحوّل لبديل «شاهد على يوتيوب».
// ١٢ ثانية + زرار «جرّب تاني» في البديل = صفر إنذار كاذب وتعارُف صريح
// على الحجب الحقيقي (onError 101/150) اللي بيظهر فورًا بلا انتظار.
const PLAYER_READY_TIMEOUT_MS = 12000
export function YouTubeEmbed({
  url,
  title,
  flush = false,
  onEnded,
  autoStart = false,
}: {
  url: string
  title: string
  /** بلا حواف مدوّرة: للعرض من الحرف للحرف جوّه شيت (طلب المالك 2026-12-11) */
  flush?: boolean
  /** (طلب المالك 2026-12-11) الفيديو خلص — البلاي ليست بتنقل للدرس اللي بعده */
  onEnded?: () => void
  /** يبدأ المشغّل فورًا من غير ضغطة (الانتقال التلقائي للدرس التالي) */
  autoStart?: boolean
}) {
  const [active, setActive] = useState(autoStart)
  // onEnded في ref: الآباء بيعملوا دالة جديدة كل رندر، ولو كانت في
  // الاعتماديات كان المستمع بيتفكّ ويتعاد كل رندر.
  const onEndedRef = useRef(onEnded)
  onEndedRef.current = onEnded
  const [blocked, setBlocked] = useState(false)
  const [expanded, setExpanded] = useState(false)
  const [thumbFailed, setThumbFailed] = useState(false)
  const frameRef = useRef<HTMLIFrameElement | null>(null)
  const playerId = useId().replace(/[^A-Za-z0-9_-]/g, '')
  const ref = parseYouTubeUrl(url)
  const embedSrc = ref
    ? youTubeEmbedUrl(ref, {
        autoplay: true,
        origin:
          typeof window !== 'undefined' ? window.location.origin : undefined,
      })
    : ''
  const radius = flush ? 'rounded-none' : 'rounded-xl'

  // (طلب المالك 2026-12-11 — «الفيديو صغير جدا») زر شاشة كاملة:
  // نفس الـiframe يتحوّل لطبقة تغطي الشاشة بتبديل كلاس فقط، فالتشغيل
  // بيكمل من نفس اللحظة (إعادة تركيب الـiframe كانت هترجّع الفيديو
  // من الأول). Esc يقفل، وتمرير الصفحة بيتقفل أثناء العرض.
  useEffect(() => {
    if (!expanded) return
    // قفل بعدّاد مشترك + تحرير على أي مسار قفل (Esc / زر التكبير /
    // خروج الفولسكرين الأصلي / تفكيك المكوّن) — عيب 2026-12-11:
    // كان الجسم بيفضل مقفول بعد قفل التكبير فيتوقف سكرول التطبيق.
    const release = lockBodyScroll()
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') setExpanded(false)
    }
    const onFullscreenChange = () => {
      // خروج من الفولسكرين الأصلي للمتصفح = الشاشة الكاملة انتهت
      if (!document.fullscreenElement) setExpanded(false)
    }
    window.addEventListener('keydown', onKey)
    document.addEventListener('fullscreenchange', onFullscreenChange)
    return () => {
      window.removeEventListener('keydown', onKey)
      document.removeEventListener('fullscreenchange', onFullscreenChange)
      release()
    }
  }, [expanded])

  // قناة المشغّل أثناء نشاطه + مؤقّت الجاهزية: رسالة من أصل يوتيوب
  // حصراً وبمعرّف المشغّل ده — ‏onError ⇒ التضمين محجوب/فاشل فوراً،
  // وأي حدث صالح آخر (onReady...) دليل حياة بيفكّ المؤقّت نهائيًا
  // لهذا التشغيل. وانقضاء المؤقّت بلا أي حدث = المشغّل قدّم وثيقة
  // خطأ ولم يبقَ API (نمط «المحتوى محظور» الصامت) ⇒ نفس البديل.
  // تغيير الفيديو (embedSrc) بيعيد تسليح المؤقّت من الصفر.
  useEffect(() => {
    if (!active || blocked || !embedSrc) return
    let alive = false
    const timer = window.setTimeout(() => {
      if (!alive) setBlocked(true)
    }, PLAYER_READY_TIMEOUT_MS)
    const onMessage = (e: MessageEvent) => {
      if (e.origin !== 'https://www.youtube.com') return
      let data: unknown = e.data
      if (typeof data === 'string') {
        try {
          data = JSON.parse(data)
        } catch {
          return
        }
      }
      if (typeof data !== 'object' || data === null) return
      const msg = data as { event?: unknown; id?: unknown }
      if (msg.id !== undefined && msg.id !== playerId) return
      if (typeof msg.event !== 'string') return
      if (msg.event === 'onError') {
        setBlocked(true)
        return
      }
      // (طلب المالك 2026-12-11) نهاية الفيديو: onStateChange/info = 0
      if (msg.event === 'onStateChange' && (msg as { info?: unknown }).info === 0) {
        onEndedRef.current?.()
        return
      }
      alive = true
      window.clearTimeout(timer)
    }
    window.addEventListener('message', onMessage)
    return () => {
      window.clearTimeout(timer)
      window.removeEventListener('message', onMessage)
    }
  }, [active, blocked, playerId, embedSrc])

  if (!ref) return null

  const thumb = youTubeThumbnailUrl(ref)
  const cover = (
    <>
      {thumb && !thumbFailed ? (
        <img
          src={thumb}
          alt=""
          loading="lazy"
          onError={() => setThumbFailed(true)}
          className="absolute inset-0 h-full w-full object-cover opacity-90"
        />
      ) : (
        <span className="absolute inset-0 flex flex-col items-center justify-center gap-2 bg-gradient-to-br from-violet-950 to-black text-white/85">
          <ListVideo size={40} />
          <span className="text-[13px] font-semibold">{t('profile.ytPlaylist')}</span>
        </span>
      )}
    </>
  )

  if (active && !blocked) {
    return (
      <div
        className={
          expanded
            ? 'fixed inset-0 z-[80] flex items-center justify-center bg-black'
            : `relative w-full overflow-hidden ${radius} bg-black`
        }
        style={expanded ? undefined : { aspectRatio: '16 / 9' }}
      >
        <div
          className={expanded ? 'relative w-full' : 'absolute inset-0'}
          style={
            expanded
              ? { aspectRatio: '16 / 9', maxWidth: 'calc(100dvh * 16 / 9)' }
              : undefined
          }
        >
        <iframe
          ref={frameRef}
          id={playerId}
          src={embedSrc}
          title={title}
          onLoad={() => {
            // مصافحة قناة الـIFrame API: من غيرها المشغّل لا يبث أحداثه
            frameRef.current?.contentWindow?.postMessage(
              JSON.stringify({
                event: 'listening',
                id: playerId,
                channel: 'widget',
              }),
              'https://www.youtube.com',
            )
          }}
          className="absolute inset-0 h-full w-full border-0"
          loading="lazy"
          allow="accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture"
          allowFullScreen
          referrerPolicy="strict-origin-when-cross-origin"
        />
        </div>
        <button
          type="button"
          onClick={() => setExpanded((v) => !v)}
          aria-label={
            expanded ? t('profile.ytExitFullscreen') : t('profile.ytFullscreen')
          }
          aria-pressed={expanded}
          className="absolute top-2 start-2 z-10 inline-flex cursor-pointer items-center gap-1.5 rounded-full border-0 bg-black/65 px-3 py-2 text-white shadow"
        >
          {expanded ? <Minimize2 size={16} /> : <Maximize2 size={16} />}
          <span className="text-[12.5px] font-semibold">
            {expanded ? t('profile.ytExitFullscreen') : t('profile.ytFullscreen')}
          </span>
        </button>
      </div>
    )
  }

  if (blocked) {
    // البديل المحترم: الغلاف نفسه + زر مشاهدة صريح على يوتيوب
    return (
      <div
        className={`relative block w-full overflow-hidden ${radius} bg-black`}
        style={{ aspectRatio: '16 / 9' }}
      >
        {cover}
        <span className="absolute inset-0 flex flex-col items-center justify-center gap-2 bg-black/35">
          <a
            href={url}
            target="_blank"
            rel="noopener noreferrer"
            className="inline-flex items-center gap-1.5 rounded-full bg-white px-4 py-2.5 text-[14px] font-bold text-black shadow"
          >
            <ExternalLink size={17} />
            {t('profile.ytWatchOnYouTube')}
          </a>
          <button
            type="button"
            onClick={() => {
              setBlocked(false)
              setActive(false)
            }}
            className="cursor-pointer rounded-full border-0 bg-black/55 px-3 py-1.5 text-[12.5px] font-semibold text-white"
          >
            {t('profile.ytRetry')}
          </button>
        </span>
      </div>
    )
  }

  return (
    <button
      type="button"
      onClick={() => setActive(true)}
      aria-label={t('profile.ytPlay', { title })}
      className={`relative block w-full cursor-pointer overflow-hidden ${radius} border-0 bg-black p-0`}
      style={{ aspectRatio: '16 / 9' }}
    >
      {cover}
      <span className="absolute inset-0 flex items-center justify-center">
        <span className="flex h-14 w-14 items-center justify-center rounded-full bg-black/60 text-white">
          <Play size={26} />
        </span>
      </span>
    </button>
  )
}
