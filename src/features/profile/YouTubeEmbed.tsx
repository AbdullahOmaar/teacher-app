import { useState } from 'react'
import { ListVideo, Play } from 'lucide-react'
import { t } from '../../i18n'
import { parseYouTubeUrl, youTubeEmbedUrl, youTubeThumbnailUrl } from './youtube'

/**
 * مشغّل يوتيوب مدمج بنمط الـFacade (قرار مالك 2026-12-01 15:24 +
 * بند المحتوى التفاعلي 15:31 — النمط القياسي عالميًا: ‏lite-youtube):
 * الكارت بيعرض الصورة المصغّرة للمحتوى نفسه + زر تشغيل، والمشغّل
 * الحقيقي (iframe ‏youtube-nocookie) بيتحمّل عند الضغط بس — أخف
 * بكتير على الصفحة (مشغّل جاهز = ~1MB قبل أي ضغطة) والطالب يشاهد
 * جوه الصفحة من غير ما يخرج. قوائم التشغيل مالهاش مصغّرة رسمية
 * فبيتعرض لها غلاف مصمم بأيقونة قائمة. رابط مش يوتيوب ⇒ null
 * والمستدعي بيكمل ببديله العادي.
 */
export function YouTubeEmbed({ url, title }: { url: string; title: string }) {
  const [active, setActive] = useState(false)
  const ref = parseYouTubeUrl(url)
  if (!ref) return null

  if (active) {
    return (
      <div
        className="relative w-full overflow-hidden rounded-xl bg-black"
        style={{ aspectRatio: '16 / 9' }}
      >
        <iframe
          src={youTubeEmbedUrl(ref, { autoplay: true })}
          title={title}
          className="absolute inset-0 h-full w-full border-0"
          loading="lazy"
          allow="accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture"
          allowFullScreen
          referrerPolicy="strict-origin-when-cross-origin"
        />
      </div>
    )
  }

  const thumb = youTubeThumbnailUrl(ref)
  return (
    <button
      type="button"
      onClick={() => setActive(true)}
      aria-label={t('profile.ytPlay', { title })}
      className="relative block w-full cursor-pointer overflow-hidden rounded-xl border-0 bg-black p-0"
      style={{ aspectRatio: '16 / 9' }}
    >
      {thumb ? (
        <img
          src={thumb}
          alt=""
          loading="lazy"
          className="absolute inset-0 h-full w-full object-cover opacity-90"
        />
      ) : (
        <span className="absolute inset-0 flex flex-col items-center justify-center gap-2 bg-gradient-to-br from-violet-950 to-black text-white/85">
          <ListVideo size={40} />
          <span className="text-[13px] font-semibold">{t('profile.ytPlaylist')}</span>
        </span>
      )}
      <span className="absolute inset-0 flex items-center justify-center">
        <span className="flex h-14 w-14 items-center justify-center rounded-full bg-black/60 text-white">
          <Play size={26} />
        </span>
      </span>
    </button>
  )
}
