import { useEffect, useState } from 'react'
import { Link, useParams } from 'react-router-dom'
import { useQuery } from '@tanstack/react-query'
import {
  CalendarCheck2,
  GraduationCap,
  Link2Off,
  ListVideo,
} from 'lucide-react'
import { PublicPageShell } from '../../components/PublicPageShell'
import { Button } from '../../components/ui/Button'
import { Card } from '../../components/ui/Card'
import { Sheet } from '../../components/ui/Sheet'
import { SkeletonCards } from '../../components/ui/states'
import { useToast } from '../../components/ui/toast'
import { t } from '../../i18n'
import { copyText } from '../../lib/clipboard'
import { daysLabel } from '../../lib/format'
import { useCurrentTeacher } from '../../hooks/useCurrentTeacher'
import { fetchEnrolPageByProfile } from '../enrol/api'
import {
  buildPublicProfileUrl,
  fetchMyProfile,
  fetchPublicProfile,
  type PublicProfile,
  type PublicProfileArticle,
  type PublicProfileLinkItem,
} from './api'
import { nextSessionFromDays } from './nextSession'
import { firstNameOnly } from './reviewName'
import { ContentMedia } from './ContentMedia'
import { CourseSheet } from './CourseSheet'
import { totalDurationLabel } from './lessons'
import { useHeaderImageUpload } from './useProfileImageUpload'
import { ContentManager } from './ProfileContentPage'
import {
  ProfileEditSheet,
  type ProfileEditFocus,
} from './ProfileEditSheet'
import { PostsManager } from './ProfilePostsPage'
import {
  ProfileAboutTab,
  ProfileCoursesTab,
  ProfileEditButton,
  ProfileGroupsTab,
  ProfileHeader,
  ProfilePostsTab,
  ProfileReviewsTab,
  ProfileShareButton,
  ProfileTabsNav,
  type ProfileCourseItem,
  type ProfileGroupItem,
  type ProfilePostItem,
  type ProfileRatingItem,
  type ProfileTabId,
} from './ProfileView'

/**
 * صفحة المدرّس الشخصية العامة (3A-929 — 0074): ‎/t/:slug‎ بلا جلسة.
 *
 * المصدر الوحيد RPC ‏public_teacher_profile المقيدة — ترجع found=false
 * بنفس الشكل للمجهول والمخفي وغير المستحق فتعرض الصفحة حالة مهذبة
 * واحدة (لا تمييز يتسرب). زر الحجز بارز (صف الأفعال + شريط سفلي ثابت)
 * ويودي لصفحة الحجز بمسار السلاج ‎/book?p=<slug>‎.
 *
 * التصميم موحّد مع صفحة المالك داخل التطبيق (توحيد 2026-11-29 —
 * أمر مالك): نفس مكوّنات ProfileView ونفس التبويبات الأربع (نبذة/
 * مجموعات/كورسات/مراجعات)، وتبويب «نبذة» سكرول واحد فيه النبذة ثم
 * المنشورات. الفرق الوحيد سياق المشاهد:
 * - الزائر: أفعال الحجز/المشاركة، وبيانات الـRPC العامة فقط — بلا شارة
 *   باقة وبلا عدد طلاب وبلا سنة انضمام (لا مصدر عاماً لها فتُحذف).
 * - المالك نفسه (جلسة + سلاجه): التعديل في المكان (كاميرا الغلاف/
 *   الأفاتار + شيت تعديل واحد + إدارة المنشورات/المحتوى في سكرول
 *   «نبذة») بدل أفعال الحجز — بلا أي سلسلة صفحات.
 * الكورسات (0074) في تبويبها الخاص، والمقالات/قوائم التشغيل/الكتب
 * بقيت قابلة للوصول كأقسام في سكرول «نبذة» تحت المنشورات.
 */

function Paragraphs({ text }: { text: string }) {
  return (
    <>
      {text
        .split(/\n{2,}/)
        .map((para) => para.trim())
        .filter(Boolean)
        .map((para, i) => (
          <p key={i} className="type-body whitespace-pre-line mb-3 last:mb-0">
            {para}
          </p>
        ))}
    </>
  )
}

function LinkItemCard({ item }: { item: PublicProfileLinkItem }) {
  const [courseOpen, setCourseOpen] = useState(false)
  // قائمة بدروس منشورة (0113): ملخص + مشغّل كورس زي تبويب
  // الكورسات بالظبط — والكتب دائماً بلا دروس فتبقى كما هي.
  const hasLessons = item.lessons.length > 0
  const total = hasLessons
    ? totalDurationLabel(item.lessons.map((l) => ({ durationLabel: l.durationLabel })))
    : null
  return (
    <Card className="rise-in">
      <div className="type-section mb-1">{item.title}</div>
      {item.description ? (
        <p className="text-muted type-secondary mb-3">{item.description}</p>
      ) : null}
      {hasLessons ? (
        <>
          <p className="text-muted type-secondary mb-3">
            {t('profile.courseLessonsCount', { count: item.lessons.length })}
            {total ? <span dir="ltr">{` · ${total}`}</span> : null}
          </p>
          <Button variant="soft" size="sm" onClick={() => setCourseOpen(true)}>
            {t('profile.courseOpen')}
          </Button>
          <CourseSheet
            open={courseOpen}
            onClose={() => setCourseOpen(false)}
            title={item.title}
            lessons={item.lessons}
          />
        </>
      ) : (
        // بند مالك 2026-12-01 15:31: العنصر بيعرض محتواه نفسه —
        // مشغّل يوتيوب بالمصغّرة، بطاقة PDF بمعاينة، أو معاينة رابط.
        <ContentMedia url={item.externalUrl} title={item.title} />
      )}
    </Card>
  )
}

function ProfileBody({ profile }: { profile: PublicProfile }) {
  const [tab, setTab] = useState<ProfileTabId>('about')
  const [openArticle, setOpenArticle] = useState<PublicProfileArticle | null>(null)
  const [editFocus, setEditFocus] = useState<ProfileEditFocus>(null)
  const [editOpen, setEditOpen] = useState(false)
  const toast = useToast()

  // المالك نفسه؟ جلسة قائمة وإحدى مدارسه/سنتراته المملوكة تحمل هذا
  // السلاج (الاسم = السلاج منذ 0085) — عندها أفعال التعديل في المكان
  // تحل محل أفعال الحجز. فشل القراءة = زائر (لا كسر).
  const teacherRes = useCurrentTeacher()
  const ownTeachers = teacherRes.status === 'ready' ? teacherRes.ownTeachers : []
  const ownerQ = useQuery({
    queryKey: ['public-profile-owner', profile.slug, ownTeachers.map((tRow) => tRow.id).join(',')],
    enabled: ownTeachers.length > 0,
    retry: false,
    queryFn: async () => {
      for (const tRow of ownTeachers) {
        try {
          const mine = await fetchMyProfile(tRow.id)
          if (mine && mine.slug === profile.slug) return { teacher: tRow, profile: mine }
        } catch {
          // قراءة فاشلة لسنتر واحد لا تكسر الباقي
        }
      }
      return null
    },
  })
  const ownerTeacher = ownerQ.data?.teacher ?? null
  const ownerProfile = ownerQ.data?.profile ?? null
  const isOwner = Boolean(ownerTeacher && ownerProfile)

  const openEdit = (focus: ProfileEditFocus) => {
    setEditFocus(focus)
    setEditOpen(true)
  }

  // ضغط صورة/غلاف المالك في الترويسة = رفع ملف جديد + حفظ تلقائي فور
  // نجاح الرفع (بلا فتح الشيت) — الأخطاء رسائل مصممة عبر التوست.
  const headerUpload = useHeaderImageUpload({
    teacherId: ownerTeacher?.id ?? '',
    savedProfile: ownerProfile
      ? {
          slug: ownerProfile.slug,
          headline: ownerProfile.headline,
          bio: ownerProfile.bio,
          isPublic: ownerProfile.is_public,
        }
      : null,
    avatarUrl: profile.avatarUrl,
    coverUrl: profile.coverImageUrl,
    onSuccess: () => toast(t('profile.savedToast')),
    onError: (message) => toast(message),
    // غلاف بلا صف محفوظ بعد: الورقة مركّزة على الغلاف بدل رفعٍ ينجح
    // زيفاً ويُرمى رابطه (نفس نمط صفحة الإعدادات حرفياً)
    onCoverNeedsSheet: () => openEdit('cover'),
  })

  // مجموعات الزائر من مسار الحجز العام نفسه (enrolment_page_by_profile):
  // أسماء + أيام + وقت — معروضة أصلاً لأي زائر يفتح صفحة الحجز، فلا
  // توسيع تعريض. تُجلب فقط عند فتح تبويب المجموعات وعند توفر الحجز.
  const groupsQ = useQuery({
    queryKey: ['public-profile-groups', profile.slug],
    enabled: tab === 'groups' && profile.bookingAvailable,
    retry: false,
    queryFn: async () => {
      try {
        return (await fetchEnrolPageByProfile(profile.slug)).groups
      } catch {
        return []
      }
    },
  })

  const brand = {
    name: profile.brandName ?? profile.displayName,
    logo_url: profile.brandLogoUrl ?? profile.avatarUrl,
    accent: profile.brandAccent,
  }

  const handleShare = async () => {
    const url = buildPublicProfileUrl(window.location.origin, profile.slug)
    try {
      if (typeof navigator !== 'undefined' && 'share' in navigator) {
        await navigator.share({ url })
        return
      }
    } catch {
      // إلغاء المشاركة من نافذة النظام — صمت، بلا نسخ وبلا رسالة
      return
    }
    const ok = await copyText(url)
    toast(ok ? t('profile.myShareCopied') : t('profile.myShareUnavailable'))
  }

  const numbersLine =
    profile.ratingsCount > 0 && profile.ratingsAverage !== null
      ? t('profile.myRatingLine', {
          average: profile.ratingsAverage.toFixed(1),
          count: profile.ratingsCount,
        })
      : null

  const groupItems: ProfileGroupItem[] = (groupsQ.data ?? []).map((g) => ({
    id: g.id,
    name: g.name,
    daysText: g.days.length > 0 ? daysLabel(g.days) : null,
    // العام: لا كومة أفاتار (أسماء الطلاب ليست بيانات عامة) ولا عدد
    // طلاب — مسار الحجز العام لا يكشف أياً منهما فتُحذف من البطاقة
    studentCount: null,
    avatarNames: [],
    next: nextSessionFromDays(g.days, g.start_time),
  }))

  const courseItems: ProfileCourseItem[] = profile.courses.map((item) => ({
    id: item.id,
    title: item.title,
    description: item.description,
    externalUrl: item.externalUrl,
    lessons: item.lessons,
  }))

  const postItems: ProfilePostItem[] = profile.posts.map((p) => ({
    id: p.id,
    title: p.title,
    body: p.body,
    createdAt: p.createdAt,
  }))

  // خصوصية (قرار المالك 2026-12-07): الزائر يرى الاسم الأول بس — أو
  // «طالب»/«ولي أمر» بلا اسم لو الاسم مش متاح. الاسم الكامل مايوصلش
  // للواجهة أصلاً (public_teacher_profile بيرجّع الاسم الأول — 0137)،
  // والقص هنا دفاع تاني لو الحمولة رجعت باسم كامل من نسخة أقدم.
  const ratingItems: ProfileRatingItem[] = profile.ratings.map((r) => {
    const firstName = firstNameOnly(r.studentName)
    return {
      id: r.id,
      stars: r.stars,
      comment: r.comment,
      reviewerName: firstName,
      reviewerLabel:
        r.reviewerKind === 'guardian'
          ? firstName
            ? t('profile.reviewByGuardian', { name: firstName })
            : t('profile.reviewByGuardianAnon')
          : firstName
            ? t('profile.reviewByStudent', { name: firstName })
            : t('profile.reviewByStudentAnon'),
      createdAt: r.createdAt,
    }
  })

  // أقسام محتوى 0074 في سكرول «نبذة» تحت المنشورات: مقالات (بقارئ)
  // ثم قوائم تشغيل ثم كتب — بطاقات روابط خارجية كما كانت. الكورسات
  // خرجت من هنا إلى تبويبها الخاص (أمر مالك 2026-11-29).
  const contentSections = (
    <>
      {profile.articles.length > 0 ? (
        <>
          <h2 className="type-section mt-5 mb-2.5">{t('profile.articlesTitle')}</h2>
          {profile.articles.map((article) => (
            <Card key={article.id} className="rise-in">
              <div className="type-section mb-1">{article.title}</div>
              {article.description ? (
                <p className="text-muted type-secondary mb-3">{article.description}</p>
              ) : null}
              {article.body ? (
                <p className="text-muted type-secondary mb-3 line-clamp-3">{article.body}</p>
              ) : null}
              <button
                type="button"
                onClick={() => setOpenArticle(article)}
                className="text-primary font-semibold text-[14px] cursor-pointer bg-transparent border-0 p-0"
              >
                {t('profile.readMore')}
              </button>
            </Card>
          ))}
        </>
      ) : null}
      {profile.playlists.length > 0 ? (
        <>
          <h2 className="type-section mt-5 mb-2.5 inline-flex items-center gap-1.5">
            <ListVideo size={18} />
            {t('profile.playlistsTitle')}
          </h2>
          {profile.playlists.map((item) => (
            <LinkItemCard key={item.id} item={item} />
          ))}
        </>
      ) : null}
      {profile.books.length > 0 ? (
        <>
          <h2 className="type-section mt-5 mb-2.5">{t('profile.tabBooks')}</h2>
          {profile.books.map((item) => (
            <LinkItemCard key={item.id} item={item} />
          ))}
        </>
      ) : null}
    </>
  )

  return (
    <PublicPageShell
      brand={brand}
      logoAlt={t('profile.pageLogoAlt')}
      fallbackTitle={profile.displayName}
      subtitle={profile.headline}
      FallbackIcon={GraduationCap}
    >
      <div className="rise-in">
        <ProfileHeader
          coverImageUrl={profile.coverImageUrl}
          avatarUrl={profile.avatarUrl}
          displayName={profile.displayName}
          planSlug={isOwner ? profile.planSlug : null}
          handle={profile.slug}
          headline={profile.headline}
          numbersLine={numbersLine}
          onEditCover={isOwner ? () => headerUpload.pick('cover') : undefined}
          onEditAvatar={isOwner ? () => headerUpload.pick('avatar') : undefined}
        >
          {isOwner ? (
            <>
              <ProfileEditButton onEdit={() => openEdit(null)} />
              <ProfileShareButton onShare={() => void handleShare()} />
            </>
          ) : (
            <>
              {profile.bookingAvailable ? (
                <Link to={`/book?p=${encodeURIComponent(profile.slug)}`} className="flex-1">
                  <Button full className="whitespace-nowrap">
                    <CalendarCheck2 size={19} />
                    {t('profile.bookNow')}
                  </Button>
                </Link>
              ) : null}
              <ProfileShareButton onShare={() => void handleShare()} />
            </>
          )}
        </ProfileHeader>
        {isOwner ? headerUpload.inputs : null}
      </div>

      <ProfileTabsNav tab={tab} onChange={setTab} />

      <div className="pt-4">
        {tab === 'about' && (
          <div>
            <ProfileAboutTab
              bio={profile.bio}
              headline={profile.headline}
              centreName={profile.brandName}
              joinedYear={null}
            />
            {/* المنشورات في نفس سكرول «نبذة» — للمالك إدارتها في المكان */}
            <h2 className="type-section mt-6 mb-3">{t('profile.myTabPosts')}</h2>
            {isOwner && ownerTeacher ? (
              <>
                <PostsManager teacherId={ownerTeacher.id} />
                <div className="mt-6">
                  <ContentManager teacherId={ownerTeacher.id} />
                </div>
                {/* المحتوى المنشور كما يراه الزائر بالظبط — تحت أدوات
                    الإدارة (عيب مالك 2026-12-03: المالك كان بيفتح صفحته
                    فلا يلاقي قائمة التشغيل/المقالات/الكتب مرسومة لأن
                    فرع المالك كان بيستبدل أقسام الزائر بالإدارة كلها؛
                    دلوقتي الإدارة فوق والمعاينة المنشورة تحتها) */}
                {contentSections}
              </>
            ) : (
              <ProfilePostsTab
                posts={postItems}
                teacherName={profile.displayName}
                teacherAvatarUrl={profile.avatarUrl}
                emptyText={t('profile.emptyPosts')}
                extraSections={contentSections}
              />
            )}
          </div>
        )}
        {tab === 'groups' && (
          <ProfileGroupsTab
            groups={groupItems}
            emptyText={t('profile.publicGroupsNote')}
          />
        )}
        {tab === 'courses' && (
          <ProfileCoursesTab courses={courseItems} emptyText={t('profile.emptyCourses')} />
        )}
        {tab === 'reviews' && (
          <ProfileReviewsTab
            ratings={ratingItems}
            emptyText={t('profile.emptyRatings')}
            averageOverride={profile.ratingsAverage}
            countOverride={profile.ratingsCount}
          />
        )}
      </div>

      {/* شريط حجز سفلي ثابت للزائر — بروز دائم لزر الحجز */}
      {!isOwner && profile.bookingAvailable ? (
        <div className="fixed bottom-0 inset-x-0 z-20 bg-card/95 backdrop-blur border-t border-border">
          <div className="mx-auto max-w-[640px] px-4 py-2.5">
            <Link to={`/book?p=${encodeURIComponent(profile.slug)}`} className="block">
              <Button full>
                <CalendarCheck2 size={19} />
                {t('profile.bookNow')}
              </Button>
            </Link>
          </div>
        </div>
      ) : null}
      {!isOwner && profile.bookingAvailable ? <div className="h-16" /> : null}

      {/* شيت التعديل الموحّد للمالك — كل الأقسام على بُعد لمسة واحدة */}
      {isOwner && ownerTeacher && ownerProfile ? (
        <ProfileEditSheet
          open={editOpen}
          onClose={() => setEditOpen(false)}
          teacherId={ownerTeacher.id}
          focusField={editFocus}
          initial={{
            displayName: ownerTeacher.display_name,
            phone: ownerTeacher.phone,
            avatarUrl: ownerTeacher.avatar_url,
            handle: ownerTeacher.handle ?? ownerProfile.slug,
            headline: ownerProfile.headline ?? '',
            bio: ownerProfile.bio ?? '',
            coverUrl: ownerProfile.cover_image_url ?? '',
            isPublic: ownerProfile.is_public,
          }}
          savedProfile={{
            slug: ownerProfile.slug,
            headline: ownerProfile.headline,
            bio: ownerProfile.bio,
            isPublic: ownerProfile.is_public,
          }}
        />
      ) : null}

      {/* قارئ المقال */}
      <Sheet
        open={openArticle !== null}
        title={openArticle?.title}
        onClose={() => setOpenArticle(null)}
      >
        {openArticle ? <Paragraphs text={openArticle.body} /> : null}
      </Sheet>
    </PublicPageShell>
  )
}

export function PublicProfilePage() {
  const { slug = '' } = useParams()

  const pageQ = useQuery({
    queryKey: ['public-profile', slug],
    enabled: Boolean(slug),
    queryFn: () => fetchPublicProfile(slug),
    retry: false,
  })

  const profile = pageQ.data?.found ? pageQ.data : null

  // أساسيات المشاركة/SEO: عنوان ووصف من بيانات الصفحة نفسها
  useEffect(() => {
    if (!profile) return
    const prevTitle = document.title
    document.title = profile.headline
      ? `${profile.displayName} — ${profile.headline}`
      : profile.displayName
    const setMeta = (property: string, content: string) => {
      let el = document.querySelector<HTMLMetaElement>(
        `meta[property="${property}"]`,
      )
      if (!el) {
        el = document.createElement('meta')
        el.setAttribute('property', property)
        document.head.appendChild(el)
      }
      el.setAttribute('content', content)
    }
    setMeta('og:title', profile.displayName)
    if (profile.bio) setMeta('og:description', profile.bio.slice(0, 200))
    if (profile.coverImageUrl) setMeta('og:image', profile.coverImageUrl)
    return () => {
      document.title = prevTitle
    }
  }, [profile])

  if (pageQ.isPending) {
    return (
      <PublicPageShell
        logoAlt={t('profile.pageLogoAlt')}
        fallbackTitle={t('profile.pageNotFoundTitle')}
        FallbackIcon={GraduationCap}
      >
        <SkeletonCards />
      </PublicPageShell>
    )
  }

  if (!profile) {
    return (
      <PublicPageShell
        logoAlt={t('profile.pageLogoAlt')}
        fallbackTitle={t('profile.pageNotFoundTitle')}
        FallbackIcon={GraduationCap}
      >
        <Card className="text-center py-8 rise-in">
          <div className="mx-auto mb-3 w-14 h-14 rounded-full bg-soft text-primary flex items-center justify-center">
            <Link2Off size={28} />
          </div>
          <div className="type-section mb-1">{t('profile.pageNotFoundTitle')}</div>
          <p className="text-muted type-secondary mb-0">
            {t('profile.pageNotFoundHint')}
          </p>
        </Card>
      </PublicPageShell>
    )
  }

  return <ProfileBody profile={profile} />
}
