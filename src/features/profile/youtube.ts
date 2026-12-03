// ===========================================================================
// روابط يوتيوب ومشغّله المدمج (قرار مالك 2026-12-01 15:24): الفيديوهات
// على يوتيوب وبتتعرض عندنا — الاستضافة على يوتيوب والمشغّل مدمج جوه
// صفحة المدرّس الشخصية (الطالب يشاهد من غير ما يخرج من الصفحة)،
// ومفيش رفع فيديوهات لتخزين داخلي إطلاقاً.
//
// دوال نقية: فهم أشكال روابط يوتيوب الشائعة (مشاهدة/مختصر/شورتس/
// تضمين/قائمة) وبناء رابط التضمين على نطاق youtube-nocookie. أي رابط
// مش يوتيوب أو مش سليم بيرجع null — والعرض بيرجع بيه لشكل الرابط
// الخارجي العادي (لا كسر لأي محتوى قائم أبداً).
// ===========================================================================

export type YouTubeRef =
  | { kind: 'video'; videoId: string }
  | { kind: 'playlist'; playlistId: string }

const VIDEO_ID_RE = /^[A-Za-z0-9_-]{11}$/
const PLAYLIST_ID_RE = /^[A-Za-z0-9_-]{10,}$/

const YOUTUBE_HOSTS = new Set([
  'youtube.com',
  'www.youtube.com',
  'm.youtube.com',
  'music.youtube.com',
  'www.youtube-nocookie.com',
  'youtube-nocookie.com',
])

/** فهم رابط يوتيوب — فيديو أو قائمة تشغيل، أو null لأي حاجة تانية */
export function parseYouTubeUrl(raw: string | null | undefined): YouTubeRef | null {
  if (!raw) return null
  let u: URL
  try {
    u = new URL(raw.trim())
  } catch {
    return null
  }
  if (u.protocol !== 'http:' && u.protocol !== 'https:') return null
  const host = u.hostname.toLowerCase()
  const seg = u.pathname.split('/').filter(Boolean)

  if (host === 'youtu.be') {
    const id = seg[0] ?? ''
    return VIDEO_ID_RE.test(id) ? { kind: 'video', videoId: id } : null
  }
  if (!YOUTUBE_HOSTS.has(host)) return null

  if (seg[0] === 'watch') {
    const v = u.searchParams.get('v') ?? ''
    if (VIDEO_ID_RE.test(v)) return { kind: 'video', videoId: v }
    const list = u.searchParams.get('list') ?? ''
    if (PLAYLIST_ID_RE.test(list)) return { kind: 'playlist', playlistId: list }
    return null
  }
  if (seg[0] === 'playlist') {
    const list = u.searchParams.get('list') ?? ''
    return PLAYLIST_ID_RE.test(list) ? { kind: 'playlist', playlistId: list } : null
  }
  if (seg[0] === 'embed' && seg[1] === 'videoseries') {
    const list = u.searchParams.get('list') ?? ''
    return PLAYLIST_ID_RE.test(list) ? { kind: 'playlist', playlistId: list } : null
  }
  if (seg[0] === 'embed' || seg[0] === 'shorts' || seg[0] === 'live') {
    const id = seg[1] ?? ''
    return VIDEO_ID_RE.test(id) ? { kind: 'video', videoId: id } : null
  }
  return null
}

/** رابط التضمين الرسمي لمرجع يوتيوب مفهوم.
 *
 * نطاق التضمين هو www.youtube.com نفسه (لا youtube-nocookie):
 * النطاق البديل كان مصدر حجبٍ يمكن تجنّبه — فيديوهات بتتضمّن
 * عادي على النطاق الرئيسي وبتقابل رسالة «المحتوى محظور» على
 * nocookie (عيب مالك 2026-12-03). و`enablejsapi=1` بيفتح قناة
 * رسائل المشغّل (نفس نقل الـIFrame API) عشان الواجهة تسمع خطأ
 * الحجب (onError ‏101/150) وتبدّل لبديل المشاهدة بدل ما تعرض
 * رسالة الحجب الخام. و`origin` بيقيّد قبول المشغّل للأوامر على
 * أصل الصفحة الجارية. */
export function youTubeEmbedUrl(
  ref: YouTubeRef,
  opts?: { autoplay?: boolean; origin?: string },
): string {
  const base =
    ref.kind === 'video'
      ? `https://www.youtube.com/embed/${ref.videoId}?rel=0&enablejsapi=1`
      : `https://www.youtube.com/embed/videoseries?list=${ref.playlistId}&enablejsapi=1`
  let out = base
  if (opts?.origin) out += `&origin=${encodeURIComponent(opts.origin)}`
  return opts?.autoplay ? `${out}&autoplay=1` : out
}

/**
 * الصورة المصغّرة الرسمية للفيديو (واجهة الكارت قبل التشغيل —
 * نمط الـFacade). القوائم مالهاش مصغّرة رسمية بلا مفتاح API
 * فبيرجع null والمكوّن بيرسم غلافًا مصممًا بدلًا منها.
 */
export function youTubeThumbnailUrl(ref: YouTubeRef): string | null {
  return ref.kind === 'video'
    ? `https://i.ytimg.com/vi/${ref.videoId}/hqdefault.jpg`
    : null
}
