import { describe, expect, it } from 'vitest'
import { t } from '../../i18n'
import {
  bookFileStoragePath,
  buildPublicProfileUrl,
  isPdfContentUrl,
  isValidCoverUrl,
  isValidExternalUrl,
  isValidProfileSlug,
  normalizeProfileSlug,
  parseMyRating,
  parsePublicProfile,
  parsePersonalPageStatus,
  upsertMyProfile,
  validateBookPdfFile,
  validateContentInput,
  validateLessonInput,
} from './api'

// اختبارات وحدة لمساعدات الصفحة الشخصية النقية (0074 — 3A-929):
// تحقق السلاج والروابط ومدخلات المحتوى، والمحلّل الصارم لحمولة
// الصفحة العامة (لا تسرّب حقول خاصة أبداً). مسارات الـ RPC والبوابات
// الخادمية (ظهور/استحقاق/أهلية تقييم) تغطيها اختبارات التفويض الحية.

describe('isValidProfileSlug', () => {
  it('يقبل سلاجاً سليماً', () => {
    expect(isValidProfileSlug('mr-ahmed')).toBe(true)
    expect(isValidProfileSlug('a1b2')).toBe(true)
    expect(isValidProfileSlug('ahmed')).toBe(true)
  })

  it('يرفض القصير والطويل', () => {
    expect(isValidProfileSlug('ab')).toBe(false)
    expect(isValidProfileSlug('a'.repeat(41))).toBe(false)
  })

  it('يرفض الشرطات المعلّقة والمضاعفة والحروف الكبيرة والمسافات', () => {
    expect(isValidProfileSlug('-abc')).toBe(false)
    expect(isValidProfileSlug('abc-')).toBe(false)
    expect(isValidProfileSlug('a--b')).toBe(false)
    expect(isValidProfileSlug('Abc')).toBe(false)
    expect(isValidProfileSlug('a b')).toBe(false)
    expect(isValidProfileSlug('')).toBe(false)
  })
})

describe('normalizeProfileSlug', () => {
  it('يحوّل المسافات والشرطات السفلية لشرطات ويصغّر الحروف', () => {
    expect(normalizeProfileSlug('  Mr Ahmed_Math ')).toBe('mr-ahmed-math')
    expect(normalizeProfileSlug('AHMED--MATH')).toBe('ahmed-math')
  })

  it('يحذف أي حرف خارج النمط', () => {
    expect(normalizeProfileSlug('mr.ahmed!')).toBe('mrahmed')
    expect(normalizeProfileSlug('أحمد')).toBe('')
  })
})

describe('buildPublicProfileUrl', () => {
  it('يبني مسار /t/<slug>', () => {
    expect(buildPublicProfileUrl('https://app.example.com', 'mr-ahmed')).toBe(
      'https://app.example.com/t/mr-ahmed',
    )
  })
})

describe('isValidExternalUrl / isValidCoverUrl', () => {
  it('يقبل http/https بنطاق حقيقي', () => {
    expect(isValidExternalUrl('https://youtube.com/playlist?list=x')).toBe(true)
    expect(isValidExternalUrl('http://books.example.org/a.pdf')).toBe(true)
  })

  it('يرفض مخططات أخرى ونطاقات بلا نقطة ومسافات', () => {
    expect(isValidExternalUrl('ftp://example.com/x')).toBe(false)
    expect(isValidExternalUrl('javascript:alert(1)')).toBe(false)
    expect(isValidExternalUrl('https://localhost/x')).toBe(false)
    expect(isValidExternalUrl('https://exa mple.com')).toBe(false)
    expect(isValidExternalUrl('not-a-url')).toBe(false)
    expect(isValidExternalUrl('')).toBe(false)
  })

  it('يطبّق حدّي الطول: 1000 للمحتوى و500 للغلاف', () => {
    const long = `https://example.com/${'a'.repeat(1000)}`
    expect(isValidExternalUrl(long)).toBe(false)
    expect(isValidCoverUrl(long)).toBe(false)
    expect(isValidCoverUrl('https://cdn.example.com/cover.jpg')).toBe(true)
  })
})

describe('validateContentInput', () => {
  it('المقال يحتاج نصاً', () => {
    expect(
      validateContentInput({
        kind: 'article',
        title: 'شرح الدرس',
        description: null,
        body: '  ',
        externalUrl: null,
      }),
    ).toBe(t('profile.errBodyRequired'))
    expect(
      validateContentInput({
        kind: 'article',
        title: 'شرح الدرس',
        description: null,
        body: 'نص المقال',
        externalUrl: null,
      }),
    ).toBeNull()
  })

  it('غير المقال يحتاج رابطاً خارجياً صالحاً', () => {
    expect(
      validateContentInput({
        kind: 'book',
        title: 'كتاب التمارين',
        description: null,
        body: null,
        externalUrl: null,
      }),
    ).toBe(t('profile.errUrlInvalid'))
    expect(
      validateContentInput({
        kind: 'course',
        title: 'كورس',
        description: null,
        body: null,
        externalUrl: 'ftp://x.com/a',
      }),
    ).toBe(t('profile.errUrlInvalid'))
    expect(
      validateContentInput({
        kind: 'playlist',
        title: 'قائمة تشغيل',
        description: null,
        body: null,
        externalUrl: 'https://youtube.com/playlist?list=1',
      }),
    ).toBeNull()
  })

  it('العنوان الفارغ مرفوض قبل أي فحص آخر', () => {
    expect(
      validateContentInput({
        kind: 'article',
        title: ' ',
        description: null,
        body: 'نص',
        externalUrl: null,
      }),
    ).toBe(t('profile.errTitleRequired'))
  })
})

describe('validateLessonInput — دروس الكورسات والقوائم (0113)', () => {
  const base = {
    courseId: 'c1',
    title: 'الدرس الأول',
    durationLabel: null,
    isPublished: true,
    sortOrder: 0,
  }

  it('فيديو يوتيوب سليم يُقبل تحت كورس أو قائمة', () => {
    const input = {
      ...base,
      lessonKind: 'video' as const,
      externalUrl: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
      body: null,
    }
    expect(validateLessonInput(input, 'course')).toBeNull()
    expect(validateLessonInput(input, 'playlist')).toBeNull()
  })

  it('فيديو برابط غير يوتيوب أو رابط قائمة يُرفض', () => {
    expect(
      validateLessonInput(
        { ...base, lessonKind: 'video', externalUrl: 'https://vimeo.com/123456', body: null },
        'course',
      ),
    ).toBe(t('profile.errLessonVideoInvalid'))
    expect(
      validateLessonInput(
        {
          ...base,
          lessonKind: 'video',
          externalUrl: 'https://youtube.com/playlist?list=PL1234567890',
          body: null,
        },
        'course',
      ),
    ).toBe(t('profile.errLessonVideoInvalid'))
    expect(
      validateLessonInput(
        { ...base, lessonKind: 'video', externalUrl: null, body: null },
        'course',
      ),
    ).toBe(t('profile.errLessonVideoInvalid'))
  })

  it('قائمة التشغيل ترفض أي نوع غير الفيديو', () => {
    expect(
      validateLessonInput(
        { ...base, lessonKind: 'pdf', externalUrl: 'https://example.com/a.pdf', body: null },
        'playlist',
      ),
    ).toBe(t('profile.errLessonKindForPlaylist'))
    expect(
      validateLessonInput(
        { ...base, lessonKind: 'article', externalUrl: null, body: 'نص' },
        'playlist',
      ),
    ).toBe(t('profile.errLessonKindForPlaylist'))
  })

  it('الـPDF يحتاج رابطاً خارجياً صالحاً', () => {
    expect(
      validateLessonInput(
        { ...base, lessonKind: 'pdf', externalUrl: 'ftp://x.com/a.pdf', body: null },
        'course',
      ),
    ).toBe(t('profile.errUrlInvalid'))
    expect(
      validateLessonInput(
        { ...base, lessonKind: 'pdf', externalUrl: 'https://example.com/a.pdf', body: null },
        'course',
      ),
    ).toBeNull()
  })

  it('المقال يحتاج نصاً', () => {
    expect(
      validateLessonInput(
        { ...base, lessonKind: 'article', externalUrl: null, body: '  ' },
        'course',
      ),
    ).toBe(t('profile.errBodyRequired'))
    expect(
      validateLessonInput(
        { ...base, lessonKind: 'article', externalUrl: null, body: 'نص الدرس' },
        'course',
      ),
    ).toBeNull()
  })

  it('العنوان الفارغ مرفوض قبل أي فحص آخر', () => {
    expect(
      validateLessonInput(
        { ...base, title: ' ', lessonKind: 'pdf', externalUrl: null, body: null },
        'playlist',
      ),
    ).toBe(t('profile.errTitleRequired'))
  })
})

const VALID_PAYLOAD = {
  found: true,
  teacher: {
    display_name: 'مستر أحمد',
    avatar_url: 'https://cdn.example.com/a.png',
    headline: 'مدرّس رياضيات',
    bio: 'نبذة قصيرة',
    cover_image_url: 'https://cdn.example.com/c.jpg',
    slug: 'mr-ahmed',
    plan_slug: 'pro',
  },
  brand: { name: 'سنتر النور', logo_path: null, accent: '#3366FF' },
  posts: [
    { id: 'p1', title: 'منشور', body: 'نص المنشور', created_at: '2026-01-01' },
    { id: 'p2', title: '', body: 'بلا عنوان' },
  ],
  articles: [
    {
      id: 'a1',
      title: 'مقال',
      description: 'وصف',
      body: 'نص المقال',
      created_at: '2026-01-02',
    },
  ],
  books: [
    { id: 'b1', title: 'كتاب', description: null, external_url: 'https://books.example.com/x.pdf' },
    { id: 'b2', title: 'بلا رابط', description: null, external_url: null },
  ],
  courses: [],
  playlists: [
    { id: 'pl1', title: 'قائمة', description: 'د', external_url: 'https://youtube.com/playlist?list=1' },
  ],
  ratings: {
    count: 2,
    average: 4.5,
    items: [
      {
        id: 'r1',
        stars: 5,
        comment: 'ممتاز',
        reviewer_kind: 'guardian',
        student_name: 'محمد',
        created_at: '2026-01-03',
      },
      {
        id: 'r2',
        stars: 4,
        comment: null,
        reviewer_kind: 'student',
        student_name: 'سارة',
        created_at: '2026-01-04',
      },
    ],
  },
  booking: { available: true },
}

describe('parsePublicProfile', () => {
  it('يرسم الحمولة السليمة ويسقط العناصر الناقصة', () => {
    const out = parsePublicProfile(VALID_PAYLOAD)
    expect(out.found).toBe(true)
    if (!out.found) return
    expect(out.displayName).toBe('مستر أحمد')
    expect(out.slug).toBe('mr-ahmed')
    expect(out.planSlug).toBe('pro')
    expect(out.brandName).toBe('سنتر النور')
    expect(out.brandAccent).toBe('#3366ff')
    expect(out.posts).toHaveLength(1)
    expect(out.articles).toHaveLength(1)
    expect(out.books).toHaveLength(1)
    expect(out.playlists).toHaveLength(1)
    expect(out.ratingsCount).toBe(2)
    expect(out.ratingsAverage).toBe(4.5)
    expect(out.ratings[0]?.reviewerKind).toBe('guardian')
    expect(out.bookingAvailable).toBe(true)
  })

  it('لا يمرّر أي حقل خاص ولو لوّثت الحمولة به', () => {
    const polluted = {
      ...VALID_PAYLOAD,
      teacher: {
        ...VALID_PAYLOAD.teacher,
        phone: '01001234567',
        email: 'secret@example.com',
        teacher_id: '00000000-0000-0000-0000-000000000000',
      },
      internal_note: 'do-not-leak',
    }
    const out = parsePublicProfile(polluted)
    expect(out.found).toBe(true)
    const serialized = JSON.stringify(out)
    expect(serialized).not.toContain('01001234567')
    expect(serialized).not.toContain('secret@example.com')
    expect(serialized).not.toContain('00000000-0000-0000-0000-000000000000')
    expect(serialized).not.toContain('do-not-leak')
    expect(serialized).not.toContain('teacher_id')
  })

  it('روابط صور غير آمنة (MR-D52): تُصفَّى لـ null ولا تصل للعرض أبداً', () => {
    const out = parsePublicProfile({
      ...VALID_PAYLOAD,
      teacher: {
        ...VALID_PAYLOAD.teacher,
        avatar_url: 'javascript:alert(1)',
        cover_image_url: 'data:image/png;base64,AAAA',
      },
    })
    expect(out.found).toBe(true)
    if (!out.found) return
    expect(out.avatarUrl).toBeNull()
    expect(out.coverImageUrl).toBeNull()
    expect(JSON.stringify(out)).not.toContain('javascript:')
    expect(JSON.stringify(out)).not.toContain('data:image')
  })

  it('روابط صور سليمة تمرّ كما هي', () => {
    const out = parsePublicProfile(VALID_PAYLOAD)
    expect(out.found).toBe(true)
    if (!out.found) return
    expect(out.avatarUrl).toBe('https://cdn.example.com/a.png')
    expect(out.coverImageUrl).toBe('https://cdn.example.com/c.jpg')
  })

  it('حمولة أقدم من 0107 (بلا plan_slug) ⇒ planSlug ‏null — سلوك ما قبل البند', () => {
    const legacy = {
      ...VALID_PAYLOAD,
      teacher: { ...VALID_PAYLOAD.teacher, plan_slug: undefined },
    }
    const out = parsePublicProfile(legacy)
    expect(out.found).toBe(true)
    if (!out.found) return
    expect(out.planSlug).toBeNull()
  })

  it('found=false أو تشوّه جوهري ⇒ غير موجود', () => {
    expect(parsePublicProfile({ found: false })).toEqual({ found: false })
    expect(parsePublicProfile(null)).toEqual({ found: false })
    expect(parsePublicProfile('x')).toEqual({ found: false })
    expect(parsePublicProfile({ found: true })).toEqual({ found: false })
    expect(parsePublicProfile({ found: true, teacher: { slug: 'x' } })).toEqual({
      found: false,
    })
  })

  it('دروس الكورس المنشورة تُرسم بترتيبها والفاسد يُسقَط (0113)', () => {
    const payload = {
      ...VALID_PAYLOAD,
      courses: [
        {
          id: 'c1',
          title: 'كورس الجبر',
          description: null,
          external_url: 'https://youtube.com/playlist?list=PL1234567890',
          lessons: [
            {
              id: 'l1',
              title: 'مقدمة',
              lesson_kind: 'video',
              external_url: 'https://youtu.be/dQw4w9WgXcQ',
              body: null,
              duration_label: '10:00',
            },
            {
              id: 'l2',
              title: 'ملخص مكتوب',
              lesson_kind: 'article',
              external_url: null,
              body: 'نص الملخص',
              duration_label: null,
            },
            // فاسدة: فيديو بلا رابط
            {
              id: 'l3',
              title: 'درس ناقص',
              lesson_kind: 'video',
              external_url: null,
              body: null,
              duration_label: null,
            },
            // فاسدة: نوع مجهول
            {
              id: 'l4',
              title: 'درس غريب',
              lesson_kind: 'quiz',
              external_url: 'https://example.com/x',
              body: null,
              duration_label: null,
            },
            // فاسدة: بلا عنوان
            {
              id: 'l5',
              title: '',
              lesson_kind: 'pdf',
              external_url: 'https://example.com/a.pdf',
              body: null,
              duration_label: null,
            },
          ],
        },
      ],
    }
    const out = parsePublicProfile(payload)
    expect(out.found).toBe(true)
    if (!out.found) return
    expect(out.courses).toHaveLength(1)
    const lessons = out.courses[0]?.lessons ?? []
    expect(lessons.map((l) => l.id)).toEqual(['l1', 'l2'])
    expect(lessons[0]).toEqual({
      id: 'l1',
      title: 'مقدمة',
      kind: 'video',
      externalUrl: 'https://youtu.be/dQw4w9WgXcQ',
      body: null,
      durationLabel: '10:00',
    })
    expect(lessons[1]?.kind).toBe('article')
    expect(lessons[1]?.body).toBe('نص الملخص')
  })

  it('الكتب بلا دروس دائماً (lessons: []) وحمولة بلا حقل دروس = [] (0113)', () => {
    const out = parsePublicProfile(VALID_PAYLOAD)
    expect(out.found).toBe(true)
    if (!out.found) return
    expect(out.books[0]?.lessons).toEqual([])
    expect(out.playlists[0]?.lessons).toEqual([])
  })

  it('تقييم بنوع مراجع مجهول يُقرأ كطالب ولا يرمي', () => {    const payload = {
      ...VALID_PAYLOAD,
      ratings: {
        count: 1,
        average: 3,
        items: [
          {
            id: 'r9',
            stars: 3,
            comment: null,
            reviewer_kind: 'alien',
            student_name: 'س',
            created_at: '',
          },
        ],
      },
    }
    const out = parsePublicProfile(payload)
    expect(out.found).toBe(true)
    if (!out.found) return
    expect(out.ratings[0]?.reviewerKind).toBe('student')
  })
})

describe('parseMyRating', () => {
  it('يرسم تقييماً قائماً', () => {
    expect(parseMyRating({ stars: 4, comment: 'كويس' })).toEqual({
      stars: 4,
      comment: 'كويس',
    })
    expect(parseMyRating({ stars: 5, comment: null })).toEqual({
      stars: 5,
      comment: null,
    })
  })

  it('غياب/تشوّه ⇒ null', () => {
    expect(parseMyRating(null)).toBeNull()
    expect(parseMyRating({})).toBeNull()
    expect(parseMyRating({ stars: '5' })).toBeNull()
  })
})

// حفظ الغلاف (MR-D52): رابط غير آمن يُرفض برسالة مصمّمة قبل أي نداء
// للقاعدة — فلا يُحفظ أبداً. القيمة الفارغة (مسح الغلاف) لا تصل
// للنداء هنا لأن الحارس لا يعترضها؛ إثباتها يبقى في اختبار الواجهة.
describe('upsertMyProfile — رفض رابط الغلاف غير الآمن (MR-D52)', () => {
  const base = {
    slug: 'mr-ahmed',
    headline: null,
    bio: null,
    isPublic: true,
  }

  it('يرفض javascript: برسالة مصمّمة', async () => {
    await expect(
      upsertMyProfile('t-1', { ...base, coverImageUrl: 'javascript:alert(1)' }),
    ).rejects.toThrow(t('profile.errUrlInvalid'))
  })

  it('يرفض data: وvbscript: أيضاً', async () => {
    await expect(
      upsertMyProfile('t-1', { ...base, coverImageUrl: 'data:image/png;base64,AAAA' }),
    ).rejects.toThrow(t('profile.errUrlInvalid'))
    await expect(
      upsertMyProfile('t-1', { ...base, coverImageUrl: 'vbscript:msgbox(1)' }),
    ).rejects.toThrow(t('profile.errUrlInvalid'))
  })
})

describe('validateBookPdfFile — رفع PDF للكتب (0105)', () => {
  it('يقبل PDF داخل الحدّ', () => {
    expect(
      validateBookPdfFile({ type: 'application/pdf', size: 5 * 1024 * 1024, name: 'book.pdf' }),
    ).toBeNull()
  })

  it('يقبل امتداد .pdf لو نوع المتصفح فاضي (منتقيات أندرويد)', () => {
    expect(validateBookPdfFile({ type: '', size: 1024, name: 'كتاب.PDF' })).toBeNull()
  })

  it('يرفض غير الـPDF برسالة مصممة', () => {
    expect(validateBookPdfFile({ type: 'image/png', size: 1024, name: 'x.png' })).toBe(
      t('profile.errPdfInvalid'),
    )
    expect(validateBookPdfFile({ type: 'text/plain', size: 1024, name: 'x.pdf.txt' })).toBe(
      t('profile.errPdfInvalid'),
    )
  })

  it('يرفض الأكبر من 20 ميجا برسالة مصممة', () => {
    expect(
      validateBookPdfFile({ type: 'application/pdf', size: 21 * 1024 * 1024, name: 'big.pdf' }),
    ).toBe(t('profile.errPdfTooLarge'))
  })
})

describe('bookFileStoragePath / isPdfContentUrl (0105)', () => {
  const ours =
    'https://qkwdyqocazwhojpyifbv.supabase.co/storage/v1/object/public/teacher-content/t-1/books/abc.pdf'

  it('يستخرج مسار ملفنا من رابطه العام', () => {
    expect(bookFileStoragePath(ours)).toBe('t-1/books/abc.pdf')
  })

  it('الروابط الخارجية ليست ملفاتنا أبداً', () => {
    expect(bookFileStoragePath('https://example.com/book.pdf')).toBeNull()
    expect(bookFileStoragePath(null)).toBeNull()
    expect(bookFileStoragePath('')).toBeNull()
  })

  it('يميز روابط الـPDF لشارة العرض', () => {
    expect(isPdfContentUrl(ours)).toBe(true)
    expect(isPdfContentUrl('https://example.com/book.pdf?dl=1')).toBe(true)
    expect(isPdfContentUrl('https://youtube.com/playlist?list=x')).toBe(false)
    expect(isPdfContentUrl(null)).toBe(false)
  })
})

describe('parsePersonalPageStatus — حالة الصفحة الشخصية (0106 — MR-D71)', () => {
  it('يقبل الحمولة السليمة ويربط أسماء الحقول', () => {
    expect(
      parsePersonalPageStatus({
        entitled: true,
        has_profile: true,
        is_public: false,
        slug: 'mr_test',
      }),
    ).toEqual({ entitled: true, hasProfile: true, isPublic: false, slug: 'mr_test' })
  })

  it('يقبل slug فارغًا (لا صف بعد)', () => {
    expect(
      parsePersonalPageStatus({
        entitled: false,
        has_profile: false,
        is_public: false,
        slug: null,
      }),
    ).toEqual({ entitled: false, hasProfile: false, isPublic: false, slug: null })
  })

  it('يرفض الأشكال الفاسدة كلها بـ null (لا قفل وهمي ولا فتح وهمي)', () => {
    expect(parsePersonalPageStatus(null)).toBeNull()
    expect(parsePersonalPageStatus('entitled')).toBeNull()
    expect(parsePersonalPageStatus([])).toBeNull()
    expect(
      parsePersonalPageStatus({ entitled: 'yes', has_profile: true, is_public: true, slug: null }),
    ).toBeNull()
    expect(parsePersonalPageStatus({ entitled: true, has_profile: true })).toBeNull()
    expect(
      parsePersonalPageStatus({ entitled: true, has_profile: true, is_public: true, slug: 42 }),
    ).toBeNull()
  })
})
