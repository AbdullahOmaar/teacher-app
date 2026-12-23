import { useState, type ReactNode } from 'react'
import { BookOpen, Building2, CalendarDays, Camera, ImagePlus, Pencil, Share2 } from 'lucide-react'
import { Avatar } from '../../components/ui/Avatar'
import { Button } from '../../components/ui/Button'
import { Card } from '../../components/ui/Card'
import { PlanTierBadge } from '../../components/ui/PlanTierBadge'
import { t } from '../../i18n'
import { formatDateTimeAr } from '../../lib/format'
import { groupThemeFor } from './groupTheme'
import { safeImageUrl } from '../../lib/imageUrl'
import { DEFAULT_TEACHER_AVATAR_SRC } from '../../lib/defaultAvatar'
import { effectivePlanSlug, planDisplayLabel } from '../../lib/planDisplay'
import { StarsRow } from './Stars'
import { ContentMedia } from './ContentMedia'
import { CourseSheet } from './CourseSheet'
import { totalDurationLabel } from './lessons'
import type { PublicProfileLesson } from './api'

// ===========================================================================
// مكوّنات عرض الصفحة الشخصية المشتركة (توحيد 2026-11-29 — أمر مالك):
// صفحة واحدة بنفس التصميم والمكوّنات تخدم السياقين — صفحة المالك داخل
// التطبيق (/settings/profile — 3A-953) والصفحة العامة للزائر
// (/t/:handle — 0074). الفرق الوحيد هو مصدر البيانات وأزرار الأفعال
// التي يمرّرها كل سياق؛ لا تصميم ثانٍ لأي صفحة.
// ===========================================================================

export type ProfileTabId = 'about' | 'groups' | 'courses' | 'reviews'

/**
 * شارة نوع الباقة بجانب الاسم — النص من planDisplayLabel وحده (مصدر
 * الحقيقة الواحد مع لوحة الأدمن وبطاقة الباقة)، والتلوين بالمستوى.
 * قبل كده كانت تعرف pro/center بس وترمي trial/basic/pilot على «مجاني»،
 * فنفس الحساب يظهر «مجاني» هنا و«احترافي» في لوحة الأدمن (شكوى
 * المالك 2026-12-13 على حساب Mister Admin).
 */
export function PlanBadge({ planSlug }: { planSlug: string | null | undefined }) {
  // بلا مصدر باقة لا شارة — لا نخترع «مجاني»
  if (!planSlug) return null
  const label = planDisplayLabel(planSlug)
  if (effectivePlanSlug(planSlug) === 'pro') {
    return (
      <span className="shrink-0 text-[13px] font-extrabold bg-warn/15 text-warn-text rounded-full px-2.5 py-0.5">
        {label}
      </span>
    )
  }
  if (effectivePlanSlug(planSlug) === 'center') {
    return (
      <span className="shrink-0 text-[13px] font-extrabold bg-primary/10 text-primary rounded-full px-2.5 py-0.5">
        {label}
      </span>
    )
  }
  return (
    <span className="shrink-0 text-[13px] font-extrabold bg-soft text-muted rounded-full px-2.5 py-0.5">
      {label}
    </span>
  )
}

/**
 * ترويسة الصفحة الشخصية: الغلاف + الأفاتار المتمركز المتداخل بإطار
 * أبيض + الاسم وشارة الباقة + @handle + سطر المادة + سطر الأرقام،
 * ثم صف الأفعال الذي يمرّره السياق (تعديل/مشاركة للمالك، حجز/مشاركة
 * للزائر). شارة الباقة تُحذف عندما لا يوجد مصدر لها في السياق
 * (planSlug = null — كما في حمولة عامة أقدم من 0107).
 *
 * تجربة مالك 2026-11-30 (شارات دوفي للباقات — lib/planTier): بجانب
 * شارة النص شارة دوفي مصغّرة لباقتَي سنتر/برو — الشارة وحدها باقية
 * من تلك التجربة. أما بديل غياب الصورة الشخصية فموحّد منذ إصلاح
 * بند 19 (2026-12-03): الصورة الافتراضية المصمّمة الواحدة
 * (DEFAULT_TEACHER_AVATAR_SRC) في الترويسة كما في شريط التطبيق
 * وبقية الأسطح — صورة مستوى الباقة الافتراضية أُحيلت للتقاعد لأنها
 * جعلت صورة الترويسة تختلف عن صورة شريط التطبيق لنفس المدرّس.
 *
 * سياق المالك فقط (عند تمرير onEditCover/onEditAvatar): زر كاميرا
 * على الغلاف نفسه وشارة كاميرا على الأفاتار — التعديل من مكانه
 * مباشرة بلا أي تنقّل (أمر مالك 2026-11-29).
 */
export function ProfileHeader({
  coverImageUrl,
  avatarUrl,
  displayName,
  planSlug,
  handle,
  headline,
  numbersLine,
  onEditCover,
  onEditAvatar,
  children,
}: {
  coverImageUrl: string | null
  avatarUrl: string | null
  displayName: string
  planSlug: string | null | undefined
  handle: string | null
  headline: string | null
  numbersLine: string | null
  onEditCover?: () => void
  onEditAvatar?: () => void
  children: ReactNode
}) {
  // حارس العرض (MR-D52): أي رابط مخزّن غير آمن (javascript:/data:/نسبي)
  // يسقط على البديل المصمّم ولا يصل لـ <img src> أبداً — يغطي مسار
  // المالك (قيم خام من ProfilePage) والزائر (معقّمة أصلاً عبر
  // parsePublicProfile — فالتعقيم هنا مكرر بلا ضرر).
  const safeCover = safeImageUrl(coverImageUrl)
  const safeAvatar = safeImageUrl(avatarUrl)
  // بديل غياب/كسر الصورة الشخصية موحّد في كل الأسطح (بند 19 —
  // 2026-12-03): الصورة الافتراضية المصمّمة الواحدة
  // (DEFAULT_TEACHER_AVATAR_SRC — قرار مالك 2026-12-02، MR-D79)
  // كما في شريط التطبيق والشريط الجانبي تماماً، ورابط سليم الشكل
  // لكن مكسور التحميل يسقط عليها هو الآخر (نمط إكمال MR-D79 في
  // القشرة — حالة الكسر مربوطة بالمصدر نفسه فمصدر جديد يُعاد
  // تجربته تلقائياً). لا بديل ثانياً بحسب الباقة ولا حرف اسم.
  const [failedAvatarSrc, setFailedAvatarSrc] = useState<string | null>(null)
  const visibleAvatar =
    safeAvatar && safeAvatar !== failedAvatarSrc ? safeAvatar : null
  return (
    <>
      {/* الغلاف — صورة الغلاف الحقيقية أو تدرّج مصمّم بديلاً (بلا عمود جديد).
          للمالك: ضغط الغلاف نفسه يفتح رفع صورة جديدة (زر الكاميرا يبقى
          المسار المتاح بلوحة المفاتيح/قارئ الشاشة لنفس الفعل) */}
      <div
        className={`relative${onEditCover ? ' cursor-pointer' : ''}`}
        onClick={onEditCover}
      >
        {safeCover ? (
          <img
            src={safeCover}
            alt={t('profile.coverLabel')}
            className="w-full h-44 object-cover rounded-2xl"
          />
        ) : (
          <div
            aria-hidden="true"
            className="w-full h-44 rounded-2xl bg-gradient-to-b from-primary/70 via-primary/40 to-soft"
          />
        )}
        {onEditCover && (
          <button
            type="button"
            aria-label={t('profile.myChangeCover')}
            onClick={(e) => {
              e.stopPropagation()
              onEditCover()
            }}
            className="absolute bottom-3 end-3 w-9 h-9 rounded-full bg-card border border-border shadow-card flex items-center justify-center text-primary cursor-pointer"
          >
            <Camera size={18} />
          </button>
        )}
      </div>

      {/* الأفاتار متمركز متداخل مع أسفل الغلاف، بإطار أبيض — للمالك:
          ضغط الصورة نفسها يفتح رفع صورة جديدة (شارة الكاميرا لنفس الفعل) */}
      <div className="-mt-12 flex justify-center">
        <span
          className={`relative inline-flex${onEditAvatar ? ' cursor-pointer' : ''}`}
          onClick={onEditAvatar}
        >
          {visibleAvatar ? (
            <img
              src={visibleAvatar}
              alt=""
              onError={() => setFailedAvatarSrc(visibleAvatar)}
              className="w-24 h-24 rounded-full object-cover border-4 border-white bg-card"
            />
          ) : (
            <img
              src={DEFAULT_TEACHER_AVATAR_SRC}
              alt=""
              className="w-24 h-24 rounded-full object-cover border-4 border-white bg-card"
            />
          )}
          {onEditAvatar && (
            <button
              type="button"
              aria-label={t('profile.myChangePhoto')}
              onClick={(e) => {
                e.stopPropagation()
                onEditAvatar()
              }}
              className="absolute bottom-0 end-0 w-8 h-8 rounded-full bg-card border-2 border-white shadow-card flex items-center justify-center text-primary cursor-pointer"
            >
              <Camera size={15} />
            </button>
          )}
        </span>
      </div>

      {/* الاسم + شارة الباقة + شارة دوفي المصغّرة، ثم @handle، ثم سطر المادة، ثم سطر الأرقام */}
      <div className="mt-2 flex items-center justify-center gap-2 px-2">
        <h1 className="text-[22px] font-bold text-center m-0">{displayName}</h1>
        <PlanBadge planSlug={planSlug} />
        <PlanTierBadge planSlug={planSlug} />
      </div>
      {handle && (
        <p className="text-muted text-center text-[14px] mt-1 mb-0" dir="ltr">
          @{handle}
        </p>
      )}
      {headline && <p className="text-muted text-center text-[14.5px] mt-1 mb-0">{headline}</p>}
      {numbersLine && (
        <p className="text-center text-[14px] font-semibold mt-1 mb-0">{numbersLine}</p>
      )}

      {/* صف الأفعال — يمرّره السياق (زرّان جنباً إلى جنب عادة) */}
      <div className="flex gap-2 mt-4">{children}</div>
    </>
  )
}

/** شريط التبويبات الأربع — مباشرة تحت صف الأفعال */
export function ProfileTabsNav({
  tab,
  onChange,
}: {
  tab: ProfileTabId
  onChange: (tab: ProfileTabId) => void
}) {
  const tabs: { id: ProfileTabId; label: string }[] = [
    { id: 'about', label: t('profile.myTabAbout') },
    { id: 'groups', label: t('profile.myTabGroups') },
    { id: 'courses', label: t('profile.tabCourses') },
    { id: 'reviews', label: t('profile.myTabReviews') },
  ]
  return (
    <div className="flex mt-5 border-b border-border" role="tablist">
      {tabs.map((tb) => (
        <button
          key={tb.id}
          type="button"
          role="tab"
          aria-selected={tab === tb.id}
          onClick={() => onChange(tb.id)}
          className={`flex-1 py-2.5 bg-transparent border-0 border-b-2 cursor-pointer font-semibold text-[14.5px] ${
            tab === tb.id ? 'text-primary border-primary' : 'text-muted border-transparent'
          }`}
        >
          {tb.label}
        </button>
      ))}
    </div>
  )
}

/**
 * تبويب «نبذة»: النبذة + «لمحة سريعة» — صفوف بأيقونات للحقول الموجودة
 * فقط في سياق العرض (صف بلا مصدر بيانات يُحذف لا يُخترع).
 */
export function ProfileAboutTab({
  bio,
  headline,
  centreName,
  joinedYear,
}: {
  bio: string | null
  headline: string | null
  centreName: string | null
  joinedYear: number | null
}) {
  const rows: { icon: typeof BookOpen; label: string; value: string }[] = []
  if (headline) rows.push({ icon: BookOpen, label: t('profile.mySubject'), value: headline })
  if (centreName) rows.push({ icon: Building2, label: t('profile.myCentre'), value: centreName })
  // المدينة: بلا مصدر في مخطط 0074 — الصف يُحذف لا يُخترع
  if (joinedYear !== null) {
    rows.push({ icon: CalendarDays, label: t('profile.myJoinedYear'), value: String(joinedYear) })
  }
  return (
    <div>
      <p className="mt-0 mb-4 whitespace-pre-wrap text-[15px] leading-relaxed">
        {bio ?? t('profile.emptyAbout')}
      </p>
      {/* زر تعديل واحد فقط في الصفحة كلها: زر الترويسة بجانب «مشاركة»
          (أمر مالك 2026-11-30 — أُزيل المكرّر الذي كان بجانب «لمحة سريعة») */}
      {/* «لمحة سريعة» تظهر لما يكون فيها صف فعلاً — الكارت الفاضي
          كان بيطلع لزائر صفحة مفيهاش عنوان/سنتر/سنة انضمام (قرار
          المالك 2026-12-07). */}
      {rows.length > 0 ? (
        <>
          <h2 className="text-[15px] font-bold m-0 mb-2">{t('profile.myAtAGlance')}</h2>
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
        </>
      ) : null}
    </div>
  )
}

/** بطاقة مجموعة — البيانات يعرضها السياق؛ ما لا مصدر له يُخفى لا يُخترع */
export interface ProfileGroupItem {
  id: string
  /** عنوان البطاقة — اسم المجموعة (يحمل «المادة — الصف» عادة) */
  name: string
  /** سطر الأيام («السبت والثلاثاء») — null عند غياب المصدر */
  daysText: string | null
  /**
   * عدد الطلاب — null عندما لا يكشفه مسار بيانات السياق (العام:
   * لا مصدر عاماً للعدد فيُخفى) فيُحذف من البطاقة.
   */
  studentCount: number | null
  /**
   * أول أسماء طلاب المجموعة لكومة الأفاتار — سياق المالك فقط.
   * الزائر لا يمرّرها أبداً: أسماء/أحرف الطلاب ليست بيانات عامة.
   */
  avatarNames: string[]
  next: { date: string; time: string } | null
}

/** «2026-11-30» ← «30-11-2026» كما في التصميم المعتمد */
function numericDate(isoDate: string): string {
  const [y, m, d] = isoDate.split('-')
  return y && m && d ? `${d}-${m}-${y}` : isoDate
}

/**
 * تبويب «المجموعات»: شبكة عمودين ببطاقات التصميم المعتمد (دمج
 * A+C — 2026-11-29): جسم باستيل بلون المادة + شريط علوي متدرج
 * بلسان أيقونة أبيض مربع مدوّر عند طرفه + عنوان عريض + سطر أيام
 * بأيقونة ملونة + كومة أفاتار والعدد (المالك) + شريط أبيض داخلي
 * سفلي للحصة الجاية بأيقونة بنفسجية. البطاقة زر فقط عندما يمرّر
 * السياق onOpenGroup (المالك)؛ و«عرض الكل» فقط مع onViewAll.
 */
export function ProfileGroupsTab({
  groups,
  emptyText,
  onOpenGroup,
  onViewAll,
}: {
  groups: ProfileGroupItem[]
  emptyText: string
  onOpenGroup?: (id: string) => void
  onViewAll?: () => void
}) {
  return (
    <div>
      <div className="flex items-center justify-between mb-3">
        <h2 className="text-[15px] font-bold m-0">{t('profile.myGroupsTitle', { count: groups.length })}</h2>
        {onViewAll && (
          <Button variant="ghost" size="sm" onClick={onViewAll}>
            {t('profile.myViewAll')}
          </Button>
        )}
      </div>
      {groups.length === 0 ? (
        <Card className="text-center py-6">
          <p className="text-muted type-secondary mb-0">{emptyText}</p>
        </Card>
      ) : (
        <div className="grid grid-cols-2 gap-3">
          {groups.map((g) => {
            const theme = groupThemeFor(g.name, g.id)
            const ThemeIcon = theme.Icon
            const inner = (
              <>
                {/* الشريط المتدرج + لسان أيقونة المادة الأبيض عند طرفه */}
                <div className="relative">
                  <div className="h-2.5" style={{ background: theme.gradient }} aria-hidden="true" />
                  <span
                    className="absolute top-1 end-3 w-9 h-9 rounded-xl bg-white shadow-card border border-black/5 flex items-center justify-center"
                    style={{ color: theme.color }}
                    aria-hidden="true"
                  >
                    <ThemeIcon size={19} />
                  </span>
                </div>
                <div className="px-3 pt-3.5 pb-3">
                  <p className="font-bold text-[15px] m-0 mb-1.5">{g.name}</p>
                  {g.daysText && (
                    <p className="flex items-center gap-1.5 text-muted text-[13px] m-0 mb-2">
                      <CalendarDays size={15} style={{ color: theme.color }} className="shrink-0" />
                      {g.daysText}
                    </p>
                  )}
                  {(g.avatarNames.length > 0 || g.studentCount !== null) && (
                    <div className="flex items-center gap-2">
                      {g.avatarNames.length > 0 && (
                        <span className="flex" aria-hidden="true">
                          {g.avatarNames.slice(0, 3).map((n, i) => (
                            <span
                              key={`${n}-${i}`}
                              className={`inline-flex rounded-full border-2 border-white overflow-hidden ${
                                i > 0 ? '-ms-2.5' : ''
                              }`}
                            >
                              <Avatar name={n} size={26} />
                            </span>
                          ))}
                        </span>
                      )}
                      {g.studentCount !== null && (
                        <span className="text-[13px] font-semibold">
                          {t('profile.myGroupStudents', { count: g.studentCount })}
                        </span>
                      )}
                    </div>
                  )}
                  {g.next && (
                    <div className="mt-2.5 bg-white rounded-xl px-2.5 py-2 flex items-center gap-1.5">
                      <CalendarDays size={16} style={{ color: '#7c3aed' }} className="shrink-0" />
                      <span className="text-[12.5px] font-semibold">
                        {t('profile.myNextSession', { date: numericDate(g.next.date) })}
                      </span>
                    </div>
                  )}
                </div>
              </>
            )
            return onOpenGroup ? (
              <button
                key={g.id}
                type="button"
                onClick={() => onOpenGroup(g.id)}
                className="text-start border border-border/60 rounded-2xl overflow-hidden shadow-card cursor-pointer p-0"
                style={{ backgroundColor: theme.pastel }}
              >
                {inner}
              </button>
            ) : (
              <div
                key={g.id}
                className="text-start border border-border/60 rounded-2xl overflow-hidden shadow-card"
                style={{ backgroundColor: theme.pastel }}
              >
                {inner}
              </div>
            )
          })}
        </div>
      )}
    </div>
  )
}

/** منشور موحّد الشكل بين السياقين */
export interface ProfilePostItem {
  id: string
  title: string | null
  body: string
  createdAt: string
}

/**
 * تبويب «المنشورات»: بطاقة إنشاء (المالك فقط — عند تمرير onCompose)
 * + بطاقات المنشورات + صف أفعال اختياري لكل منشور (المالك) +
 * أقسام إضافية يمرّرها السياق في الذيل (مقالات/كورسات/كتب للعام).
 */
export function ProfilePostsTab({
  posts,
  teacherName,
  teacherAvatarUrl,
  emptyText,
  onCompose,
  renderPostActions,
  extraSections,
}: {
  posts: ProfilePostItem[]
  teacherName: string
  teacherAvatarUrl: string | null
  emptyText: string
  onCompose?: () => void
  renderPostActions?: (post: ProfilePostItem) => ReactNode
  extraSections?: ReactNode
}) {
  // حارس العرض (MR-D52) — نفس قاعدة الترويسة: أفاتار المدرّس في بطاقة
  // الإنشاء وبطاقات المنشورات يسقط على الصورة الافتراضية المصمّمة
  // (قرار مالك 2026-12-02 — MR-D79) عند أي قيمة غير آمنة أو غائبة.
  const safeTeacherAvatar = safeImageUrl(teacherAvatarUrl)
  return (
    <div>
      {onCompose && (
        <button
          type="button"
          onClick={onCompose}
          className="w-full flex items-center gap-3 bg-card border border-border rounded-2xl shadow-card p-3 mb-3 cursor-pointer text-start"
        >
          {safeTeacherAvatar ? (
            <img src={safeTeacherAvatar} alt="" className="w-10 h-10 rounded-full object-cover shrink-0" />
          ) : (
            <img src={DEFAULT_TEACHER_AVATAR_SRC} alt="" className="w-10 h-10 rounded-full object-cover shrink-0" />
          )}
          <span className="flex-1 text-muted text-[14.5px]">{t('profile.myComposerHint')}</span>
          <ImagePlus size={20} className="text-muted shrink-0" />
        </button>
      )}
      {posts.length === 0 ? (
        <Card className="text-center py-6">
          <p className="text-muted type-secondary mb-0">{emptyText}</p>
        </Card>
      ) : (
        posts.map((post) => (
          <Card key={post.id} className="mb-3">
            <div className="flex items-center gap-2 mb-2">
              {safeTeacherAvatar ? (
                <img
                  src={safeTeacherAvatar}
                  alt=""
                  className="w-10 h-10 rounded-full object-cover shrink-0"
                />
              ) : (
                <img src={DEFAULT_TEACHER_AVATAR_SRC} alt="" className="w-10 h-10 rounded-full object-cover shrink-0" />
              )}
              <span className="flex-1 min-w-0">
                <span className="block font-bold text-[14.5px] truncate">{teacherName}</span>
                <span className="block text-muted text-[12.5px]">
                  {formatDateTimeAr(post.createdAt)}
                </span>
              </span>
            </div>
            {post.title && <p className="font-bold text-[15px] mt-0 mb-1">{post.title}</p>}
            <p className="text-[14.5px] leading-relaxed whitespace-pre-wrap mt-0 mb-3">{post.body}</p>
            {renderPostActions && (
              <div className="flex gap-2 border-t border-border pt-3">{renderPostActions(post)}</div>
            )}
          </Card>
        ))
      )}
      {extraSections}
    </div>
  )
}

/** مراجعة موحّدة الشكل — اسم المراجع وتسميته يحسبهما السياق */
export interface ProfileRatingItem {
  id: string
  stars: number
  comment: string | null
  reviewerName: string
  reviewerLabel: string
  createdAt: string
}

/**
 * تبويب «المراجعات»: بطاقة ملخص (المتوسط + التوزيع 5→1) ثم بطاقات
 * المراجعات. المتوسط/العدد يُحسبان من القائمة ما لم يمرّر السياق
 * قيماً أدق (العام: قيم الـRPC الدقيقة بينما القائمة بسقف 50).
 */
export function ProfileReviewsTab({
  ratings,
  emptyText,
  averageOverride,
  countOverride,
}: {
  ratings: ProfileRatingItem[]
  emptyText: string
  averageOverride?: number | null
  countOverride?: number
}) {
  const average =
    averageOverride !== undefined
      ? averageOverride
      : ratings.length > 0
        ? ratings.reduce((sum, r) => sum + r.stars, 0) / ratings.length
        : null
  const count = countOverride ?? ratings.length
  const distribution = [5, 4, 3, 2, 1].map((star) => ({
    star,
    count: ratings.filter((r) => r.stars === star).length,
  }))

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
                {t('profile.myRatingLine', { average: average.toFixed(1), count })}
              </span>
            </span>
          </div>
        )}
        {ratings.length > 0 && (
          <div className="mt-4 space-y-1.5">
            {distribution.map(({ star, count: starCount }) => (
              <div key={star} className="flex items-center gap-2 text-[12.5px]">
                <span className="w-3 text-center font-semibold">{star}</span>
                <span className="flex-1 h-2 bg-soft rounded-full overflow-hidden">
                  <span
                    className="block h-full bg-warn rounded-full"
                    style={{ width: `${(starCount / ratings.length) * 100}%` }}
                  />
                </span>
                <span className="w-6 text-end text-muted">{starCount}</span>
              </div>
            ))}
          </div>
        )}
      </Card>
      {ratings.length === 0 ? (
        <Card className="text-center py-6">
          <p className="text-muted type-secondary mb-0">{emptyText}</p>
        </Card>
      ) : (
        ratings.map((rating) => (
          <Card key={rating.id} className="mb-3">
            <div className="flex items-center gap-2 mb-1">
              <Avatar name={rating.reviewerName} size={40} />
              <span className="flex-1 min-w-0">
                <span className="block font-semibold text-[14.5px] truncate">
                  {rating.reviewerLabel}
                </span>
                <span className="block text-muted text-[12.5px]">
                  {formatDateTimeAr(rating.createdAt)}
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

/** كورس موحّد الشكل — عنصر محتوى kind='course' من 0074 */
export interface ProfileCourseItem {
  id: string
  title: string
  description: string | null
  externalUrl: string
  /** شارة «مسودة» لسياق المالك فقط — الزائر لا يرى إلا المنشور أصلاً */
  isDraft?: boolean
  /** دروس الكورس المنشورة (0113) — بحضورها يتحول الكارت لمشغّل كورس */
  lessons?: PublicProfileLesson[]
}

/**
 * تبويب «الكورسات»: بطاقات عناصر المحتوى من نوع كورس (0074) —
 * عنوان + وصف + مشغّل يوتيوب مدمج لو الرابط يوتيوب (قرار مالك
 * 2026-12-01)، وإلا رابط خارجي. الزائر يرى المنشور فقط (مصفّى في
 * الـRPC)، والمالك يرى عناصره كلها مع شارة المسودة.
 */
export function ProfileCoursesTab({
  courses,
  emptyText,
}: {
  courses: ProfileCourseItem[]
  emptyText: string
}) {
  const [openCourse, setOpenCourse] = useState<ProfileCourseItem | null>(null)
  if (courses.length === 0) {
    return (
      <Card className="text-center py-6">
        <p className="text-muted type-secondary mb-0">{emptyText}</p>
      </Card>
    )
  }
  return (
    <div>
      {courses.map((item) => {
        const hasLessons = (item.lessons?.length ?? 0) > 0
        const total = hasLessons
          ? totalDurationLabel(
              (item.lessons ?? []).map((l) => ({ durationLabel: l.durationLabel })),
            )
          : null
        return (
          <Card key={item.id} className="mb-3">
            <div className="flex items-start justify-between gap-2 mb-1">
              <div className="type-section">{item.title}</div>
              {item.isDraft ? (
                <span className="text-[12px] font-bold bg-soft text-muted rounded-full px-2 py-0.5 shrink-0">
                  {t('profile.draftChip')}
                </span>
              ) : null}
            </div>
            {item.description ? (
              <p className="text-muted type-secondary mb-3">{item.description}</p>
            ) : null}
            {hasLessons ? (
              <>
                {/* كورس بدروس (0113): ملخص + زر فتح المشغّل بدل
                    رابط العنصر الخارجي نفسه */}
                <p className="text-muted type-secondary mb-3">
                  {t('profile.courseLessonsCount', {
                    count: item.lessons?.length ?? 0,
                  })}
                  {total ? <span dir="ltr">{` · ${total}`}</span> : null}
                </p>
                <Button variant="soft" size="sm" onClick={() => setOpenCourse(item)}>
                  {t('profile.courseOpen')}
                </Button>
              </>
            ) : (
              /* بند مالك 15:31: العنصر يعرض محتواه نفسه — مشغّل
                 بالمصغّرة لليوتيوب، بطاقة/معاينة للـPDF، معاينة للرابط */
              <ContentMedia url={item.externalUrl} title={item.title} />
            )}
          </Card>
        )
      })}
      {openCourse?.lessons ? (
        <CourseSheet
          open
          onClose={() => setOpenCourse(null)}
          title={openCourse.title}
          lessons={openCourse.lessons}
        />
      ) : null}
    </div>
  )
}

/**
 * زرّا أفعال المالك/المشاركة المشتركان بين السياقين.
 *
 * عقد صف الأفعال (ملاحظة مالك 2026-11-29 — الزر كان يلتف سطرين
 * ويطول عن جاره): الزرّان على سطر واحد دائماً (whitespace-nowrap)،
 * بنفس الارتفاع (min-h 48px من مقاس md)، وعرضين متوازنين — زر
 * التعديل أعرض نسبياً (flex 1.3) لأن تسميته أطول، فيتسع لها على
 * سطر واحد عند عرض 375px بلا لفّ ولا ضغط للأيقونة.
 */
export function ProfileShareButton({ onShare }: { onShare: () => void }) {
  return (
    <Button variant="soft" onClick={onShare} className="flex-1 whitespace-nowrap px-2.5">
      <Share2 size={18} />
      {t('profile.myShare')}
    </Button>
  )
}

export function ProfileEditButton({ onEdit }: { onEdit: () => void }) {
  return (
    <Button onClick={onEdit} className="flex-[1.3] whitespace-nowrap px-2.5">
      <Pencil size={18} />
      {t('profile.myEditProfile')}
    </Button>
  )
}
