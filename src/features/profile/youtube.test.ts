import { describe, expect, it } from 'vitest'
import { parseYouTubeUrl, youTubeEmbedUrl, youTubeThumbnailUrl } from './youtube'

// فهم روابط يوتيوب وبناء روابط التضمين (قرار مالك 2026-12-01:
// الفيديوهات على يوتيوب والمشغّل مدمج جوه الصفحة). أي رابط مش
// يوتيوب سليم بيرجع null فيكمل العرض كرابط خارجي عادي.

const VID = 'dQw4w9WgXcQ'
const LIST = 'PLrAXtmErZgOeiKm4sgNOknGvNjby9efdf'

describe('parseYouTubeUrl — الفيديوهات', () => {
  it('رابط مشاهدة قياسي', () => {
    expect(parseYouTubeUrl(`https://www.youtube.com/watch?v=${VID}`)).toEqual({
      kind: 'video',
      videoId: VID,
    })
  })

  it('رابط مشاهدة بباراميترات إضافية (قائمة/وقت) — الفيديو يكسب', () => {
    expect(
      parseYouTubeUrl(`https://www.youtube.com/watch?v=${VID}&list=${LIST}&t=42s`),
    ).toEqual({ kind: 'video', videoId: VID })
  })

  it('رابط مختصر youtu.be', () => {
    expect(parseYouTubeUrl(`https://youtu.be/${VID}?si=xyz`)).toEqual({
      kind: 'video',
      videoId: VID,
    })
  })

  it('شورتس ولايف وتضمين جاهز', () => {
    expect(parseYouTubeUrl(`https://www.youtube.com/shorts/${VID}`)).toEqual({
      kind: 'video',
      videoId: VID,
    })
    expect(parseYouTubeUrl(`https://www.youtube.com/live/${VID}`)).toEqual({
      kind: 'video',
      videoId: VID,
    })
    expect(parseYouTubeUrl(`https://www.youtube.com/embed/${VID}`)).toEqual({
      kind: 'video',
      videoId: VID,
    })
  })

  it('نطاقات يوتيوب البديلة (موبايل/ميوزك)', () => {
    expect(parseYouTubeUrl(`https://m.youtube.com/watch?v=${VID}`)).toEqual({
      kind: 'video',
      videoId: VID,
    })
    expect(parseYouTubeUrl(`https://music.youtube.com/watch?v=${VID}`)).toEqual({
      kind: 'video',
      videoId: VID,
    })
  })
})

describe('parseYouTubeUrl — قوائم التشغيل', () => {
  it('رابط قائمة قياسي', () => {
    expect(parseYouTubeUrl(`https://www.youtube.com/playlist?list=${LIST}`)).toEqual({
      kind: 'playlist',
      playlistId: LIST,
    })
  })

  it('تضمين videoseries جاهز', () => {
    expect(
      parseYouTubeUrl(`https://www.youtube.com/embed/videoseries?list=${LIST}`),
    ).toEqual({ kind: 'playlist', playlistId: LIST })
  })

  it('رابط مشاهدة فيه قائمة بس من غير فيديو', () => {
    expect(parseYouTubeUrl(`https://www.youtube.com/watch?list=${LIST}`)).toEqual({
      kind: 'playlist',
      playlistId: LIST,
    })
  })
})

describe('parseYouTubeUrl — الرفض الآمن', () => {
  it('مواقع تانية ورابط يوتيوب مزيف النطاق', () => {
    expect(parseYouTubeUrl('https://vimeo.com/123456789')).toBeNull()
    expect(parseYouTubeUrl(`https://youtube.com.evil.example/watch?v=${VID}`)).toBeNull()
    expect(parseYouTubeUrl('https://example.com/book.pdf')).toBeNull()
  })

  it('معرّفات فاسدة أو ناقصة', () => {
    expect(parseYouTubeUrl('https://www.youtube.com/watch?v=short')).toBeNull()
    expect(parseYouTubeUrl('https://www.youtube.com/watch')).toBeNull()
    expect(parseYouTubeUrl('https://youtu.be/')).toBeNull()
    expect(parseYouTubeUrl('https://www.youtube.com/playlist?list=x')).toBeNull()
  })

  it('مدخلات مش روابط أصلاً', () => {
    expect(parseYouTubeUrl('مش رابط')).toBeNull()
    expect(parseYouTubeUrl('')).toBeNull()
    expect(parseYouTubeUrl(null)).toBeNull()
    expect(parseYouTubeUrl(undefined)).toBeNull()
    expect(parseYouTubeUrl(`javascript:alert(1)`)).toBeNull()
  })
})

describe('youTubeEmbedUrl', () => {
  it('فيديو → embed على نطاق youtube.com الرئيسي مع enablejsapi (قناة كشف الحجب)', () => {
    expect(youTubeEmbedUrl({ kind: 'video', videoId: VID })).toBe(
      `https://www.youtube.com/embed/${VID}?rel=0&enablejsapi=1`,
    )
  })

  it('قائمة → videoseries', () => {
    expect(youTubeEmbedUrl({ kind: 'playlist', playlistId: LIST })).toBe(
      `https://www.youtube.com/embed/videoseries?list=${LIST}&enablejsapi=1`,
    )
  })

  it('تشغيل تلقائي عند التفعيل بالضغط (واجهة Facade)', () => {
    expect(youTubeEmbedUrl({ kind: 'video', videoId: VID }, { autoplay: true })).toBe(
      `https://www.youtube.com/embed/${VID}?rel=0&enablejsapi=1&autoplay=1`,
    )
    expect(
      youTubeEmbedUrl({ kind: 'playlist', playlistId: LIST }, { autoplay: true }),
    ).toBe(`https://www.youtube.com/embed/videoseries?list=${LIST}&enablejsapi=1&autoplay=1`)
  })

  it('الأصل يُلحق مثبّتاً لما يتوفّر (تقييد أوامر المشغّل على أصل الصفحة)', () => {
    expect(
      youTubeEmbedUrl(
        { kind: 'video', videoId: VID },
        { origin: 'https://mister-demo.pages.dev' },
      ),
    ).toBe(
      `https://www.youtube.com/embed/${VID}?rel=0&enablejsapi=1&origin=https%3A%2F%2Fmister-demo.pages.dev`,
    )
  })
})

describe('youTubeThumbnailUrl — مصغّرة الواجهة', () => {
  it('فيديو → مصغّرة i.ytimg الرسمية', () => {
    expect(youTubeThumbnailUrl({ kind: 'video', videoId: VID })).toBe(
      `https://i.ytimg.com/vi/${VID}/hqdefault.jpg`,
    )
  })

  it('قائمة → null (مفيش مصغّرة رسمية — غلاف مصمم بدلًا منها)', () => {
    expect(youTubeThumbnailUrl({ kind: 'playlist', playlistId: LIST })).toBeNull()
  })
})
