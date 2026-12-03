import { useEffect, useId, useRef, useState } from 'react'
import { ExternalLink, ListVideo, Play } from 'lucide-react'
import { t } from '../../i18n'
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
 */
export function YouTubeEmbed({ url, title }: { url: string; title: string }) {
  const [active, setActive] = useState(false)
  const [blocked, setBlocked] = useState(false)
  const [thumbFailed, setThumbFailed] = useState(false)
  const frameRef = useRef<HTMLIFrameElement | null>(null)
  const playerId = useId().replace(/[^A-Za-z0-9_-]/g, '')
  const ref = parseYouTubeUrl(url)

  // الاستماع لخطأ المشغّل أثناء نشاطه: رسالة من أصل يوتيوب حصراً،
  // بمعرّف المشغّل ده، وحدثها onError ⇒ التضمين محجوب/فاشل.
  useEffect(() => {
    if (!active || blocked) return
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
      if (msg.event !== 'onError') return
      if (msg.id !== undefined && msg.id !== playerId) return
      setBlocked(true)
    }
    window.addEventListener('message', onMessage)
    return () => window.removeEventListener('message', onMessage)
  }, [active, blocked, playerId])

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
        className="relative w-full overflow-hidden rounded-xl bg-black"
        style={{ aspectRatio: '16 / 9' }}
      >
        <iframe
          ref={frameRef}
          id={playerId}
          src={youTubeEmbedUrl(ref, {
            autoplay: true,
            origin:
              typeof window !== 'undefined' ? window.location.origin : undefined,
          })}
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
    )
  }

  if (blocked) {
    // البديل المحترم: الغلاف نفسه + زر مشاهدة صريح على يوتيوب
    return (
      <div
        className="relative block w-full overflow-hidden rounded-xl bg-black"
        style={{ aspectRatio: '16 / 9' }}
      >
        {cover}
        <span className="absolute inset-0 flex items-center justify-center bg-black/35">
          <a
            href={url}
            target="_blank"
            rel="noopener noreferrer"
            className="inline-flex items-center gap-1.5 rounded-full bg-white px-4 py-2.5 text-[14px] font-bold text-black shadow"
          >
            <ExternalLink size={17} />
            {t('profile.ytWatchOnYouTube')}
          </a>
        </span>
      </div>
    )
  }

  return (
    <button
      type="button"
      onClick={() => setActive(true)}
      aria-label={t('profile.ytPlay', { title })}
      className="relative block w-full cursor-pointer overflow-hidden rounded-xl border-0 bg-black p-0"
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
