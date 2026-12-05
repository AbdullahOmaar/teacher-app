import { useMemo, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { useQueryClient } from '@tanstack/react-query'
import { GraduationCap } from 'lucide-react'
import { PullToRefresh } from '../../../components/ui/PullToRefresh'
import { invalidatePrefixes } from '../../../lib/invalidate'
import { LoadingState, NoTeacherProfile } from '../../../components/ui/states'
import { useToast } from '../../../components/ui/toast'
import { t } from '../../../i18n'
import { copyText } from '../../../lib/clipboard'
import { daysLabel } from '../../../lib/format'
import { SettingsSubPage } from '../SettingsSubPage'
import { useManagedCentre } from '../useManagedCentre'
import { AccountIdCard } from '../AccountIdCard'
import { AdvancedSettingsLink } from '../DeleteAccountEntry'
import { useActiveEnrollmentCounts, useGroups } from '../../groups/hooks'
import { useEnrollments, useStudents, useStudentsCount } from '../../students/hooks'
import { useScheduleSessions } from '../../schedule/hooks'
import { todayStr } from '../../schedule/api'
import { buildPublicProfileUrl } from '../../profile/api'
import { useMyContent, useMyProfile, useMyRatings } from '../../profile/hooks'
import { useHeaderImageUpload } from '../../profile/useProfileImageUpload'
import { ContentManager } from '../../profile/ProfileContentPage'
import {
  ProfileEditSheet,
  type ProfileEditFocus,
} from '../../profile/ProfileEditSheet'
import { PostsManager } from '../../profile/ProfilePostsPage'
import {
  ProfileAboutTab,
  ProfileCoursesTab,
  ProfileEditButton,
  ProfileGroupsTab,
  ProfileHeader,
  ProfileReviewsTab,
  ProfileShareButton,
  ProfileTabsNav,
  type ProfileCourseItem,
  type ProfileGroupItem,
  type ProfileRatingItem,
  type ProfileTabId,
} from '../../profile/ProfileView'
import { useEffectiveEntitlements } from '../../platform-admin/hooks'

function addDaysStr(date: string, days: number): string {
  const d = new Date(`${date}T00:00:00`)
  d.setDate(d.getDate() + days)
  return d.toISOString().slice(0, 10)
}

/**
 * صفحة «ملف المدرس» الشخصية (3A-953 — نمط فيسبوك، قرار مالك 2026-11-28):
 * غلاف + أفاتار دائري متمركز بإطار أبيض + الاسم وشارة الباقة و@handle
 * وسطر المادة وسطر الأرقام + زرّا تعديل/مشاركة + تبويبات نبذة/
 * مجموعات/كورسات/مراجعات. تبويب «نبذة» سكرول واحد: النبذة و«لمحة
 * سريعة» ثم المنشورات والمحتوى تحتها (نمط فيسبوك — أمر مالك
 * 2026-11-29). بيانات موجودة فقط: المادة = العنوان التعريفي
 * (headline)، والمدينة بلا مصدر في 0074 فصُفّها يُحذف لا يُخترع،
 * وسنة الانضمام من created_at.
 *
 * التعديل في المكان (أمر مالك 2026-11-29): زر كاميرا على الغلاف
 * وشارة كاميرا على الأفاتار وزر «تعديل الملف الشخصي» في الترويسة
 * — كلها تفتح شيت تعديل واحداً فيه كل الأقسام،
 * والمنشورات والمحتوى يُداران من سكرول «نبذة» نفسه (PostsManager/
 * ContentManager — نفس مكوّنات صفحات الإدارة). لا سلسلة صفحات.
 *
 * مكوّنات العرض مشتركة مع الصفحة العامة /t/:handle (ProfileView) —
 * تصميم واحد بسياقين (توحيد 2026-11-29): هنا بيانات المالك الكاملة
 * وأفعال التعديل في المكان، وهناك بيانات الـRPC العامة وأفعال الحجز.
 */
export function ProfilePage() {
  const { teacher, managedCentre, managedCentreId, isOwnerWorkspace } = useManagedCentre()
  const toast = useToast()
  const navigate = useNavigate()
  const qc = useQueryClient()
  const [tab, setTab] = useState<ProfileTabId>('about')
  const [editFocus, setEditFocus] = useState<ProfileEditFocus>(null)
  const [editOpen, setEditOpen] = useState(false)

  const profileQ = useMyProfile(managedCentreId, true)
  const ratingsQ = useMyRatings(managedCentreId, true)
  const contentQ = useMyContent(managedCentreId, true)
  const groupsQ = useGroups(managedCentreId)
  const countsQ = useActiveEnrollmentCounts(managedCentreId)
  const enrollmentsQ = useEnrollments(managedCentreId)
  const studentsCountQ = useStudentsCount(managedCentreId)
  const studentsQ = useStudents(managedCentreId)
  const entQ = useEffectiveEntitlements(managedCentreId, isOwnerWorkspace)
  const today = todayStr()
  const sessionsQ = useScheduleSessions(managedCentreId, today, addDaysStr(today, 30), tab === 'groups')

  // الحصة الجاية لكل مجموعة — أقرب حصة في الثلاثين يوماً القادمة
  // (قبل أي return مبكر: الهوكات لا تُستدعى شرطياً)
  const nextSessionByGroup = useMemo(() => {
    const map = new Map<string, { date: string; time: string }>()
    for (const s of sessionsQ.data ?? []) {
      if (!map.has(s.group_id)) map.set(s.group_id, { date: s.session_date, time: s.start_time })
    }
    return map
  }, [sessionsQ.data])

  // أول ٣ طلاب نشطين لكل مجموعة لكومة أفاتار البطاقة (المالك فقط)
  const avatarNamesByGroup = useMemo(() => {
    const map = new Map<string, string[]>()
    const studentsById = new Map((studentsQ.data ?? []).map((s) => [s.id, s]))
    for (const e of enrollmentsQ.data ?? []) {
      const student = studentsById.get(e.student_id)
      if (!student || student.paused) continue
      const names = map.get(e.group_id) ?? []
      if (names.length < 3 && !names.includes(student.name)) {
        names.push(student.name)
        map.set(e.group_id, names)
      }
    }
    return map
  }, [enrollmentsQ.data, studentsQ.data])

  // ضغط صورة/غلاف الترويسة = رفع ملف جديد + حفظ تلقائي فور نجاح الرفع.
  // غلاف بلا صفحة محفوظة بعد يفتح ورقة التعديل مركّزة على الغلاف (إنشاء
  // الصفحة يبقى فعل حفظ النموذج كما هو — لا صف يُنشأ من ضغطة ترويسة).
  // (قبل أي return مبكر: الهوكات لا تُستدعى شرطياً)
  const headerUpload = useHeaderImageUpload({
    teacherId: managedCentreId,
    savedProfile: profileQ.data
      ? {
          slug: profileQ.data.slug,
          headline: profileQ.data.headline,
          bio: profileQ.data.bio,
          isPublic: profileQ.data.is_public,
        }
      : null,
    avatarUrl: managedCentre?.avatar_url ?? null,
    coverUrl: profileQ.data?.cover_image_url ?? null,
    onSuccess: () => toast(t('profile.savedToast')),
    onError: (message) => toast(message),
    onCoverNeedsSheet: () => {
      setEditFocus('cover')
      setEditOpen(true)
    },
  })

  if (teacher.status === 'loading') return <LoadingState />
  if (teacher.status !== 'ready') return <LoadingState label={t('settings.preparing')} />

  const centre = managedCentre
  const profile = profileQ.data ?? null
  const handle = centre?.handle ?? profile?.slug ?? null
  const headline = profile?.headline?.trim() || null
  const bio = profile?.bio?.trim() || null

  const visibleRatings = (ratingsQ.data ?? []).filter((r) => !r.is_hidden)
  const ratingsAverage =
    visibleRatings.length > 0
      ? visibleRatings.reduce((sum, r) => sum + r.stars, 0) / visibleRatings.length
      : null

  const handleShare = async () => {
    if (!handle) {
      toast(t('profile.myShareUnavailable'))
      return
    }
    const url = buildPublicProfileUrl(window.location.origin, handle)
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

  if (!centre) {
    return (
      <SettingsSubPage title={t('settings.sectionProfile')} icon={GraduationCap}>
        <NoTeacherProfile />
      </SettingsSubPage>
    )
  }

  const openEdit = (focus: ProfileEditFocus) => {
    setEditFocus(focus)
    setEditOpen(true)
  }

  const studentsCount = studentsCountQ.data ?? null
  const numbersParts: string[] = []
  if (studentsCount !== null) numbersParts.push(t('profile.myStudentsLine', { count: studentsCount }))
  if (ratingsAverage !== null) {
    numbersParts.push(
      t('profile.myRatingLine', {
        average: ratingsAverage.toFixed(1),
        count: visibleRatings.length,
      }),
    )
  }

  const joinedYear =
    profile?.created_at || centre.created_at
      ? new Date(profile?.created_at ?? centre.created_at).getFullYear()
      : null

  const groupItems: ProfileGroupItem[] = (groupsQ.data ?? []).map((g) => ({
    id: g.id,
    name: g.name,
    daysText: g.days && g.days.length > 0 ? daysLabel(g.days) : null,
    studentCount: countsQ.data?.get(g.id) ?? 0,
    avatarNames: avatarNamesByGroup.get(g.id) ?? [],
    next: nextSessionByGroup.get(g.id) ?? null,
  }))

  const courseItems: ProfileCourseItem[] = (contentQ.data ?? [])
    .filter((item) => item.kind === 'course')
    .map((item) => ({
      id: item.id,
      title: item.title,
      description: item.description,
      externalUrl: item.external_url ?? '',
      isDraft: !item.is_published,
    }))

  const ratingItems: ProfileRatingItem[] = visibleRatings.map((r) => {
    const name = studentsQ.data?.find((s) => s.id === r.student_id)?.name ?? '—'
    return {
      id: r.id,
      stars: r.stars,
      comment: r.comment,
      reviewerName: name,
      reviewerLabel:
        r.reviewer_kind === 'guardian'
          ? t('profile.fromGuardian', { name })
          : t('profile.fromStudent', { name }),
      createdAt: r.created_at,
    }
  })

  return (
    // السحب للتحديث (إصلاح عيب مالك 2026-12-03): مسار النجاح هنا لا
    // يمر بقشرة SettingsSubPage أصلاً (جذر <div> مباشر) فبقي بلا
    // آلية سحب — الإفلات يعيد جلب قراءات الصفحة نفسها (الملف
    // والمحتوى والتقييمات، المجموعات/الطلاب، الجدول، الاستحقاق).
    // حالة التبويب المحلية لا تُفكَّك بالإبطال فتبقى كما هي.
    <PullToRefresh
      onRefresh={() =>
        invalidatePrefixes(qc, ['profile', 'sg', 'schedule', 'platform-admin', 'current-teacher'])
      }
    >
    <div>
      <ProfileHeader
        coverImageUrl={profile?.cover_image_url ?? null}
        avatarUrl={centre.avatar_url}
        displayName={centre.display_name}
        planSlug={entQ.data?.planSlug ?? null}
        handle={handle}
        headline={headline}
        numbersLine={numbersParts.length > 0 ? numbersParts.join(' · ') : null}
        onEditCover={() => headerUpload.pick('cover')}
        onEditAvatar={() => headerUpload.pick('avatar')}
      >
        <ProfileEditButton onEdit={() => openEdit(null)} />
        <ProfileShareButton onShare={() => void handleShare()} />
      </ProfileHeader>
      {headerUpload.inputs}

      {/* معرّف الحساب — منقول من قسم «حسابي» الملغي (أمر مالك
          2026-11-30): البند الفريد الوحيد فيه، فمكانه سطح الهوية هنا */}
      <AccountIdCard />

      <ProfileTabsNav tab={tab} onChange={setTab} />

      <div className="pt-4">
        {tab === 'about' && (
          <div>
            <ProfileAboutTab
              bio={bio}
              headline={headline}
              centreName={centre.display_name}
              joinedYear={joinedYear}
            />
            {/* المنشورات والمحتوى في نفس سكرول «نبذة» — إدارة في المكان */}
            <h2 className="text-[15px] font-bold mt-6 mb-3">{t('profile.myTabPosts')}</h2>
            <PostsManager teacherId={managedCentreId} />
            <div className="mt-6">
              <ContentManager teacherId={managedCentreId} />
            </div>
          </div>
        )}
        {tab === 'groups' && (
          <ProfileGroupsTab
            groups={groupItems}
            emptyText={t('profile.myEmptyGroups')}
            onOpenGroup={(id) => navigate(`/groups/${id}`)}
            onViewAll={() => navigate('/groups')}
          />
        )}
        {tab === 'courses' && (
          <ProfileCoursesTab courses={courseItems} emptyText={t('profile.myEmptyCourses')} />
        )}
        {tab === 'reviews' && (
          <ProfileReviewsTab ratings={ratingItems} emptyText={t('profile.myEmptyReviews')} />
        )}
      </div>

      {/* إعدادات متقدمة — آخر عنصر في الصفحة (طلب مالك 2026-12-04):
          صفّ هادئ لشاشة فرعية جوّاها منطقة الخطر وحذف الحساب —
          الفعل المدمّر مش مكشوف هنا ولا في فهرس الإعدادات */}
      <AdvancedSettingsLink />

      <ProfileEditSheet
        open={editOpen}
        onClose={() => setEditOpen(false)}
        teacherId={managedCentreId}
        focusField={editFocus}
        initial={{
          displayName: centre.display_name,
          phone: centre.phone,
          avatarUrl: centre.avatar_url,
          handle,
          headline: profile?.headline ?? '',
          bio: profile?.bio ?? '',
          coverUrl: profile?.cover_image_url ?? '',
          isPublic: profile?.is_public ?? false,
        }}
        savedProfile={
          profile
            ? {
                slug: profile.slug,
                headline: profile.headline,
                bio: profile.bio,
                isPublic: profile.is_public,
              }
            : null
        }
      />
    </div>
    </PullToRefresh>
  )
}
