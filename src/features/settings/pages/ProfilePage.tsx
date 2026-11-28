import { useMemo, useState, type FormEvent } from 'react'
import { useNavigate } from 'react-router-dom'
import {
  BookOpen,
  Building2,
  CalendarDays,
  GraduationCap,
  ImagePlus,
  Pencil,
  Share2,
} from 'lucide-react'
import { Avatar } from '../../../components/ui/Avatar'
import { Button } from '../../../components/ui/Button'
import { Card } from '../../../components/ui/Card'
import { LoadingState, NoTeacherProfile } from '../../../components/ui/states'
import { useToast } from '../../../components/ui/toast'
import { useUpdateOwnProfile } from '../../auth/hooks'
import { t } from '../../../i18n'
import { copyText } from '../../../lib/clipboard'
import { formatDateTimeAr } from '../../../lib/format'
import { SettingsSubPage } from '../SettingsSubPage'
import { ProfileSection } from '../sections/ProfileSection'
import { useManagedCentre } from '../useManagedCentre'
import { useActiveEnrollmentCounts, useGroups } from '../../groups/hooks'
import { useStudents, useStudentsCount } from '../../students/hooks'
import { useScheduleSessions } from '../../schedule/hooks'
import { todayStr } from '../../schedule/api'
import {
  buildPublicProfileUrl,
} from '../../profile/api'
import type { TeacherProfilePostRow, TeacherProfileRatingRow } from '../../../types/database'
import { useMyPosts, useMyProfile, useMyRatings } from '../../profile/hooks'
import { StarsRow } from '../../profile/Stars'
import { useEffectiveEntitlements } from '../../platform-admin/hooks'
import type { GroupRow, StudentRow } from '../../../types/database'

type ProfileTab = 'about' | 'groups' | 'posts' | 'reviews'

/** لوحة ألوان شرائط بطاقات المجموعات — لون حتمي من معرّف المجموعة */
const GROUP_STRIPS = ['#4f46e5', '#0891b2', '#059669', '#d97706', '#dc2626', '#7c3aed']

function stripColor(id: string): string {
  let h = 0
  for (let i = 0; i < id.length; i++) h = (h * 31 + id.charCodeAt(i)) >>> 0
  return GROUP_STRIPS[h % GROUP_STRIPS.length]
}

function addDaysStr(date: string, days: number): string {
  const d = new Date(`${date}T00:00:00`)
  d.setDate(d.getDate() + days)
  return d.toISOString().slice(0, 10)
}

/** شارة نوع الباقة بجانب الاسم — ذهبية «برو» / رمادية «مجاني» / «سنتر» */
function PlanBadge({ planSlug }: { planSlug: string | null | undefined }) {
  if (!planSlug) return null
  if (planSlug === 'pro') {
    return (
      <span className="shrink-0 text-[13px] font-extrabold bg-warn/15 text-warn-text rounded-full px-2.5 py-0.5">
        {t('profile.myPlanPro')}
      </span>
    )
  }
  if (planSlug === 'center') {
    return (
      <span className="shrink-0 text-[13px] font-extrabold bg-primary/10 text-primary rounded-full px-2.5 py-0.5">
        {t('profile.myPlanCenter')}
      </span>
    )
  }
  return (
    <span className="shrink-0 text-[13px] font-extrabold bg-soft text-muted rounded-full px-2.5 py-0.5">
      {t('profile.myPlanFree')}
    </span>
  )
}

/**
 * صفحة «ملف المدرس» الشخصية (3A-953 — نمط فيسبوك، قرار مالك 2026-11-28):
 * غلاف + أفاتار دائري متمركز بإطار أبيض + الاسم وشارة الباقة و@handle
 * وسطر المادة وسطر الأرقام + زرّا تعديل/مشاركة + تبويبات نبذة/المجموعات/
 * المنشورات/المراجعات. العرض هو الافتراضي؛ التعديل من الداخل بزر
 * «تعديل الملف الشخصي» (نموذج الاسم/الموبايل/الصورة + رابط إدارة
 * محتوى الصفحة للغلاف/النبذة/المنشورات). بيانات موجودة فقط: المادة =
 * العنوان التعريفي (headline)، والمدينة بلا مصدر في 0074 فصُفّها
 * يُحذف لا يُخترع، وسنة الانضمام من created_at.
 */
export function ProfilePage() {
  const { teacher, managedCentre, managedCentreId, isOwnerWorkspace } = useManagedCentre()
  const updateProfile = useUpdateOwnProfile(managedCentreId)
  const toast = useToast()
  const navigate = useNavigate()
  const [profileName, setProfileName] = useState<string | null>(null)
  const [profilePhone, setProfilePhone] = useState<string | null>(null)
  const [profileAvatar, setProfileAvatar] = useState<string | null>(null)
  const [profileMsg, setProfileMsg] = useState<string | null>(null)
  const [editing, setEditing] = useState(false)
  const [tab, setTab] = useState<ProfileTab>('about')

  const profileQ = useMyProfile(managedCentreId, true)
  const ratingsQ = useMyRatings(managedCentreId, true)
  const groupsQ = useGroups(managedCentreId)
  const countsQ = useActiveEnrollmentCounts(managedCentreId)
  const studentsCountQ = useStudentsCount(managedCentreId)
  const studentsQ = useStudents(managedCentreId)
  const postsQ = useMyPosts(managedCentreId, true)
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
  const publishedPosts = (postsQ.data ?? []).filter((p) => p.is_published)

  const handleProfileSave = (e: FormEvent) => {
    e.preventDefault()
    if (!centre) return
    setProfileMsg(null)
    // النموذج noValidate (3A-911): الفحص هنا بالعربية وبنفس رسالة سطر الحالة
    if (!(profileName ?? centre.display_name).trim()) {
      setProfileMsg(t('settings.teacherNameRequired'))
      return
    }
    updateProfile.mutate(
      {
        display_name: (profileName ?? centre.display_name).trim(),
        phone: (profilePhone ?? centre.phone ?? '').trim() || null,
        avatar_url: (profileAvatar ?? centre.avatar_url ?? '').trim() || null,
      },
      {
        onSuccess: () => setProfileMsg(t('settings.profileSaved')),
        onError: (err) =>
          setProfileMsg(err instanceof Error ? err.message : t('settings.profileSaveFailed')),
      },
    )
  }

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

  // ---- وضع التعديل: نموذج البيانات نفسه + رابط إدارة محتوى الصفحة ----
  if (editing && centre) {
    return (
      <SettingsSubPage title={t('settings.sectionProfile')} icon={GraduationCap}>
        <ProfileSection
          managedCentre={centre}
          profileMsg={profileMsg}
          profileName={profileName}
          profilePhone={profilePhone}
          profileAvatar={profileAvatar}
          setProfileName={setProfileName}
          setProfilePhone={setProfilePhone}
          setProfileAvatar={setProfileAvatar}
          handleProfileSave={handleProfileSave}
          updateProfile={updateProfile}
        />
        <div className="mt-4 pt-4 border-t border-border">
          <Button full variant="soft" onClick={() => navigate('/profile-page')}>
            {t('profile.myEditContentLink')}
          </Button>
        </div>
        <div className="mt-3">
          <Button full variant="ghost" onClick={() => setEditing(false)}>
            {t('settings.cancel')}
          </Button>
        </div>
      </SettingsSubPage>
    )
  }

  if (!centre) {
    return (
      <SettingsSubPage title={t('settings.sectionProfile')} icon={GraduationCap}>
        <NoTeacherProfile />
      </SettingsSubPage>
    )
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

  const tabs: { id: ProfileTab; label: string }[] = [
    { id: 'about', label: t('profile.myTabAbout') },
    { id: 'groups', label: t('profile.myTabGroups') },
    { id: 'posts', label: t('profile.myTabPosts') },
    { id: 'reviews', label: t('profile.myTabReviews') },
  ]

  return (
    <div>
      {/* الغلاف — صورة الغلاف الحقيقية أو تدرّج مصمّم بديلاً (بلا عمود جديد) */}
      {profile?.cover_image_url ? (
        <img
          src={profile.cover_image_url}
          alt={t('profile.coverLabel')}
          className="w-full h-44 object-cover rounded-2xl"
        />
      ) : (
        <div
          aria-hidden="true"
          className="w-full h-44 rounded-2xl bg-gradient-to-b from-primary/70 via-primary/40 to-soft"
        />
      )}

      {/* الأفاتار متمركز متداخل مع أسفل الغلاف، بإطار أبيض */}
      <div className="-mt-12 flex justify-center">
        {centre.avatar_url ? (
          <img
            src={centre.avatar_url}
            alt=""
            className="w-24 h-24 rounded-full object-cover border-4 border-white bg-card"
          />
        ) : (
          <span className="w-24 h-24 rounded-full border-4 border-white overflow-hidden flex items-center justify-center bg-card">
            <Avatar name={centre.display_name} size={88} />
          </span>
        )}
      </div>

      {/* الاسم + شارة الباقة، ثم @handle، ثم سطر المادة، ثم سطر الأرقام */}
      <div className="mt-2 flex items-center justify-center gap-2 px-2">
        <h1 className="text-[22px] font-bold text-center m-0">{centre.display_name}</h1>
        <PlanBadge planSlug={entQ.data?.planSlug ?? null} />
      </div>
      {handle && (
        <p className="text-muted text-center text-[14px] mt-1 mb-0" dir="ltr">
          @{handle}
        </p>
      )}
      {headline && <p className="text-muted text-center text-[14.5px] mt-1 mb-0">{headline}</p>}
      {numbersParts.length > 0 && (
        <p className="text-center text-[14px] font-semibold mt-1 mb-0">{numbersParts.join(' · ')}</p>
      )}

      {/* زرّان جنباً إلى جنب: تعديل (أزرق مملوء) + مشاركة (رمادي) */}
      <div className="flex gap-2 mt-4">
        <Button full onClick={() => setEditing(true)}>
          <Pencil size={18} />
          {t('profile.myEditProfile')}
        </Button>
        <Button full variant="soft" onClick={() => void handleShare()}>
          <Share2 size={18} />
          {t('profile.myShare')}
        </Button>
      </div>

      {/* التبويبات مباشرة تحت الزرّين */}
      <div className="flex mt-5 border-b border-border" role="tablist">
        {tabs.map((tb) => (
          <button
            key={tb.id}
            type="button"
            role="tab"
            aria-selected={tab === tb.id}
            onClick={() => setTab(tb.id)}
            className={`flex-1 py-2.5 bg-transparent border-0 border-b-2 cursor-pointer font-semibold text-[14.5px] ${
              tab === tb.id ? 'text-primary border-primary' : 'text-muted border-transparent'
            }`}
          >
            {tb.label}
          </button>
        ))}
      </div>

      <div className="pt-4">
        {tab === 'about' && (
          <AboutTab
            bio={bio}
            headline={headline}
            centreName={centre.display_name}
            joinedYear={joinedYear}
          />
        )}
        {tab === 'groups' && (
          <GroupsTab
            groups={groupsQ.data ?? []}
            counts={countsQ.data ?? new Map()}
            nextSessionByGroup={nextSessionByGroup}
            onOpenGroup={(id) => navigate(`/groups/${id}`)}
            onViewAll={() => navigate('/groups')}
          />
        )}
        {tab === 'posts' && (
          <PostsTab
            posts={publishedPosts}
            teacherName={centre.display_name}
            teacherAvatarUrl={centre.avatar_url}
            onCompose={() => navigate('/profile-page/posts')}
            onShare={() => void handleShare()}
          />
        )}
        {tab === 'reviews' && (
          <ReviewsTab ratings={visibleRatings} students={studentsQ.data ?? []} />
        )}
      </div>
    </div>
  )
}

/** تبويب «نبذة»: النبذة + «لمحة سريعة» — صفوف بأيقونات للحقول الموجودة فقط */
function AboutTab({
  bio,
  headline,
  centreName,
  joinedYear,
}: {
  bio: string | null
  headline: string | null
  centreName: string
  joinedYear: number | null
}) {
  const rows: { icon: typeof BookOpen; label: string; value: string }[] = []
  if (headline) rows.push({ icon: BookOpen, label: t('profile.mySubject'), value: headline })
  rows.push({ icon: Building2, label: t('profile.myCentre'), value: centreName })
  // المدينة: بلا مصدر في مخطط 0074 — الصف يُحذف لا يُخترع
  if (joinedYear !== null) {
    rows.push({ icon: CalendarDays, label: t('profile.myJoinedYear'), value: String(joinedYear) })
  }
  return (
    <div>
      <p className="mt-0 mb-4 whitespace-pre-wrap text-[15px] leading-relaxed">
        {bio ?? t('profile.emptyAbout')}
      </p>
      <h2 className="text-[15px] font-bold mt-0 mb-2">{t('profile.myAtAGlance')}</h2>
      <Card className="p-0 overflow-hidden">
        {rows.map((row, i) => {
          const Icon = row.icon
          return (
            <div
              key={row.label}
              className={`flex items-center gap-3 px-4 py-3 ${
                i < rows.length - 1 ? 'border-b border-border' : ''
              }`}
            >
              <Icon size={20} className="text-muted shrink-0" />
              <span className="text-muted text-[14px] shrink-0">{row.label}</span>
              <span className="flex-1 text-end font-semibold text-[14.5px]">{row.value}</span>
            </div>
          )
        })}
      </Card>
    </div>
  )
}

/** تبويب «المجموعات»: شبكة عمودين — بطاقة لكل مجموعة بشريط ملوّن + العدد + الحصة الجاية */
function GroupsTab({
  groups,
  counts,
  nextSessionByGroup,
  onOpenGroup,
  onViewAll,
}: {
  groups: GroupRow[]
  counts: Map<string, number>
  nextSessionByGroup: Map<string, { date: string; time: string }>
  onOpenGroup: (id: string) => void
  onViewAll: () => void
}) {
  return (
    <div>
      <div className="flex items-center justify-between mb-3">
        <h2 className="text-[15px] font-bold m-0">{t('profile.myGroupsTitle', { count: groups.length })}</h2>
        <Button variant="ghost" size="sm" onClick={onViewAll}>
          {t('profile.myViewAll')}
        </Button>
      </div>
      {groups.length === 0 ? (
        <Card className="text-center py-6">
          <p className="text-muted type-secondary mb-0">{t('profile.myEmptyGroups')}</p>
        </Card>
      ) : (
        <div className="grid grid-cols-2 gap-3">
          {groups.map((g) => {
            const next = nextSessionByGroup.get(g.id)
            return (
              <button
                key={g.id}
                type="button"
                onClick={() => onOpenGroup(g.id)}
                className="text-start bg-card border border-border rounded-2xl overflow-hidden shadow-card cursor-pointer p-0"
              >
                <div className="h-10" style={{ backgroundColor: stripColor(g.id) }} aria-hidden="true" />
                <div className="p-3">
                  <p className="font-bold text-[14.5px] m-0 mb-1">{g.name}</p>
                  <p className="text-muted text-[13px] m-0">
                    {t('profile.myGroupStudents', { count: counts.get(g.id) ?? 0 })}
                  </p>
                  {next && (
                    <span className="inline-block mt-2 text-[12px] font-bold bg-soft text-primary rounded-full px-2 py-0.5">
                      {t('profile.myNextSession', {
                        date: formatDateTimeAr(`${next.date}T${next.time}:00`),
                      })}
                    </span>
                  )}
                </div>
              </button>
            )
          })}
        </div>
      )}
    </div>
  )
}

/** تبويب «المنشورات»: بطاقة إنشاء + بطاقات منشورات (المنشورة فقط) */
function PostsTab({
  posts,
  teacherName,
  teacherAvatarUrl,
  onCompose,
  onShare,
}: {
  posts: TeacherProfilePostRow[]
  teacherName: string
  teacherAvatarUrl: string | null
  onCompose: () => void
  onShare: () => void
}) {
  return (
    <div>
      <button
        type="button"
        onClick={onCompose}
        className="w-full flex items-center gap-3 bg-card border border-border rounded-2xl shadow-card p-3 mb-3 cursor-pointer text-start"
      >
        {teacherAvatarUrl ? (
          <img src={teacherAvatarUrl} alt="" className="w-10 h-10 rounded-full object-cover shrink-0" />
        ) : (
          <Avatar name={teacherName} size={40} />
        )}
        <span className="flex-1 text-muted text-[14.5px]">{t('profile.myComposerHint')}</span>
        <ImagePlus size={20} className="text-muted shrink-0" />
      </button>
      {posts.length === 0 ? (
        <Card className="text-center py-6">
          <p className="text-muted type-secondary mb-0">{t('profile.myEmptyPosts')}</p>
        </Card>
      ) : (
        posts.map((post) => (
          <Card key={post.id} className="mb-3">
            <div className="flex items-center gap-2 mb-2">
              {teacherAvatarUrl ? (
                <img
                  src={teacherAvatarUrl}
                  alt=""
                  className="w-10 h-10 rounded-full object-cover shrink-0"
                />
              ) : (
                <Avatar name={teacherName} size={40} />
              )}
              <span className="flex-1 min-w-0">
                <span className="block font-bold text-[14.5px] truncate">{teacherName}</span>
                <span className="block text-muted text-[12.5px]">
                  {formatDateTimeAr(post.created_at)}
                </span>
              </span>
            </div>
            {post.title && <p className="font-bold text-[15px] mt-0 mb-1">{post.title}</p>}
            <p className="text-[14.5px] leading-relaxed whitespace-pre-wrap mt-0 mb-3">{post.body}</p>
            <div className="flex gap-2 border-t border-border pt-3">
              <Button variant="ghost" size="sm" onClick={onShare}>
                <Share2 size={16} />
                {t('profile.myShare')}
              </Button>
              <Button variant="ghost" size="sm" onClick={onCompose}>
                <Pencil size={16} />
                {t('profile.myPostEdit')}
              </Button>
            </div>
          </Card>
        ))
      )}
    </div>
  )
}

/** تبويب «المراجعات»: بطاقة ملخص (المتوسط + التوزيع 5→1) ثم بطاقات المراجعات */
function ReviewsTab({
  ratings,
  students,
}: {
  ratings: TeacherProfileRatingRow[]
  students: StudentRow[]
}) {
  const average =
    ratings.length > 0 ? ratings.reduce((sum, r) => sum + r.stars, 0) / ratings.length : null
  const distribution = [5, 4, 3, 2, 1].map((star) => ({
    star,
    count: ratings.filter((r) => r.stars === star).length,
  }))
  const nameOf = (studentId: string) => students.find((s) => s.id === studentId)?.name ?? '—'

  return (
    <div>
      <Card className="mb-3">
        {average === null ? (
          <p className="text-muted type-secondary text-center mb-0">{t('profile.myNoRatingsYet')}</p>
        ) : (
          <div className="flex items-center gap-4">
            <span className="text-[36px] font-bold leading-none">{average.toFixed(1)}</span>
            <span className="flex-1">
              <StarsRow stars={Math.round(average)} size={18} />
              <span className="block text-muted text-[13px] mt-1">
                {t('profile.myRatingLine', { average: average.toFixed(1), count: ratings.length })}
              </span>
            </span>
          </div>
        )}
        {ratings.length > 0 && (
          <div className="mt-4 space-y-1.5">
            {distribution.map(({ star, count }) => (
              <div key={star} className="flex items-center gap-2 text-[12.5px]">
                <span className="w-3 text-center font-semibold">{star}</span>
                <span className="flex-1 h-2 bg-soft rounded-full overflow-hidden">
                  <span
                    className="block h-full bg-warn rounded-full"
                    style={{ width: `${(count / ratings.length) * 100}%` }}
                  />
                </span>
                <span className="w-6 text-end text-muted">{count}</span>
              </div>
            ))}
          </div>
        )}
      </Card>
      {ratings.length === 0 ? (
        <Card className="text-center py-6">
          <p className="text-muted type-secondary mb-0">{t('profile.myEmptyReviews')}</p>
        </Card>
      ) : (
        ratings.map((rating) => (
          <Card key={rating.id} className="mb-3">
            <div className="flex items-center gap-2 mb-1">
              <Avatar name={nameOf(rating.student_id)} size={40} />
              <span className="flex-1 min-w-0">
                <span className="block font-semibold text-[14.5px] truncate">
                  {rating.reviewer_kind === 'guardian'
                    ? t('profile.fromGuardian', { name: nameOf(rating.student_id) })
                    : t('profile.fromStudent', { name: nameOf(rating.student_id) })}
                </span>
                <span className="block text-muted text-[12.5px]">
                  {formatDateTimeAr(rating.created_at)}
                </span>
              </span>
              <StarsRow stars={rating.stars} size={14} />
            </div>
            {rating.comment ? (
              <p className="text-muted type-secondary mb-0">{rating.comment}</p>
            ) : null}
          </Card>
        ))
      )}
    </div>
  )
}
