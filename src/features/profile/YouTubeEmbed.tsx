import { parseYouTubeUrl, youTubeEmbedUrl } from './youtube'

/**
 * مشغّل يوتيوب مدمج جوه الصفحة (قرار مالك 2026-12-01 15:24):
 * الفيديو مستضاف على يوتيوب والطالب يشاهد هنا من غير ما يخرج.
 * نسبة 16:9 ثابتة، تحميل كسول، وبلا أي أثر لو الرابط مش يوتيوب
 * (المكوّن بيرجع null والمستدعي بيعرض الرابط العادي بدلاً منه).
 */
export function YouTubeEmbed({ url, title }: { url: string; title: string }) {
  const ref = parseYouTubeUrl(url)
  if (!ref) return null
  return (
    <div
      className="relative w-full overflow-hidden rounded-xl bg-black"
      style={{ aspectRatio: '16 / 9' }}
    >
      <iframe
        src={youTubeEmbedUrl(ref)}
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
