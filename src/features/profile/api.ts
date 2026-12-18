import { db } from '../../lib/supabase'
import { t } from '../../i18n'
import {
  BRAND_BUCKET,
  BRAND_LOGO_MAX_BYTES,
  BRAND_LOGO_MIME_EXT,
  brandLogoUrl,
  isValidAccent,
} from '../../lib/brand'
import { isSafeImageUrl, safeImageUrl } from '../../lib/imageUrl'
import { isMissingRpcFunction } from '../auth/api'
import type {
  ProfileContentKind,
  ProfileLessonKind,
  ProfileReviewerKind,
  TeacherProfileContentRow,
  TeacherProfileLessonRow,
  TeacherProfilePostRow,
  TeacherProfileRatingRow,
  TeacherProfileRow,
} from '../../types/database'
import { parseYouTubeUrl } from './youtube'

// ===========================================================================
// صفحة المدرّس الشخصية العامة (3A-929 — migration ‏0074).
//
// جهة العامة (بلا جلسة): RPC واحدة مقيدة الحقول public_teacher_profile
// بالسلاج — لا قراءة مباشرة لأي جدول من anon إطلاقاً، والحمولة تُصفّى
// هنا أيضاً بمحلّل صارم يلتقط الحقول المعلنة فقط (دفاع مزدوج: أي حقل
// خاص يتسلل خادمياً لا يمر للواجهة).
//
// جهة المدرّس (جلسة): قراءة/كتابة مباشرة على الجداول الأربعة بسياسات
// المالك (is_teacher_owner) — والتقييمات قراءة فقط (الإخفاء عبر RPC).
//
// حتى تُطبَّق 0074 عند بوابة تجميد فيز 2: الجداول/الدوال غائبة —
// isProfileSchemaMissing يميّز الغياب فتعرض الأسطح حالة «قريباً»
// المصممة بدل أي خطأ خام (قاعدة 2026-11-26).
// ===========================================================================

/** غياب مخطط 0074 (جدول/دالة غير مطبّقة بعد) — لا خطأ مستخدماً أبداً */
export function isProfileSchemaMissing(error: unknown): boolean {
  if (isMissingRpcFunction(error as { code?: string; message?: string })) {
    return true
  }
  const e = error as { code?: string; message?: string } | null
  if (!e) return false
  if (e.code === 'PGRST205' || e.code === '42P01') return true
  const msg = e.message ?? ''
  return (
    msg.includes('teacher_profile') &&
    (msg.includes('does not exist') || msg.includes('schema cache'))
  )
}

// ---------------------------------------------------------------------------
// تحققات خالصة (تُختبَر وحدوياً)
// ---------------------------------------------------------------------------

/** قاعدة السلاج — مرآة قيد المخطط حرفياً */
export const PROFILE_SLUG_RE = /^[a-z0-9]+(-[a-z0-9]+)*$/

export function isValidProfileSlug(slug: string): boolean {
  return (
    slug.length >= 3 &&
    slug.length <= 40 &&
    PROFILE_SLUG_RE.test(slug)
  )
}

/** تطبيع إدخال السلاج: صغير + مسافات لشرطات + نزع أي حرف غير مسموح */
export function normalizeProfileSlug(raw: string): string {
  return raw
    .trim()
    .toLowerCase()
    .replace(/[\s_]+/g, '-')
    .replace(/[^a-z0-9-]/g, '')
    .replace(/-+/g, '-')
    .replace(/^-+|-+$/g, '')
}

/**
 * رابط خارجي صالح: http/https فقط، بصيغة URL حقيقية، بلا فراغات —
 * يفوّض لقاعدة روابط الصور المشتركة (`isSafeImageUrl` في lib/imageUrl)
 * حتى تبقى قاعدة واحدة لكل روابط الصور المُدخلة من المدرّس (MR-D52).
 */
export function isValidExternalUrl(raw: string): boolean {
  return isSafeImageUrl(raw)
}

/** رابط غلاف صالح — نفس قاعدة الروابط الخارجية بسقف 500 (قيد المخطط) */
export function isValidCoverUrl(raw: string): boolean {
  return raw.trim().length <= 500 && isValidExternalUrl(raw)
}

export interface ContentInput {
  kind: ProfileContentKind
  title: string
  description: string | null
  body: string | null
  externalUrl: string | null
}

/**
 * تحقق إدخال عنصر محتوى — مرآة قيد المخطط: المقال يحتاج نصاً،
 * وغيره يحتاج رابطاً خارجياً صالحاً. يرجع مفتاح خطأ i18n أو null.
 */
export function validateContentInput(input: ContentInput): string | null {
  if (input.title.trim() === '' || input.title.length > 160) {
    return t('profile.errTitleRequired')
  }
  if (input.kind === 'article') {
    if (!input.body || input.body.trim() === '') {
      return t('profile.errBodyRequired')
    }
  } else {
    if (!input.externalUrl || !isValidExternalUrl(input.externalUrl)) {
      return t('profile.errUrlInvalid')
    }
  }
  return null
}

/** رابط الصفحة العامة الكامل لسلاج معطى */
export function buildPublicProfileUrl(origin: string, slug: string): string {
  return `${origin}/t/${encodeURIComponent(slug)}`
}

export interface LessonInput {
  courseId: string
  title: string
  lessonKind: ProfileLessonKind
  externalUrl: string | null
  body: string | null
  durationLabel: string | null
  isPublished: boolean
  sortOrder: number
}

/**
 * تحقق إدخال درس (0113) — مرآة قيود المخطط ومشغّل الحارس: العنوان
 * أولاً، ثم قاعدة «القائمة فيديوهات بس»، ثم شكل كل نوع: الفيديو
 * رابط يوتيوب لفيديو فعلي (لا قائمة)، والـPDF رابط خارجي صالح،
 * والمقال نص غير فارغ. يرجع رسالة i18n أو null (عقد validateContentInput).
 */
export function validateLessonInput(
  input: LessonInput,
  parentKind: ProfileContentKind,
): string | null {
  if (input.title.trim() === '' || input.title.length > 160) {
    return t('profile.errTitleRequired')
  }
  if (parentKind === 'playlist' && input.lessonKind !== 'video') {
    return t('profile.errLessonKindForPlaylist')
  }
  if (input.lessonKind === 'video') {
    const ref = input.externalUrl ? parseYouTubeUrl(input.externalUrl) : null
    if (!ref || ref.kind !== 'video') {
      return t('profile.errLessonVideoInvalid')
    }
  } else if (input.lessonKind === 'pdf') {
    if (!input.externalUrl || !isValidExternalUrl(input.externalUrl)) {
      return t('profile.errUrlInvalid')
    }
  } else {
    if (!input.body || input.body.trim() === '') {
      return t('profile.errBodyRequired')
    }
  }
  return null
}

// ---------------------------------------------------------------------------
// جهة العامة — الحمولة المصفّاة
// ---------------------------------------------------------------------------

export interface PublicProfilePost {
  id: string
  title: string
  body: string
  createdAt: string
}

export interface PublicProfileArticle {
  id: string
  title: string
  description: string | null
  body: string
  createdAt: string
}

/** درس منشور داخل كورس/قائمة في الحمولة العامة (0113) */
export interface PublicProfileLesson {
  id: string
  title: string
  kind: ProfileLessonKind
  externalUrl: string | null
  body: string | null
  durationLabel: string | null
}

export interface PublicProfileLinkItem {
  id: string
  title: string
  description: string | null
  externalUrl: string
  /** دروس العنصر المنشورة (0113) — الكتب دائماً بلا دروس ([]) */
  lessons: PublicProfileLesson[]
}

export interface PublicProfileRatingItem {
  id: string
  stars: number
  comment: string | null
  reviewerKind: ProfileReviewerKind
  studentName: string
  createdAt: string
}

export interface PublicProfile {
  found: true
  displayName: string
  avatarUrl: string | null
  /** مفتاح باقة المدرّس الحالية (0107) — مصدر شارة/أفاتار دُفّي
   *  في العرض العام؛ غيابه (حمولة أقدم من المهاجرة) = null =
   *  سلوك ما قبل البند (أفاتار أحرف وبلا شارة) */
  planSlug: string | null
  headline: string | null
  bio: string | null
  coverImageUrl: string | null
  slug: string
  brandName: string | null
  brandLogoUrl: string | null
  brandAccent: string | null
  posts: PublicProfilePost[]
  articles: PublicProfileArticle[]
  books: PublicProfileLinkItem[]
  courses: PublicProfileLinkItem[]
  playlists: PublicProfileLinkItem[]
  ratingsCount: number
  ratingsAverage: number | null
  ratings: PublicProfileRatingItem[]
  bookingAvailable: boolean
}

export type PublicProfileResult = PublicProfile | { found: false }

function asString(v: unknown): string | null {
  return typeof v === 'string' && v !== '' ? v : null
}

function asRecord(v: unknown): Record<string, unknown> | null {
  return typeof v === 'object' && v !== null
    ? (v as Record<string, unknown>)
    : null
}

function parseLinkItems(v: unknown): PublicProfileLinkItem[] {
  if (!Array.isArray(v)) return []
  const out: PublicProfileLinkItem[] = []
  for (const item of v) {
    const r = asRecord(item)
    if (!r) continue
    const id = asString(r.id)
    const title = asString(r.title)
    const url = asString(r.external_url)
    if (!id || !title || !url) continue
    out.push({
      id,
      title,
      description: asString(r.description),
      externalUrl: url,
      lessons: [],
    })
  }
  return out
}

const LESSON_KINDS: ProfileLessonKind[] = ['video', 'pdf', 'article']

/**
 * محلّل دروس صارم (0113): الدرس يحتاج معرّفاً وعنواناً ونوعاً
 * معروفاً، والفيديو/PDF يحتاجان رابطاً والمقال يحتاج نصاً — أي
 * درس ناقص يُسقَط وحده ولا يُسقط الكورس كله.
 */
function parseLessons(v: unknown): PublicProfileLesson[] {
  if (!Array.isArray(v)) return []
  const out: PublicProfileLesson[] = []
  for (const item of v) {
    const r = asRecord(item)
    if (!r) continue
    const id = asString(r.id)
    const title = asString(r.title)
    const kind = LESSON_KINDS.find((k) => k === r.lesson_kind) ?? null
    if (!id || !title || !kind) continue
    const externalUrl = asString(r.external_url)
    const body = asString(r.body)
    if (kind === 'article' ? body === null : externalUrl === null) continue
    out.push({
      id,
      title,
      kind,
      externalUrl,
      body,
      durationLabel: asString(r.duration_label),
    })
  }
  return out
}

/** عناصر كورس/قائمة: نفس صرامة parseLinkItems + دروسها المنشورة —
 *  مُصدَّرة لإعادة استخدامها في بوابة الطالب (0133): نفس الشكل
 *  الخادمي بالظبط، فالمحلّل واحد لا نسختان. */
export function parseCourseItems(v: unknown): PublicProfileLinkItem[] {
  if (!Array.isArray(v)) return []
  const out: PublicProfileLinkItem[] = []
  for (const item of v) {
    const r = asRecord(item)
    if (!r) continue
    const id = asString(r.id)
    const title = asString(r.title)
    const url = asString(r.external_url)
    if (!id || !title || !url) continue
    out.push({
      id,
      title,
      description: asString(r.description),
      externalUrl: url,
      lessons: parseLessons(r.lessons),
    })
  }
  return out
}

/**
 * محلّل صارم لحمولة public_teacher_profile: يلتقط الحقول المعلنة
 * فقط — أي حقل إضافي (هاتف/بريد/معرّف داخلي) يُسقَط هنا ولو وصل.
 * found=false عند أي تشوّه جوهري.
 */
export function parsePublicProfile(data: unknown): PublicProfileResult {
  const root = asRecord(data)
  if (!root || root.found !== true) return { found: false }
  const teacher = asRecord(root.teacher)
  if (!teacher) return { found: false }
  const displayName = asString(teacher.display_name)
  const slug = asString(teacher.slug)
  if (!displayName || !slug) return { found: false }

  const brand = asRecord(root.brand)
  const postsRaw = Array.isArray(root.posts) ? root.posts : []
  const posts: PublicProfilePost[] = []
  for (const item of postsRaw) {
    const r = asRecord(item)
    if (!r) continue
    const id = asString(r.id)
    const title = asString(r.title)
    const body = asString(r.body)
    if (!id || !title || body === null) continue
    posts.push({ id, title, body, createdAt: asString(r.created_at) ?? '' })
  }

  const articlesRaw = Array.isArray(root.articles) ? root.articles : []
  const articles: PublicProfileArticle[] = []
  for (const item of articlesRaw) {
    const r = asRecord(item)
    if (!r) continue
    const id = asString(r.id)
    const title = asString(r.title)
    const body = asString(r.body)
    if (!id || !title || body === null) continue
    articles.push({
      id,
      title,
      description: asString(r.description),
      body,
      createdAt: asString(r.created_at) ?? '',
    })
  }

  const ratings = asRecord(root.ratings)
  const ratingItemsRaw =
    ratings && Array.isArray(ratings.items) ? ratings.items : []
  const ratingItems: PublicProfileRatingItem[] = []
  for (const item of ratingItemsRaw) {
    const r = asRecord(item)
    if (!r) continue
    const id = asString(r.id)
    const stars = typeof r.stars === 'number' ? r.stars : null
    const studentName = asString(r.student_name) ?? ''
    if (!id || stars === null) continue
    ratingItems.push({
      id,
      stars,
      comment: asString(r.comment),
      reviewerKind: r.reviewer_kind === 'guardian' ? 'guardian' : 'student',
      studentName,
      createdAt: asString(r.created_at) ?? '',
    })
  }

  const booking = asRecord(root.booking)
  const accent = brand ? asString(brand.accent) : null

  return {
    found: true,
    displayName,
    // MR-D52: رابط أفاتار/غلاف غير آمن لا يصل للعرض أبداً — يسقط على null
    // فيتولّى كل موقع عرضٍ البديل المصمّم (أفاتار الأحرف / تدرّج الغلاف).
    avatarUrl: safeImageUrl(asString(teacher.avatar_url)),
    planSlug: asString(teacher.plan_slug),
    headline: asString(teacher.headline),
    bio: asString(teacher.bio),
    coverImageUrl: safeImageUrl(asString(teacher.cover_image_url)),
    slug,
    brandName: brand ? asString(brand.name) : null,
    brandLogoUrl: brand ? brandLogoUrl(asString(brand.logo_path)) : null,
    brandAccent: accent && isValidAccent(accent) ? accent.toLowerCase() : null,
    posts,
    articles,
    books: parseLinkItems(root.books),
    courses: parseCourseItems(root.courses),
    playlists: parseCourseItems(root.playlists),
    ratingsCount:
      ratings && typeof ratings.count === 'number' ? ratings.count : 0,
    ratingsAverage:
      ratings && typeof ratings.average === 'number' ? ratings.average : null,
    ratings: ratingItems,
    bookingAvailable: booking?.available === true,
  }
}

/** جلب الصفحة العامة بالسلاج — غياب الدالة (قبل 0074) = غير موجودة */
export async function fetchPublicProfile(slug: string): Promise<PublicProfileResult> {
  const { data, error } = await db().rpc('public_teacher_profile', {
    p_slug: slug,
  })
  if (error) {
    if (isMissingRpcFunction(error)) return { found: false }
    throw error
  }
  return parsePublicProfile(data)
}

// ---------------------------------------------------------------------------
// جهة المدرّس — إدارة مباشرة (سياسات المالك)
// ---------------------------------------------------------------------------

const PROFILE_COLS =
  'teacher_id, slug, headline, bio, cover_image_url, is_public, created_at, updated_at'
const POST_COLS =
  'id, teacher_id, title, body, is_published, sort_order, created_at, updated_at'
const CONTENT_COLS =
  'id, teacher_id, kind, title, description, body, external_url, is_published, sort_order, created_at, updated_at'
const RATING_COLS =
  'id, teacher_id, student_id, reviewer_kind, guardian_id, stars, comment, is_hidden, created_at, updated_at'

export async function fetchMyProfile(
  teacherId: string,
): Promise<TeacherProfileRow | null> {
  const { data, error } = await db()
    .from('teacher_profiles')
    .select(PROFILE_COLS)
    .eq('teacher_id', teacherId)
    .maybeSingle()
  if (error) throw error
  return data ?? null
}

/**
 * حالة الصفحة الشخصية لصاحبها (0106 — MR-D71): الاستحقاق (باقة
 * برو/تجاوز) + وجود الصف + الظهور + السلاج — محسوبة خادمياً لأن
 * دالة الاستحقاق نفسها مش قابلة لنداء العميل بالتصميم.
 */
export interface PersonalPageStatus {
  entitled: boolean
  hasProfile: boolean
  isPublic: boolean
  slug: string | null
}

/** محلّل صارم لحمولة حالة الصفحة — أي شكل ناقص/فاسد يرجع null */
export function parsePersonalPageStatus(raw: unknown): PersonalPageStatus | null {
  if (typeof raw !== 'object' || raw === null || Array.isArray(raw)) return null
  const o = raw as Record<string, unknown>
  if (
    typeof o.entitled !== 'boolean' ||
    typeof o.has_profile !== 'boolean' ||
    typeof o.is_public !== 'boolean'
  ) {
    return null
  }
  if (o.slug !== null && typeof o.slug !== 'string') return null
  return {
    entitled: o.entitled,
    hasProfile: o.has_profile,
    isPublic: o.is_public,
    slug: o.slug,
  }
}

/**
 * جلب حالة الصفحة — أي فشل (الدالة غائبة قبل تطبيق 0106 عند بوابة
 * التجميد، أو خطأ عابر) يرجع null = «الحالة غير معروفة» فتتصرف
 * الواجهة زي النهاردة بالظبط (المحرّر معروض). حالة «مقفولة بالباقة»
 * لا تظهر إلا بإجابة خادمية صريحة entitled=false.
 */
export async function fetchMyPersonalPageStatus(
  teacherId: string,
): Promise<PersonalPageStatus | null> {
  const { data, error } = await db().rpc('my_personal_page_status', {
    p_teacher_id: teacherId,
  })
  if (error) return null
  return parsePersonalPageStatus(data)
}

export interface ProfileUpsertInput {
  slug: string
  headline: string | null
  bio: string | null
  coverImageUrl: string | null
  isPublic: boolean
}

export async function upsertMyProfile(
  teacherId: string,
  input: ProfileUpsertInput,
): Promise<void> {
  // MR-D52: رابط غلاف غير آمن لا يُحفظ أبداً — الحارس هنا في طبقة الحفظ
  // المشتركة فيغطّي كل مسارات التعديل (إدارة الصفحة + ورقة تعديل #124).
  // القيمة الفارغة مسموحة (مسح الغلاف)؛ والقيد الأقصى 500 يبقى في
  // `isValidCoverUrl` عند النموذج.
  if (
    input.coverImageUrl !== null &&
    input.coverImageUrl !== '' &&
    !isSafeImageUrl(input.coverImageUrl)
  ) {
    throw new Error(t('profile.errUrlInvalid'))
  }
  const { error } = await db()
    .from('teacher_profiles')
    .upsert(
      {
        teacher_id: teacherId,
        slug: input.slug,
        headline: input.headline,
        bio: input.bio,
        cover_image_url: input.coverImageUrl,
        is_public: input.isPublic,
        updated_at: new Date().toISOString(),
      },
      { onConflict: 'teacher_id' },
    )
  if (error) throw error
}

// ---------------------------------------------------------------------------
// رفع صورتَي الملف (الشخصية + الغلاف) — أمر المالك 2026-11-30 «بلاش
// اللينكات»: اختيار ملف من الجهاز بدل لصق رابط خارجي. نفس bucket الشعار
// (brand-logos — migration ‏0008): قراءة عامة، وسياسات الكتابة تسمح للمالك
// بأي مسار يبدأ بـ uid — فالمسار «<teacher_id>/avatar.<ext>» و
// «<teacher_id>/cover.<ext>» داخل السياسات القائمة بلا bucket ولا مهاجرة
// جديدة. نفس قيود الشعار المفروضة خادمياً (JPG/PNG/WebP + حد 2MB) ونفس
// أسلوب رسائل الخطأ المصممة بصياغة «صورة». الرابط الناتج يُحفظ في نفس
// الحقول القائمة (teachers.avatar_url / teacher_profiles.cover_image_url)
// فالعرض لا يتغير إطلاقاً — والروابط الخارجية القديمة تبقى كما هي وتُعرض
// كالمعتاد (لا ترحيل بيانات ولا إعادة رفع قسرية).
// ---------------------------------------------------------------------------

export type ProfileImageKind = 'avatar' | 'cover'

/** تحقق نقي من ملف صورة مختار — رسالة خطأ مصممة أو null (نفس قيود الشعار) */
export function validateProfileImageFile(file: { type: string; size: number }): string | null {
  if (!BRAND_LOGO_MIME_EXT[file.type]) return t('profile.imgFormatInvalid')
  if (file.size > BRAND_LOGO_MAX_BYTES) return t('profile.imgTooLarge')
  return null
}

/**
 * مسار التخزين من رابط عام خاص بنا (bucket ‏brand-logos) — null لو الرابط
 * خارجي (روابط قديمة) فلا يُحذف من التخزين شيء ليس لنا أبداً.
 */
export function profileImageStoragePath(url: string | null | undefined): string | null {
  if (!url) return null
  const marker = `/storage/v1/object/public/${BRAND_BUCKET}/`
  const idx = url.indexOf(marker)
  if (idx < 0) return null
  const path = url.slice(idx + marker.length).split(/[?#]/)[0]
  if (!path) return null
  try {
    return decodeURIComponent(path)
  } catch {
    // رابط مشوّه الترميز — مصير واضح: لا مسار، فلا حذف
    return null
  }
}

/** رفع صورة ملف إلى التخزين — يعيد الرابط العام الجاهز للحفظ في حقل الصورة */
export async function uploadProfileImage(
  teacherId: string,
  kind: ProfileImageKind,
  file: File,
  currentUrl: string | null,
): Promise<string> {
  const invalid = validateProfileImageFile(file)
  if (invalid) throw new Error(invalid)
  const ext = BRAND_LOGO_MIME_EXT[file.type] as string
  const path = `${teacherId}/${kind}.${ext}`
  const supa = db()
  const { error } = await supa.storage
    .from(BRAND_BUCKET)
    .upload(path, file, { contentType: file.type, upsert: true, cacheControl: '31536000' })
  if (error) throw new Error(t('profile.imgUploadFailed'))
  // استبدال بامتداد مختلف: حذف الملف القديم أفضل جهد حتى لا تتراكم
  // يتامى في مجلد المدرّس — فشله لا يلغي نجاح الرفع (نمط شعار الهوية).
  const oldPath = profileImageStoragePath(currentUrl)
  if (oldPath && oldPath !== path) await removeStoragePathQuietly(oldPath)
  const { data } = supa.storage.from(BRAND_BUCKET).getPublicUrl(path)
  return data.publicUrl
}

/** حذف مسار تخزين أفضل جهد — الفشل لا يكسر العملية الأصلية أبداً */
async function removeStoragePathQuietly(path: string): Promise<void> {
  await db().storage.from(BRAND_BUCKET).remove([path]).then(
    () => {},
    () => {},
  )
}

/** حذف ملف صورة مرفوع عندنا من التخزين (أفضل جهد — الروابط الخارجية لا تُمس) */
export async function removeUploadedProfileImage(currentUrl: string | null): Promise<void> {
  const path = profileImageStoragePath(currentUrl)
  if (path) await removeStoragePathQuietly(path)
}

// ---------------------------------------------------------------------------
// رفع ملف PDF لكتاب (بند مالك 2026-12-01 — مهاجرة 0105): اختيار ملف
// من الجهاز بدل لصق رابط — bucket «teacher-content» العام (قراءة عامة
// للزائر، وكتابة للمالك داخل بادئة معرّفه بـ owns_storage_prefix).
// حدّ 20MB وPDF بس — مفروضان خادمياً في الـbucket ومدققان هنا كمان.
// الرابط العام الناتج يُحفظ في external_url القائم لعنصر الكتاب فلا
// تغيير في الجدول ولا العرض — والروابط الخارجية القديمة تبقى كما هي.
// ---------------------------------------------------------------------------

export const CONTENT_BUCKET = 'teacher-content'
export const BOOK_PDF_MAX_BYTES = 20 * 1024 * 1024

/** تحقق نقي من ملف كتاب مختار — رسالة خطأ مصممة أو null */
export function validateBookPdfFile(file: { type: string; size: number; name: string }): string | null {
  const isPdf = file.type === 'application/pdf' || file.name.toLowerCase().endsWith('.pdf')
  if (!isPdf) return t('profile.errPdfInvalid')
  if (file.size > BOOK_PDF_MAX_BYTES) return t('profile.errPdfTooLarge')
  return null
}

/**
 * مسار التخزين من رابط عام خاص بنا (bucket ‏teacher-content) — null
 * لو الرابط خارجي فلا يُحذف من التخزين شيء ليس لنا أبداً.
 */
export function bookFileStoragePath(url: string | null | undefined): string | null {
  if (!url) return null
  const marker = `/storage/v1/object/public/${CONTENT_BUCKET}/`
  const idx = url.indexOf(marker)
  if (idx < 0) return null
  const path = url.slice(idx + marker.length).split(/[?#]/)[0]
  if (!path) return null
  try {
    return decodeURIComponent(path)
  } catch {
    return null
  }
}

/** هل الرابط ملف PDF (مرفوع عندنا أو رابط خارجي آخره .pdf)؟ — لشارة العرض */
export function isPdfContentUrl(url: string | null | undefined): boolean {
  if (!url) return false
  if (bookFileStoragePath(url)) return true
  return url.split(/[?#]/)[0].toLowerCase().endsWith('.pdf')
}

/** رفع ملف كتاب PDF إلى التخزين — يعيد الرابط العام الجاهز للحفظ في external_url */
export async function uploadBookPdf(teacherId: string, file: File): Promise<string> {
  const invalid = validateBookPdfFile(file)
  if (invalid) throw new Error(invalid)
  const unique = `${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 10)}`
  const path = `${teacherId}/books/${unique}.pdf`
  const supa = db()
  const { error } = await supa.storage
    .from(CONTENT_BUCKET)
    .upload(path, file, { contentType: 'application/pdf', upsert: false, cacheControl: '31536000' })
  if (error) throw new Error(t('profile.errPdfUploadFailed'))
  const { data } = supa.storage.from(CONTENT_BUCKET).getPublicUrl(path)
  return data.publicUrl
}

/** حذف ملف كتاب مرفوع عندنا من التخزين (أفضل جهد — الروابط الخارجية لا تُمس) */
export async function removeUploadedBookFile(url: string | null | undefined): Promise<void> {
  const path = bookFileStoragePath(url)
  if (!path) return
  await db().storage.from(CONTENT_BUCKET).remove([path]).then(
    () => {},
    () => {},
  )
}

/** هل السلاج محجوز لمدرّس آخر؟ (فحص ودود قبل الحفظ — القيد هو الحاكم) */
export async function isSlugTakenByOther(
  teacherId: string,
  slug: string,
): Promise<boolean> {
  const { data, error } = await db()
    .from('teacher_profiles')
    .select('teacher_id')
    .eq('slug', slug)
    .neq('teacher_id', teacherId)
    .maybeSingle()
  if (error) throw error
  return data !== null
}

export async function fetchMyPosts(
  teacherId: string,
): Promise<TeacherProfilePostRow[]> {
  const { data, error } = await db()
    .from('teacher_profile_posts')
    .select(POST_COLS)
    .eq('teacher_id', teacherId)
    .order('created_at', { ascending: false })
  if (error) throw error
  return data ?? []
}

export interface PostInput {
  title: string
  body: string
  isPublished: boolean
}

export async function createPost(
  teacherId: string,
  input: PostInput,
): Promise<void> {
  const { error } = await db().from('teacher_profile_posts').insert({
    teacher_id: teacherId,
    title: input.title,
    body: input.body,
    is_published: input.isPublished,
  })
  if (error) throw error
}

export async function updatePost(id: string, input: PostInput): Promise<void> {
  const { error } = await db()
    .from('teacher_profile_posts')
    .update({
      title: input.title,
      body: input.body,
      is_published: input.isPublished,
      updated_at: new Date().toISOString(),
    })
    .eq('id', id)
  if (error) throw error
}

export async function deletePost(id: string): Promise<void> {
  const { error } = await db().from('teacher_profile_posts').delete().eq('id', id)
  if (error) throw error
}

export async function fetchMyContent(
  teacherId: string,
): Promise<TeacherProfileContentRow[]> {
  const { data, error } = await db()
    .from('teacher_profile_content')
    .select(CONTENT_COLS)
    .eq('teacher_id', teacherId)
    .order('kind', { ascending: true })
    .order('sort_order', { ascending: true })
    .order('created_at', { ascending: false })
  if (error) throw error
  return (data ?? []) as TeacherProfileContentRow[]
}

export async function createContent(
  teacherId: string,
  input: ContentInput & { isPublished: boolean },
): Promise<void> {
  const { error } = await db().from('teacher_profile_content').insert({
    teacher_id: teacherId,
    kind: input.kind,
    title: input.title,
    description: input.description,
    body: input.kind === 'article' ? input.body : null,
    external_url: input.kind === 'article' ? null : input.externalUrl,
    is_published: input.isPublished,
  })
  if (error) throw error
}

export async function updateContent(
  id: string,
  input: ContentInput & { isPublished: boolean },
): Promise<void> {
  // ملف كتاب مرفوع عندنا واستُبدل برابط تاني: نظّف القديم أفضل جهد
  // بعد نجاح التحديث حتى لا تتراكم يتامى في مجلد المدرّس (0105).
  const { data: oldRow } = await db()
    .from('teacher_profile_content')
    .select('external_url')
    .eq('id', id)
    .maybeSingle()
  const { error } = await db()
    .from('teacher_profile_content')
    .update({
      kind: input.kind,
      title: input.title,
      description: input.description,
      body: input.kind === 'article' ? input.body : null,
      external_url: input.kind === 'article' ? null : input.externalUrl,
      is_published: input.isPublished,
      updated_at: new Date().toISOString(),
    })
    .eq('id', id)
  if (error) throw error
  const oldUrl = (oldRow as { external_url: string | null } | null)?.external_url ?? null
  const newUrl = input.kind === 'article' ? null : input.externalUrl
  if (oldUrl && oldUrl !== newUrl) await removeUploadedBookFile(oldUrl)
}

export async function deleteContent(id: string): Promise<void> {
  // ملف كتاب مرفوع عندنا يموت مع عنصره (أفضل جهد — 0105).
  const { data: oldRow } = await db()
    .from('teacher_profile_content')
    .select('external_url')
    .eq('id', id)
    .maybeSingle()
  const { error } = await db().from('teacher_profile_content').delete().eq('id', id)
  if (error) throw error
  const oldUrl = (oldRow as { external_url: string | null } | null)?.external_url ?? null
  if (oldUrl) await removeUploadedBookFile(oldUrl)
}

// ---------------------------------------------------------------------------
// دروس الكورسات والقوائم (0113 — teacher_profile_lessons): إدارة
// مباشرة بسياسات المالك زي المحتوى بالظبط، وملف PDF الدرس المرفوع
// عندنا بيتنضّف بنفس نمط ملفات الكتب (0105) عند الاستبدال/الحذف.
// ---------------------------------------------------------------------------

const LESSON_COLS =
  'id, teacher_id, course_id, title, lesson_kind, external_url, body, duration_label, is_published, sort_order, created_at, updated_at'

export async function fetchMyLessons(
  teacherId: string,
): Promise<TeacherProfileLessonRow[]> {
  const { data, error } = await db()
    .from('teacher_profile_lessons')
    .select(LESSON_COLS)
    .eq('teacher_id', teacherId)
    .order('course_id', { ascending: true })
    .order('sort_order', { ascending: true })
    .order('created_at', { ascending: true })
  if (error) throw error
  return (data ?? []) as TeacherProfileLessonRow[]
}

export async function createLesson(
  teacherId: string,
  input: LessonInput,
): Promise<void> {
  const { error } = await db().from('teacher_profile_lessons').insert({
    teacher_id: teacherId,
    course_id: input.courseId,
    title: input.title,
    lesson_kind: input.lessonKind,
    external_url: input.lessonKind === 'article' ? null : input.externalUrl,
    body: input.lessonKind === 'article' ? input.body : null,
    duration_label: input.durationLabel,
    is_published: input.isPublished,
    sort_order: input.sortOrder,
  })
  if (error) throw error
}

export async function updateLesson(id: string, input: LessonInput): Promise<void> {
  // ملف PDF درس مرفوع عندنا واستُبدل: نظّف القديم أفضل جهد بعد
  // نجاح التحديث (نفس نمط updateContent/0105).
  const { data: oldRow } = await db()
    .from('teacher_profile_lessons')
    .select('external_url')
    .eq('id', id)
    .maybeSingle()
  const { error } = await db()
    .from('teacher_profile_lessons')
    .update({
      course_id: input.courseId,
      title: input.title,
      lesson_kind: input.lessonKind,
      external_url: input.lessonKind === 'article' ? null : input.externalUrl,
      body: input.lessonKind === 'article' ? input.body : null,
      duration_label: input.durationLabel,
      is_published: input.isPublished,
      sort_order: input.sortOrder,
      updated_at: new Date().toISOString(),
    })
    .eq('id', id)
  if (error) throw error
  const oldUrl = (oldRow as { external_url: string | null } | null)?.external_url ?? null
  const newUrl = input.lessonKind === 'article' ? null : input.externalUrl
  if (oldUrl && oldUrl !== newUrl) await removeUploadedBookFile(oldUrl)
}

export async function deleteLesson(id: string): Promise<void> {
  // ملف PDF الدرس المرفوع عندنا يموت مع درسه (أفضل جهد — 0105).
  const { data: oldRow } = await db()
    .from('teacher_profile_lessons')
    .select('external_url')
    .eq('id', id)
    .maybeSingle()
  const { error } = await db().from('teacher_profile_lessons').delete().eq('id', id)
  if (error) throw error
  const oldUrl = (oldRow as { external_url: string | null } | null)?.external_url ?? null
  if (oldUrl) await removeUploadedBookFile(oldUrl)
}

/** رفع ملف PDF لدرس — نفس عقد uploadBookPdf بمسار الدروس */
export async function uploadLessonPdf(teacherId: string, file: File): Promise<string> {
  const invalid = validateBookPdfFile(file)
  if (invalid) throw new Error(invalid)
  const unique = `${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 10)}`
  const path = `${teacherId}/lessons/${unique}.pdf`
  const supa = db()
  const { error } = await supa.storage
    .from(CONTENT_BUCKET)
    .upload(path, file, { contentType: 'application/pdf', upsert: false, cacheControl: '31536000' })
  if (error) throw new Error(t('profile.errPdfUploadFailed'))
  const { data } = supa.storage.from(CONTENT_BUCKET).getPublicUrl(path)
  return data.publicUrl
}

export async function fetchMyRatings(
  teacherId: string,
): Promise<TeacherProfileRatingRow[]> {
  const { data, error } = await db()
    .from('teacher_profile_ratings')
    .select(RATING_COLS)
    .eq('teacher_id', teacherId)
    .order('created_at', { ascending: false })
  if (error) throw error
  return (data ?? []) as TeacherProfileRatingRow[]
}

/** إخفاء/إظهار تقييم عبر الـ RPC — لا حذف ولا تعديل نص بالتصميم */
export async function setRatingHidden(
  ratingId: string,
  hidden: boolean,
): Promise<void> {
  const { error } = await db().rpc('set_teacher_rating_hidden', {
    p_rating_id: ratingId,
    p_hidden: hidden,
  })
  if (error) throw error
}

// ---------------------------------------------------------------------------
// بطاقة التقييم في البوابات — إرسال وقراءة تقييمي الحالي
// ---------------------------------------------------------------------------

export interface MyRating {
  stars: number
  comment: string | null
}

export function parseMyRating(data: unknown): MyRating | null {
  const r = asRecord(data)
  if (!r || typeof r.stars !== 'number') return null
  return { stars: r.stars, comment: asString(r.comment) }
}

export async function fetchMyGuardianRating(
  rawToken: string,
  studentId: string,
): Promise<MyRating | null> {
  const { data, error } = await db().rpc('my_teacher_rating_guardian', {
    p_token: rawToken,
    p_student_id: studentId,
  })
  if (error) {
    if (isMissingRpcFunction(error)) return null
    throw error
  }
  return parseMyRating(data)
}

export async function submitGuardianRating(
  rawToken: string,
  studentId: string,
  stars: number,
  comment: string | null,
): Promise<void> {
  const { error } = await db().rpc('submit_teacher_rating_guardian', {
    p_token: rawToken,
    p_student_id: studentId,
    p_stars: stars,
    p_comment: comment ?? undefined,
  })
  if (error) throw error
}

export async function fetchMyStudentRating(
  rawToken: string,
): Promise<MyRating | null> {
  const { data, error } = await db().rpc('my_teacher_rating_student', {
    p_token: rawToken,
  })
  if (error) {
    if (isMissingRpcFunction(error)) return null
    throw error
  }
  return parseMyRating(data)
}

export async function submitStudentRating(
  rawToken: string,
  stars: number,
  comment: string | null,
): Promise<void> {
  const { error } = await db().rpc('submit_teacher_rating_student', {
    p_token: rawToken,
    p_stars: stars,
    p_comment: comment ?? undefined,
  })
  if (error) throw error
}

/** رسالة مهذبة من خطأ إرسال تقييم — بلا أي تفاصيل داخلية أبداً */
export function ratingErrorMessage(error: unknown): string {
  void error
  return t('profile.rateErrGeneric')
}
