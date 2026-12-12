import { Fragment, useEffect, useRef, useState, type ReactNode } from 'react'
import { chatStorageKey, clearAllChats, clearChat, loadChat, saveChat } from './chatPersistence'
import { useNavigate } from 'react-router-dom'
import { useQuery, useQueryClient } from '@tanstack/react-query'
import {
  Bell,
  BellRing,
  BookOpen,
  CalendarDays,
  CalendarPlus,
  CalendarX2,
  Check,
  CheckSquare,
  ChevronDown,
  Clock,
  Copy,
  ExternalLink,
  ReceiptText,
  Search,
  Send,
  Share2,
  Sparkles,
  Square,
  UserPlus,
  Wallet,
  X,
  type LucideIcon,
} from 'lucide-react'
import { MascotLoader } from '../../components/mascot/MascotLoader'
import { Button } from '../../components/ui/Button'
import { Card } from '../../components/ui/Card'
import { LoadingState, NoTeacherProfile, SignInRequired } from '../../components/ui/states'
import { useCurrentTeacher } from '../../hooks/useCurrentTeacher'
import { useKeyboardComposerPin } from '../../hooks/useKeyboardComposerPin'
import { formatDateTimeAr, formatMoney, formatTime12 } from '../../lib/format'
import { DEFAULT_TEACHER_AVATAR_SRC } from '../../lib/defaultAvatar'
import { INVALIDATION_SETS, invalidatePrefixes } from '../../lib/invalidate'
import { t, type I18nKey } from '../../i18n'
import {
  AssistantError,
  confirmAssistantProposal,
  fetchAssistantGroups,
  fetchAssistantPermissions,
  fetchAssistantStatus,
  fetchGroupName,
  fetchSessionLabel,
  fetchStudentName,
  sendAssistantMessage,
  statusErrorKind,
  stopAssistantRun,
  type AssistantReply,
  type AssistantReplyOption,
  type ChatHistoryTurn,
} from './apiAssistant'
import { fetchGroupRoster } from '../groups/api'
import { createStudentWithEnrollments, updateStudent } from '../students/api'
import type { StudentRow } from '../../types/database'
import { fetchAiUsage } from './aiUsage'
import { AssistantQuickActions } from './AssistantQuickActions'
import {
  isAddStudentTrigger,
  isPlausibleStudentName,
  normalizePersonName,
} from './addStudentIntent'
import { FeatureIntro } from '../newFeatures/FeatureIntro'

// ============================================================================
// شاشة محادثة المساعد الذكي (Phase 2 T6 — ق5 ‏BYOK)
// ----------------------------------------------------------------------------
// حالات صادقة بلا تمثيل: علم المنصة مطفأ ← الشاشة تشرح وتخفي الإدخال؛
// بلا مفتاح مدرّس ← توجيه للإعدادات والإرسال معطّل. القراءات تُعرض من
// نتيجتها المنظمة كما رجعت من الدالة، والكتابات لا تظهر إلا كبطاقة
// اقتراح بمعاينة حرفية (أسماء محلولة من قاعدة البيانات) وزرّي تأكيد/
// إلغاء — وزر إيقاف أثناء التشغيل وعلى البطاقة المعلّقة.
//
// إعادة التصميم (2026-11-30 — ملحوظة المالك «المساعد زحمة جدًا»):
// تجربة شات نظيفة بعمود محادثة واحد دائماً — رأس نحيف بسطر حالة
// مضغوط، مصفوفة الصلاحيات المعلنة مطويّة وراء كشف (محتواها حرفي —
// معلومة صدق منشورة لا تُحذف)، ردود المساعد فقاعات بسيطة بلا هيكل
// بطاقة، نتائج القراءة مطويّة جوّه الفقاعة نفسها باحتياطي مصمم
// (أسطر «تسمية: قيمة» — لا JSON خام أبداً)، وفقاعة كتابة (نقاط
// نابضة + شريط وميض) أثناء انتظار الرد.
//
// التصميم المدمج النهائي (قرار مالك 2026-11-30 — مرجع بصري: شاشة
// Gemini الرئيسية): هيكل المحادثة النظيفة (أ) + خطوات موجّهة (ج) —
// تحية قصيرة وسؤال واحد في حالة الفراغ، وتحتّها الاقتراحات حبوباً
// صغيرة مدوّرة بعرض محتواها (أيقونة + نص قصير) متراكبة عمودياً،
// وبتختفي التحية والاقتراحات نهائياً مع أول رسالة (بيت المحادثة
// بس). الإجراء المحتاج اختياراً بيفتح خطوة موجّهة بسؤال واحد
// ومؤشر تقدّم موحّد أعلى الخطوة واختيارات بنفس الحبوب، والتأكيد
// بيبقى الخطوة الأخيرة بآلته كما هي. ولكل رسالة أفاتار مرسِل جنبها
// (أيقونة المساعد / صورة المدرّس أو أفاتار حرف اسمه). والملحّن
// خانة كتابة واحدة فقط. صفر تغيير في المنطق: الطبقة الحتمية
// والدالة وآلة التأكيد والحالات المصممة كما هي.
//
// الردود التفاعلية (تصحيح المالك 2026-12-03 — من معاينته الحية:
// المساعد كان بيرد فقرات بصياغة عجز): الردود النصية للدالة تحمل
// خيارات سريعة (حقل options الإضافي) تُرسم حبوباً تحت أحدث رد —
// شبكة قدرات لطلب المساعدة/الرد الاحتياطي، وأزرار كيانات في
// التوضيحات — وضغطها يرسل رسالتها في نفس sendText. القدرة غير
// الجاهزة زر معطّل بشارة «قريبًا»، ومفيش صياغة «مقدرش/مش فاهم»
// في أي نسخة (حارسها assistantCopy.test + قسم المحاكاة الجديد).
//
// جولة التطوير الثانية (أمر مالك 2026-12-04): خيارات المتابعة
// الواعية بالبيانات تُعرض الآن تحت نتائج القراءة أيضاً (كانت تُسقَط
// صامتة)، وبطاقات النتائج تحمل أشرطة نسب (تسليم الواجب) وأزرار
// نسخ/مشاركة من العميل، وبطاقة الحزمة تُصرّح بالخطوات المُتخطّاة،
// وتنفيذ الحزمة الجزئي عند التأكيد يتبعه تصريح نصي بما تُخطّي.
// ============================================================================

type ProposalState = 'pending' | 'executed' | 'cancelled' | 'stopped' | 'failed'

interface ProposalLine {
  label: string
  value: string
}

type ChatMessage =
  | { id: number; role: 'user'; text: string }
  | {
      id: number
      role: 'assistant'
      kind: 'text'
      text: string
      /** خيارات سريعة تحت الرد (تصحيح المالك 2026-12-03) — أزرار تفاعلية */
      options?: AssistantReplyOption[]
      /** معالج اختيار مخصّص (مسار «أضف طالب»): الضغطة تتنفذ في الشاشة
       * نفسها بدل ما تتبعت كرسالة للدالة */
      onPick?: (message: string) => void
    }
  | {
      id: number
      role: 'assistant'
      kind: 'read'
      tool: string
      result: Record<string, unknown>
      answerText: string | null
      /** النص الكامل بلا سقف الأسطر (عيب QA 2026-12-11) — null = مختصر فقط */
      fullAnswerText?: string | null
      /** خيارات متابعة سريعة تحت أحدث نتيجة قراءة (جولة التطوير
       * الثانية — اقتراحات واعية بالبيانات من الدالة) */
      options?: AssistantReplyOption[]
    }
  | {
      id: number
      role: 'assistant'
      kind: 'proposal'
      tool: string
      runId: string
      payloadHash: string
      expiresAt: string
      title: string
      lines: ProposalLine[]
      state: ProposalState
    }
  | { id: number; role: 'assistant'; kind: 'error'; text: string }

function isRecord(v: unknown): v is Record<string, unknown> {
  return typeof v === 'object' && v !== null && !Array.isArray(v)
}
function num(v: unknown): number {
  return typeof v === 'number' && Number.isFinite(v) ? v : 0
}
function str(v: unknown): string {
  return typeof v === 'string' ? v : ''
}
function recs(v: unknown): Record<string, unknown>[] {
  return Array.isArray(v) ? v.filter(isRecord) : []
}

// ============================================================================
// مسار «أضف طالب» التفاعلي (طلب المالك 2026-12-11 — من لقطة حقيقية: كتب
// «أضف طالب» ثم «محمد» فردّ المساعد **نفس الرسالة الطويلة بالحرف**، لأن
// الدالة بلا ذاكرة محادثة). الخطوات التلاتة تُدار هنا في الشاشة: الاسم
// اللي كتبه المدرّس يُحفظ ويُستخدم، والمجموعات تُعرض أزراراً بنفس حبوب
// الرد الموجودة، والإنشاء الفعلي يمرّ بنفس دالة التطبيق الذرية
// (create_student_with_enrollments) — لا كتابة يدوية في القاعدة.
//
// القواعد الملزمة: الاسم والمجموعة في جملة واحدة = تنفيذ مباشر على مسار
// الدالة بلا سؤال تاني؛ الاسم المكرر في نفس المجموعة = سؤال تأكيد قبل
// الإنشاء (ممنوع تكرار صامت)؛ وممنوع نفس الرد مرتين — رسالة مش اسم في
// خطوة الاسم تُترك للدالة ولا تُبلع كاسم طالب.
// ============================================================================

/** خيار رد جاهز (الحقول الخمسة إلزامية في نوع الخيار) */
function flowOption(id: string, label: string): AssistantReplyOption {
  return { id, label, message: label, disabled: false, soon: false }
}

/** قيمة احتياطي القراءة العامة كنص واحد: أرقام/نصوص كما هي، وقوائم
 * بعدّها، وكائنات متداخلة بأسطرها — فلا يظهر JSON خام مهما رجع. */
function genericValueText(v: unknown): string {
  if (typeof v === 'string') return v
  if (typeof v === 'number' || typeof v === 'boolean') return String(v)
  if (Array.isArray(v)) {
    return v.map(genericValueText).filter(Boolean).join(t('settings.joinSeparator'))
  }
  if (isRecord(v)) {
    return Object.entries(v)
      .map(([k, val]) => `${k}: ${genericValueText(val)}`)
      .filter((s) => !s.endsWith(': '))
      .join(' · ')
  }
  return ''
}

const METHOD_KEYS: Record<string, I18nKey> = {
  cash: 'assistant.methodCash',
  instapay: 'assistant.methodInstapay',
  wallet: 'assistant.methodWallet',
  card: 'assistant.methodCard',
}

function ReadResult({
  tool,
  result,
  answerText,
  fullAnswerText,
}: {
  tool: string
  result: Record<string, unknown>
  answerText?: string | null
  fullAnswerText?: string | null
}) {
  const [expanded, setExpanded] = useState(false)
  if (tool === 'assistant_answer') {
    return <p className="mt-0 mb-0 text-[14.5px] whitespace-pre-wrap">{str(result.text)}</p>
  }
  // نص الإجابة المختصر من الدالة (بند 6 «هـ»): عند حضوره يُعرض نصاً
  // واحداً بدل التفكيك الهيكلي؛ غيابه (نشر أقدم للدالة) يبقي العرض
  // الهيكلي بالأسفل كما هو — نفس تسامح الحقول الإضافية (needs_key).
  if (answerText) {
    // النتيجة الأطول من خمسة صفوف: زر «اعرض الكل» يكشف باقي الصفوف
    // (عيب QA 2026-12-11 — أربعة طلاب كانوا مختفين بلا طريق لرؤيتهم).
    const hasMore = Boolean(fullAnswerText && fullAnswerText !== answerText)
    return (
      <div>
        <p className="mt-0 mb-0 text-[14.5px] whitespace-pre-wrap">
          {expanded && fullAnswerText ? fullAnswerText : answerText}
        </p>
        {hasMore && (
          <button
            type="button"
            data-testid="read-expand"
            className="mt-2 inline-flex items-center rounded-full bg-soft px-2.5 min-h-[30px] text-[12.5px] text-muted cursor-pointer"
            onClick={() => setExpanded((v) => !v)}
          >
            {expanded ? t('assistant.collapseResult') : t('assistant.expandResult')}
          </button>
        )}
      </div>
    )
  }
  if (tool === 'unpaid_students') {
    const lines = recs(result.students)
    return (
      <div>
        <p className="mt-0 mb-2 font-semibold text-[14.5px]">{t('assistant.readUnpaidTitle')}</p>
        <p className="mt-0 mb-2 text-[13.5px] text-muted">
          {t('assistant.readUnpaidTotal', {
            amount: formatMoney(num(result.total_balance)),
            count: num(result.count),
          })}
        </p>
        <ul className="list-none mt-0 mb-0 grid gap-1 ps-0">
          {lines.map((line, i) => (
            <li key={i} className="text-[13.5px]">
              {t('assistant.readUnpaidLine', {
                name: str(line.name) || str(line.student_id),
                amount: formatMoney(num(line.balance)),
              })}
              {num(line.overdue_balance) > 0 &&
                t('assistant.readUnpaidOverdue', {
                  amount: formatMoney(num(line.overdue_balance)),
                })}
            </li>
          ))}
        </ul>
      </div>
    )
  }
  if (tool === 'absence_summary') {
    const lines = recs(result.students)
    return (
      <div>
        <p className="mt-0 mb-2 font-semibold text-[14.5px]">{t('assistant.readAbsenceTitle')}</p>
        {lines.length === 0 ? (
          <p className="mt-0 mb-0 text-[13.5px]">{t('assistant.readAbsenceEmpty')}</p>
        ) : (
          <>
            <p className="mt-0 mb-2 text-[13.5px] text-muted">
              {t('assistant.readAbsenceTotal', { count: num(result.total_absences) })}
            </p>
            <ul className="list-none mt-0 mb-0 grid gap-1 ps-0">
              {lines.map((line, i) => (
                <li key={i} className="text-[13.5px]">
                  {t('assistant.readAbsenceLine', {
                    name: str(line.name) || str(line.student_id),
                    count: num(line.absences),
                  })}
                </li>
              ))}
            </ul>
          </>
        )}
      </div>
    )
  }
  if (tool === 'collection_summary') {
    const byMethod = isRecord(result.by_method) ? result.by_method : {}
    return (
      <div>
        <p className="mt-0 mb-2 font-semibold text-[14.5px]">
          {t('assistant.readCollectionTitle')}
        </p>
        <p className="mt-0 mb-2 text-[13.5px]">
          {t('assistant.readCollectionTotal', {
            amount: formatMoney(num(result.total)),
            count: num(result.count),
          })}
        </p>
        <ul className="list-none mt-0 mb-0 grid gap-1 ps-0">
          {Object.entries(byMethod).map(([method, amount]) => (
            <li key={method} className="text-[13.5px] text-muted">
              {t('assistant.readCollectionMethod', {
                method: t(METHOD_KEYS[method] ?? 'assistant.methodOther'),
                amount: formatMoney(num(amount)),
              })}
            </li>
          ))}
        </ul>
      </div>
    )
  }
  if (tool === 'homework_summary') {
    const session = isRecord(result.session) ? result.session : null
    if (!session) {
      return <p className="mt-0 mb-0 text-[14px]">{t('assistant.readHomeworkNoSession')}</p>
    }
    const pendingNames = recs(result.pending_students)
      .map((s) => str(s.name) || str(s.student_id))
      .join(t('settings.joinSeparator'))
    return (
      <div>
        <p className="mt-0 mb-2 font-semibold text-[14.5px]">
          {t('assistant.readHomeworkTitle', { date: str(session.session_date) })}
        </p>
        <p className="mt-0 mb-0 text-[13.5px]">
          {t('assistant.readHomeworkSummary', {
            attended: num(result.attended),
            submitted: num(result.submitted),
            pending: num(result.pending),
          })}
        </p>
        {pendingNames && (
          <p className="mt-1 mb-0 text-[13.5px] text-muted">
            {t('assistant.readHomeworkPending', { names: pendingNames })}
          </p>
        )}
      </div>
    )
  }
  if (tool === 'sessions_overview') {
    const lines = recs(result.sessions)
    return (
      <div>
        <p className="mt-0 mb-2 font-semibold text-[14.5px]">
          {t('assistant.readSessionsTitle', { month: str(result.month) })}
        </p>
        <p className="mt-0 mb-2 text-[13.5px]">
          {t('assistant.readSessionsCount', { count: num(result.count) })}
        </p>
        <ul className="list-none mt-0 mb-0 grid gap-1 ps-0">
          {lines.map((line, i) => (
            <li key={i} className="text-[13.5px] text-muted">
              {t('assistant.readSessionsLine', {
                date: str(line.session_date),
                time: formatTime12(str(line.start_time)),
              })}
            </li>
          ))}
        </ul>
      </div>
    )
  }
  // احتياطي مصمم لأي أداة قراءة غير معروفة الشكل: أسطر «تسمية: قيمة»
  // من مداخل النتيجة (نفس نمط احتياطي الاقتراح في resolveProposal) —
  // الـJSON الخام لا يصل للشاشة أبداً مهما رجع من الدالة.
  const entries = Object.entries(result)
    .map(([k, v]) => ({ label: k, value: genericValueText(v) }))
    .filter((e) => e.value !== '')
  return (
    <div>
      <p className="mt-0 mb-2 font-semibold text-[14.5px]">{t('assistant.readGenericTitle')}</p>
      {entries.length === 0 ? (
        <p className="mt-0 mb-0 text-[13.5px]">{t('assistant.readGenericEmpty')}</p>
      ) : (
        <dl className="grid gap-1 mt-0 mb-0">
          {entries.map((e) => (
            <div key={e.label} className="flex gap-2 text-[13.5px]">
              <dt className="text-muted shrink-0">{e.label}:</dt>
              <dd className="mt-0 mb-0 font-medium">{e.value}</dd>
            </div>
          ))}
        </dl>
      )}
    </div>
  )
}

/**
 * أشرطة النسب في بطاقات النتائج (جولة التطوير الثانية): نسبة تسليم
 * الواجب تُرسم شريطاً مرئياً فوق النص — من أرقام النتيجة نفسها كما
 * رجعت (واجب حصة / تقرير مجموعة / مقارنة مجموعات). لا نسبة مخترعة:
 * غياب المقام أو النسبة من الدالة = لا شريط.
 */
function ResultBars({
  tool,
  result,
}: {
  tool: string
  result: Record<string, unknown>
}) {
  const bars: { label: string; rate: number }[] = []
  if (tool === 'homework_summary') {
    const attended = num(result.attended)
    if (attended > 0) {
      bars.push({
        label: t('assistant.barHomeworkRate'),
        rate: Math.round((num(result.submitted) / attended) * 100),
      })
    }
  } else if (tool === 'group_report') {
    const hw = isRecord(result.homework) ? result.homework : null
    if (hw && typeof hw.rate === 'number') {
      bars.push({ label: t('assistant.barHomeworkRate'), rate: hw.rate })
    }
  } else if (tool === 'compare_groups') {
    for (const g of recs(result.groups)) {
      const hw = isRecord(g.homework) ? g.homework : null
      if (hw && typeof hw.rate === 'number') {
        bars.push({ label: str(g.name) || str(g.group_id), rate: hw.rate })
      }
    }
  }
  if (bars.length === 0) return null
  return (
    <div className="mt-2 grid gap-1.5" data-testid="result-bars">
      {bars.map((b, i) => (
        <div key={i}>
          <div className="flex justify-between text-[12.5px] text-muted">
            <span>{b.label}</span>
            <span>{b.rate}%</span>
          </div>
          <div
            className="h-1.5 rounded-full bg-soft overflow-hidden"
            role="progressbar"
            aria-valuenow={b.rate}
            aria-valuemin={0}
            aria-valuemax={100}
            aria-label={b.label}
          >
            <div
              className="h-full bg-primary rounded-full"
              style={{ width: `${Math.min(100, Math.max(0, b.rate))}%` }}
            />
          </div>
        </div>
      ))}
    </div>
  )
}

/** نص النتيجة كنص قابل للنسخ/المشاركة: نص الإجابة المختصر إن حضر،
 * وإلا أسطر «تسمية: قيمة» من مداخل النتيجة (نفس احتياطي العرض). */
function readShareText(
  result: Record<string, unknown>,
  answerText: string | null,
  fullAnswerText?: string | null,
): string {
  // النسخ ينسخ النتيجة كلها لا المعروض (عيب QA 2026-12-11)
  if (fullAnswerText) return fullAnswerText
  if (answerText) return answerText
  return Object.entries(result)
    .map(([k, v]) => ({ label: k, value: genericValueText(v) }))
    .filter((e) => e.value !== '')
    .map((e) => `${e.label}: ${e.value}`)
    .join('\n')
}

/**
 * تصدير/مشاركة نتيجة الاستعلام من العميل (سدّ فجوة #315 المعلنة):
 * نسخ للحافظة أو مشاركة نظامية (navigator.share) بسقوط للنسخ عند
 * غيابها. فشل الحافظة لا يرمي خطأً على الشاشة — الزر يبقى بلا أثر
 * مرئي، والمحتوى نفسه ظاهر في الفقاعة أصلاً.
 */
function ReadActions({ text }: { text: string }) {
  const [copied, setCopied] = useState(false)
  const [copyFailed, setCopyFailed] = useState(false)
  if (!text) return null
  const copy = async () => {
    try {
      await navigator.clipboard.writeText(text)
      setCopied(true)
      window.setTimeout(() => setCopied(false), 2000)
    } catch {
      // فشل الحافظة كان صامتاً فبدا الزر كأنه لم يعمل (عيب QA
      // 2026-12-11): نعلن الفشل بسطر قصير تحت الأزرار.
      setCopyFailed(true)
      window.setTimeout(() => setCopyFailed(false), 4000)
    }
  }
  const share = async () => {
    const nav = navigator as Navigator & {
      share?: (data: { text: string }) => Promise<void>
    }
    if (typeof nav.share === 'function') {
      try {
        await nav.share({ text })
      } catch {
        // إلغاء المستخدم لورقة المشاركة — ليس خطأً يُعرض
      }
    } else {
      await copy()
    }
  }
  const btnClass =
    'inline-flex items-center gap-1 rounded-full bg-soft px-2.5 min-h-[30px] text-[12.5px] text-muted cursor-pointer transition-opacity hover:opacity-90'
  return (
    <div className="flex gap-1 mt-2" data-testid="read-actions">
      <button type="button" className={btnClass} onClick={() => void copy()}>
        {copied ? <Check size={14} /> : <Copy size={14} />}
        {copied ? t('assistant.copiedMsg') : t('assistant.copyResult')}
      </button>
      <button type="button" className={btnClass} onClick={() => void share()}>
        <Share2 size={14} />
        {t('assistant.shareResult')}
      </button>
      {copyFailed && (
        <p className="mt-0 mb-0 text-[12px] text-muted" data-testid="copy-failed">
          {t('assistant.copyFailed')}
        </p>
      )}
    </div>
  )
}

/** اسم عرض أداة داخل أسطر الحزمة (المُتخطّاة والمنفّذة) */
function batchToolLabel(tool: string): string {
  if (tool === 'add_student') return t('assistant.proposalAddStudent')
  if (tool === 'generate_sessions') return t('assistant.toolGenerateSessions')
  if (tool === 'set_homework') return t('assistant.toolSetHomework')
  return tool
}

/** أفاتار المساعد: أيقونته في دائرة ناعمة — نفس لغة أفاتار التطبيق */
function AssistantAvatar() {
  return (
    <span
      data-testid="msg-avatar-assistant"
      aria-hidden="true"
      className="shrink-0 rounded-full bg-soft text-primary flex items-center justify-center select-none"
      style={{ width: 28, height: 28 }}
    >
      <Sparkles size={14} />
    </span>
  )
}

/** أفاتار المدرّس: صورته إن وُجدت، وإلا الصورة الافتراضية المصمّمة
 * (قرار مالك 2026-12-02 — MR-D79: لا حرف اسم في أسطح المدرّس) */
function UserAvatar({ photoUrl }: { photoUrl: string | null }) {
  return (
    <img
      data-testid="msg-avatar-user"
      src={photoUrl ?? DEFAULT_TEACHER_AVATAR_SRC}
      alt=""
      aria-hidden="true"
      className="shrink-0 rounded-full object-cover select-none"
      style={{ width: 28, height: 28 }}
    />
  )
}

/** فقاعة انتظار الرد (طلب المالك 2026-12-03): لودنج دُفّي نفسه —
 * MascotLoader (لوجو التحميل المتحرك بتاع التطبيق في السبلاش وكل
 * تحميل عام) + نص «جارٍ الشغل…» القائم — بدل نقاط الكتابة وأي مؤشر
 * عام أثناء شغل المساعد على الرد. */
function TypingBubble() {
  return (
    <div className="self-end max-w-[92%] flex items-start gap-2">
      <div
        className="bg-card border border-border rounded-2xl px-3 py-2 flex items-center gap-2"
        role="status"
        aria-label={t('assistant.sending')}
      >
        <MascotLoader size={48} />
        <span className="text-muted text-[13.5px]">{t('assistant.sending')}</span>
      </div>
      <AssistantAvatar />
    </div>
  )
}

/** أيقونات خيارات الرد المعروفة (نفس لغة أيقونات الإجراءات السريعة) */
const OPTION_ICONS: Record<string, LucideIcon> = {
  unpaid_students: ReceiptText,
  absence_summary: CalendarX2,
  collection_summary: Wallet,
  homework_summary: BookOpen,
  sessions_overview: CalendarDays,
  generate_sessions: CalendarPlus,
  add_student: UserPlus,
  set_homework: CheckSquare,
  entity_search: Search,
  alert_status: BellRing,
  create_alert_rule: BellRing,
  create_reminder: Bell,
  memory_list: BookOpen,
  memory_remember: BookOpen,
  memory_forget_last: BookOpen,
  remind_unpaid: Bell,
  remind_absence: Bell,
  remind_homework: Bell,
  alert_rule: BellRing,
  entity_group_report: Search,
  entity_group_homework: BookOpen,
}

/**
 * أزرار خيارات الرد السريعة (تصحيح المالك 2026-12-03 — المساعد
 * تفاعلي): حبوب مدوّرة بعرض محتواها متراكبة عمودياً تحت فقاعة الرد
 * (لغة ChoicePill نفسها في الإجراءات السريعة). ضغط زر نشط يرسل
 * رسالته في مسار المحادثة نفسه، والقدرة غير الجاهزة زر معطّل بشارة
 * «قريبًا» — حالة مصممة، لا جملة عجز أبداً.
 */
function ReplyOptions({
  options,
  onPick,
}: {
  options: AssistantReplyOption[]
  onPick: (message: string) => void
}) {
  return (
    <div className="flex flex-col items-start gap-2 mt-2" data-testid="reply-options">
      {options.map((opt) => {
        const Icon = OPTION_ICONS[opt.id]
        return (
          <button
            key={opt.id}
            type="button"
            disabled={opt.disabled || !opt.message}
            onClick={() => {
              if (opt.message) onPick(opt.message)
            }}
            className="inline-flex items-center gap-1.5 rounded-full bg-soft px-3 min-h-[36px] text-[13.5px] cursor-pointer transition-opacity hover:opacity-90 disabled:opacity-50 disabled:cursor-not-allowed"
          >
            {Icon && <Icon size={15} className="text-primary shrink-0" />}
            {opt.label}
            {opt.soon && (
              <span className="inline-flex items-center gap-1 text-[11.5px] text-muted">
                <Clock size={12} />
                {t('assistant.soonBadge')}
              </span>
            )}
          </button>
        )
      })}
    </div>
  )
}

/** معاينة حرفية للاقتراح: أسماء المجموعة/الطالب/الحصة محلولة من البيانات */
async function resolveProposal(
  teacherId: string,
  reply: Extract<AssistantReply, { kind: 'proposed' }>,
): Promise<{ title: string; lines: ProposalLine[] }> {
  const p = reply.payload
  if (reply.tool === 'add_student') {
    const groupName = await fetchGroupName(teacherId, str(p.group_id))
    const lines: ProposalLine[] = [
      { label: t('assistant.fieldName'), value: str(p.name) },
      { label: t('assistant.fieldGroup'), value: groupName ?? str(p.group_id) },
    ]
    // (D140) مطابقة مش حرفية بتتعرض كاستبدال صريح قبل التأكيد
    const recovered = str(p.group_recovered_from)
    if (recovered) {
      lines.unshift({
        label: t('assistant.fieldGroup'),
        value: t('assistant.groupRecoveredLine', {
          written: recovered,
          resolved: groupName ?? str(p.group_id),
        }),
      })
    }
    if (str(p.phone)) lines.push({ label: t('assistant.fieldPhone'), value: str(p.phone) })
    if (str(p.grade)) lines.push({ label: t('assistant.fieldGrade'), value: str(p.grade) })
    return { title: t('assistant.proposalAddStudent'), lines }
  }
  if (reply.tool === 'set_homework') {
    const [studentName, session] = await Promise.all([
      fetchStudentName(teacherId, str(p.student_id)),
      fetchSessionLabel(teacherId, str(p.session_id)),
    ])
    return {
      title:
        p.done === true
          ? t('assistant.proposalSetHomeworkDone')
          : t('assistant.proposalSetHomeworkMissing'),
      lines: [
        { label: t('assistant.fieldStudent'), value: studentName ?? str(p.student_id) },
        { label: t('assistant.fieldSession'), value: session?.date ?? str(p.session_id) },
      ],
    }
  }
  if (reply.tool === 'generate_sessions') {
    const groupName = await fetchGroupName(teacherId, str(p.group_id))
    return {
      title: t('assistant.proposalGenerateSessions', { month: str(p.month) }),
      lines: [
        { label: t('assistant.fieldGroup'), value: groupName ?? str(p.group_id) },
        { label: t('assistant.fieldMonth'), value: str(p.month) },
      ],
    }
  }
  if (reply.tool === 'batch_actions') {
    // إجراء مجمّع: سطر لكل خطوة بترتيب التنفيذ — اسم الإجراء قيمةً
    // وتفصيله (طالب/مجموعة/شهر) في نفس السطر، بأسماء محلولة كالباقي
    const steps = Array.isArray(p.steps) ? p.steps : []
    const lines: ProposalLine[] = []
    for (const s of steps) {
      if (!isRecord(s) || !isRecord(s.payload)) continue
      const sp = s.payload
      if (s.tool === 'add_student') {
        const groupName = await fetchGroupName(teacherId, str(sp.group_id))
        lines.push({
          label: t('assistant.proposalAddStudent'),
          value: `${str(sp.name)} — ${groupName ?? str(sp.group_id)}`,
        })
      } else if (s.tool === 'generate_sessions') {
        const groupName = await fetchGroupName(teacherId, str(sp.group_id))
        lines.push({
          label: t('assistant.proposalGenerateSessions', { month: str(sp.month) }),
          value: groupName ?? str(sp.group_id),
        })
      } else if (s.tool === 'set_homework') {
        const studentName = await fetchStudentName(teacherId, str(sp.student_id))
        lines.push({
          label:
            sp.done === true
              ? t('assistant.proposalSetHomeworkDone')
              : t('assistant.proposalSetHomeworkMissing'),
          value: studentName ?? str(sp.student_id),
        })
      }
    }
    // الخطوات المُتخطّاة عند التخطيط (حزمة جزئية آمنة): سطر تصريح
    // لكل مُتخطّى بسببِه — البطاقة لا تدّعي اكتمالاً غير موجود
    const skipped = Array.isArray(p.skipped) ? p.skipped : []
    for (const sk of skipped) {
      if (!isRecord(sk)) continue
      lines.push({
        label: t('assistant.batchSkippedLabel'),
        value: `${batchToolLabel(str(sk.tool))} — ${str(sk.reason)}`,
      })
    }
    return { title: t('assistant.proposalBatch'), lines }
  }
  if (reply.tool === 'create_alert_rule') {
    return {
      title: t('assistant.proposalAlertRule'),
      lines: [
        {
          label: t('assistant.fieldCondition'),
          value: t('assistant.alertConditionAbsence', { count: num(p.min_absences) }),
        },
      ],
    }
  }
  if (reply.tool === 'delete_alert_rule') {
    const min = num(p.min_absences)
    return {
      title: t('assistant.proposalDeleteAlertRule'),
      lines: [
        {
          label: t('assistant.fieldCondition'),
          value:
            min === 0
              ? t('assistant.alertDeleteAll')
              : t('assistant.alertConditionAbsence', { count: min }),
        },
      ],
    }
  }
  if (reply.tool === 'create_reminder') {
    return {
      title: t('assistant.proposalReminder'),
      lines: [
        { label: t('assistant.fieldNote'), value: str(p.note) },
        { label: t('assistant.fieldDueDate'), value: str(p.due_date) },
      ],
    }
  }
  if (reply.tool === 'memory_remember') {
    return {
      title: t('assistant.proposalMemRemember'),
      lines: [
        { label: t('assistant.fieldMemKey'), value: str(p.mem_key) },
        { label: t('assistant.fieldMemValue'), value: str(p.mem_value) },
      ],
    }
  }
  if (reply.tool === 'memory_forget') {
    return {
      title: t('assistant.proposalMemForget'),
      lines: [
        { label: t('assistant.fieldMemKey'), value: str(p.mem_key) || t('assistant.memForgetAll') },
      ],
    }
  }
  return {
    title: reply.tool,
    lines: Object.entries(p).map(([k, v]) => ({ label: k, value: String(v) })),
  }
}

function MatrixGroup({
  title,
  note,
  entries,
}: {
  title: string
  note?: string
  entries: { tool: string; description: string }[]
}) {
  return (
    <section className="mt-3">
      <p className="mt-0 mb-1 font-semibold text-[14px]">{title}</p>
      {note && <p className="text-muted text-[12.5px] mt-0 mb-1">{note}</p>}
      {entries.length > 0 && (
        <ul className="mt-0 mb-0 ps-4 text-[13.5px] flex flex-col gap-1">
          {entries.map((e) => (
            <li key={e.tool}>{e.description}</li>
          ))}
        </ul>
      )}
    </section>
  )
}

export function AssistantPage() {
  const teacher = useCurrentTeacher()
  const navigate = useNavigate()
  const qc = useQueryClient()
  const teacherId = teacher.status === 'ready' ? teacher.teacherId : ''

  const statusQ = useQuery({
    queryKey: ['assistant-status', teacherId],
    queryFn: () => fetchAssistantStatus(teacherId),
    enabled: Boolean(teacherId),
    retry: false,
  })

  // مصفوفة الصلاحيات المعلنة (مهمة 22): معلومة منشورة من الدالة نفسها
  // — تُقرأ مرة واحدة وتُعرض والمساعد مطفأ. فشلها يُخفي القسم فقط
  // (معلومة ثانوية — المحادثة لا تعتمد عليها).
  const matrixQ = useQuery({
    queryKey: ['assistant-permissions', teacherId],
    queryFn: () => fetchAssistantPermissions(teacherId),
    enabled: Boolean(teacherId),
    retry: false,
    staleTime: Infinity,
  })

  // استخدام الذكاء هذا الشهر (مهمة 22 — 0062): سطر عرض فقط. أي خطأ
  // (ومنها غياب الدالة قبل التطبيق) يُخفي السطر — بلا قيم مخترعة.
  const aiUsageQ = useQuery({
    queryKey: ['assistant-ai-usage', teacherId],
    queryFn: () => fetchAiUsage(teacherId).catch(() => null),
    enabled: Boolean(teacherId),
    retry: false,
  })

  const [messages, setMessages] = useState<ChatMessage[]>([])
  // استرجاع المحادثة بعد الـreload (عيب 2026-12-11) — مفتاح لكل مدرّس
  const chatKey = teacherId ? chatStorageKey(teacherId) : null
  const chatRestoredRef = useRef(false)
  useEffect(() => {
    if (!chatKey || chatRestoredRef.current) return
    chatRestoredRef.current = true
    const stored = loadChat<ChatMessage>(chatKey)
    if (stored.length > 0) {
      setMessages(stored)
      idRef.current = stored[stored.length - 1].id
      pinnedOnceRef.current = true
    }
  }, [chatKey])
  useEffect(() => {
    if (!chatKey || !chatRestoredRef.current) return
    saveChat(chatKey, messages)
  }, [chatKey, messages])
  // الخروج من الحساب بيمسح محادثات المساعد من الجهاز (خصوصية)
  useEffect(() => {
    if (teacher.status === 'signed-out') clearAllChats()
  }, [teacher.status])
  const startNewChat = () => {
    setMessages([])
    if (chatKey) clearChat(chatKey)
  }
  const [input, setInput] = useState('')
  const [busy, setBusy] = useState(false)
  const [confirmingId, setConfirmingId] = useState<number | null>(null)
  /** مسار «أضف طالب»: الاسم اللي كتبه المدرّس محفوظ هنا — الشاشة تحمله
   * بين الخطوات بدل الدالة اللي بلا ذاكرة محادثة (طلب المالك 2026-12-11) */
  const [addFlow, setAddFlow] = useState<
    | { step: 'name' }
    | { step: 'group'; name: string }
    | { step: 'dup'; name: string; group: { id: string; name: string } }
    | { step: 'editName'; student: StudentRow; groupName: string | null }
    | null
  >(null)
  const [matrixOpen, setMatrixOpen] = useState(false)
  const idRef = useRef(0)
  const stopRequestedRef = useRef(false)
  const bottomRef = useRef<HTMLDivElement | null>(null)
  const pinnedOnceRef = useRef(false)
  // تثبيت الملّحن على حافة لوحة المفاتيح (MR-D74): الملّحن مثبّت
  // (fixed) خارج تدفق الرسائل تحت lg، والخطاف يكتب إزاحته السفلية
  // على العقدة مباشرة من visualViewport بلا حالة React (انظر
  // الخطاف — #235 أبقاه sticky داخل التدفق وحرّكه بحالة React
  // فدخل حلقة إزاحة مع المتصفح وقفز على الهواتف الحقيقية).
  const composerRef = useRef<HTMLDivElement | null>(null)
  useKeyboardComposerPin(composerRef)

  const nextId = () => ++idRef.current
  const push = (msg: ChatMessage) => setMessages((prev) => [...prev, msg])

  // تثبيت العرض على أحدث رسالة (3A-949): أول تثبيت فوري (المحادثة
  // تفتح على آخر رسالة بلا تمرير متحرك)، وبعده تمرير ناعم مع كل
  // رسالة مرسلة أو رد وارد أو تغيّر حالة الشغل.
  useEffect(() => {
    if (messages.length === 0 && !busy) return
    bottomRef.current?.scrollIntoView({
      behavior: pinnedOnceRef.current ? 'smooth' : 'auto',
      block: 'end',
    })
    pinnedOnceRef.current = true
  }, [messages.length, busy])

  if (teacher.status === 'loading') return <LoadingState />
  if (teacher.status === 'signed-out') return <SignInRequired />
  if (teacher.status === 'no-teacher') return <NoTeacherProfile />

  const status = statusQ.data ?? null
  // أفاتار المدرّس جنب رسائله: صف السنتر النشط (الصورة)
  const teacherRow = teacher.teacher ?? teacher.ownTeacher
  const userPhoto = teacherRow?.avatar_url ?? null
  // الوضع الحتمي (3A-924) يعمل بلا مفتاح: الحالة تقول needs_key=false
  const chatReady = Boolean(status?.enabled && (status?.has_key || !status?.needs_key))
  const matrix = matrixQ.data ?? null
  const aiUsage = aiUsageQ.data ?? null
  const aiUsageText = aiUsage
    ? aiUsage.limit === null
      ? t('assistant.aiUsageUnlimited', { used: aiUsage.used })
      : t('assistant.aiUsageLine', { used: aiUsage.used, limit: aiUsage.limit })
    : null
  const aiAtLimit =
    aiUsage !== null && aiUsage.limit !== null && aiUsage.used >= aiUsage.limit
  // تصنيف خطأ الحالة مرة واحدة للعرض: 503 → بطاقة «مطفأ» الصريحة،
  // 401 → جلسة منتهية وزر إعادة دخول، فشل وصول (بلا سياق) → شبكة،
  // غيرهما → عطل خدمة المساعد — والشبكة/الخدمة معهما زر إعادة محاولة
  // فعلي. لا رسالة عامة في أي حالة.
  const statusErrKind = statusQ.isError ? statusErrorKind(statusQ.error) : null

  // سطر الحالة المضغوط تحت الرأس النحيف: بيجمع اللي كان متبعتر في
  // بطاقة التعريف القديمة — بيظهر منه اللي موجود بس، بفواصل بينها.
  const statusBits: ReactNode[] = []
  if (status?.planner_mode === 'deterministic') {
    statusBits.push(<span key="mode">{t('assistant.modeDeterministic')}</span>)
  }
  if (status?.key_source) {
    statusBits.push(
      <span key="key">
        {t('assistant.keySourceLabel')}:{' '}
        {status.key_source === 'platform'
          ? t('assistant.keySourcePlatform')
          : t('assistant.keySourceByok')}
      </span>,
    )
  }
  if (aiUsageText) {
    statusBits.push(
      <span key="usage">
        {aiUsageText}
        {aiAtLimit ? ` — ${t('assistant.aiUsageAtLimit')}` : ''}
      </span>,
    )
  }

  const buildHistory = (): ChatHistoryTurn[] => {
    const turns: ChatHistoryTurn[] = []
    for (const m of messages) {
      if (m.role === 'user') turns.push({ role: 'user', text: m.text })
      else if (m.kind === 'text') turns.push({ role: 'assistant', text: m.text })
    }
    return turns.slice(-10)
  }

  /** كارت التأكيد بعد الإنشاء: الاسم والمجموعة والتاريخ، ومعه «تعديل»
   * و«إضافة طالب تاني» (طلب المالك 2026-12-11) */
  const pushStudentCard = (title: string, row: StudentRow, groupName: string | null) => {
    const text = [
      title,
      `${t('assistant.fieldName')}: ${row.name}`,
      `${t('assistant.fieldGroup')}: ${groupName ?? t('assistant.addNoGroupOption')}`,
      `${t('assistant.addFieldDate')}: ${formatDateTimeAr(row.created_at)}`,
    ].join('\n')
    push({
      id: nextId(),
      role: 'assistant',
      kind: 'text',
      text,
      options: [
        flowOption('add-edit', t('assistant.addEditOption')),
        flowOption('add-another', t('assistant.addAnotherOption')),
      ],
      onPick: (message) => {
        push({ id: nextId(), role: 'user', text: message })
        if (message === t('assistant.addEditOption')) {
          setAddFlow({ step: 'editName', student: row, groupName })
          push({ id: nextId(), role: 'assistant', kind: 'text', text: t('assistant.addEditAsk') })
          return
        }
        setAddFlow({ step: 'name' })
        push({ id: nextId(), role: 'assistant', kind: 'text', text: t('assistant.addAskName') })
      },
    })
  }

  /** الخطوة الثالثة: إنشاء فعلي بنفس دالة التطبيق الذرية (0082) */
  const createStudentStep = async (
    name: string,
    group: { id: string; name: string } | null,
  ) => {
    setBusy(true)
    try {
      const row = await createStudentWithEnrollments(
        teacherId,
        {
          name,
          grade: null,
          school: null,
          phone: null,
          guardian_name: null,
          guardian_phone: null,
          level_note: null,
          paused: false,
        },
        group ? [{ group_id: group.id, price_override: null, prepaid_sessions: null }] : [],
      )
      setAddFlow(null)
      pushStudentCard(t('assistant.addCreatedTitle'), row, group?.name ?? null)
    } catch (err) {
      push({
        id: nextId(),
        role: 'assistant',
        kind: 'error',
        text: err instanceof Error ? err.message : t('assistant.errService'),
      })
    } finally {
      setBusy(false)
    }
  }

  /** الخطوة الثانية: الاسم محفوظ ← أزرار المجموعات (أو تصريح صريح لو
   * مفيش مجموعات)، وضغط المجموعة بيفحص التكرار الأول */
  const askGroupStep = async (name: string) => {
    const groups = await fetchAssistantGroups(teacherId).catch(() => [])
    setAddFlow({ step: 'group', name })
    if (groups.length === 0) {
      push({
        id: nextId(),
        role: 'assistant',
        kind: 'text',
        text: t('assistant.addNoGroups'),
        options: [
          flowOption('add-no-group', t('assistant.addNoGroupOption')),
          flowOption('add-new-group', t('assistant.addCreateGroupOption')),
        ],
        onPick: (message) => {
          push({ id: nextId(), role: 'user', text: message })
          setAddFlow(null)
          if (message === t('assistant.addCreateGroupOption')) {
            push({ id: nextId(), role: 'assistant', kind: 'text', text: t('assistant.addGoToGroups') })
            return
          }
          void pickGroupStep(name, null)
        },
      })
      return
    }
    push({
      id: nextId(),
      role: 'assistant',
      kind: 'text',
      text: t('assistant.addAskGroup', { name }),
      options: [
        ...groups.map((g) => flowOption(`add-group-${g.id}`, g.name)),
        flowOption('add-no-group', t('assistant.addNoGroupOption')),
      ],
      onPick: (message) => {
        const group = groups.find((g) => g.name === message) ?? null
        void pickGroupStep(name, group)
      },
    })
  }

  /** ضغط المجموعة: فحص تكرار الاسم في نفس المجموعة (ممنوع تكرار صامت)
   * ثم الإنشاء */
  const pickGroupStep = async (
    name: string,
    group: { id: string; name: string } | null,
  ) => {
    push({ id: nextId(), role: 'user', text: group ? group.name : t('assistant.addNoGroupOption') })
    setAddFlow(null)
    if (group) {
      setBusy(true)
      try {
        const roster = await fetchGroupRoster(teacherId, group.id)
        const target = normalizePersonName(name)
        const duplicate = roster.some(
          (row) => !row.student_paused && normalizePersonName(row.student_name) === target,
        )
        if (duplicate) {
          setAddFlow({ step: 'dup', name, group })
          push({
            id: nextId(),
            role: 'assistant',
            kind: 'text',
            text: t('assistant.addDuplicateAsk'),
            options: [
              flowOption('add-dup-yes', t('assistant.addDuplicateYes')),
              flowOption('add-dup-no', t('assistant.addDuplicateNo')),
            ],
            onPick: (message) => {
              push({ id: nextId(), role: 'user', text: message })
              setAddFlow(null)
              if (message === t('assistant.addDuplicateYes')) {
                void createStudentStep(name, group)
                return
              }
              push({ id: nextId(), role: 'assistant', kind: 'text', text: t('assistant.addCancelled') })
            },
          })
          return
        }
      } catch (err) {
        push({
          id: nextId(),
          role: 'assistant',
          kind: 'error',
          text: err instanceof Error ? err.message : t('assistant.errService'),
        })
        return
      } finally {
        setBusy(false)
      }
    }
    await createStudentStep(name, group)
  }

  /** «تعديل» بعد الإنشاء: تصحيح الاسم (حقل واحد بكتابة واحدة محروسة
   * بـ updated_at) — المجموعة تفضل زي ما هي */
  const renameStudentStep = async (
    student: StudentRow,
    groupName: string | null,
    newName: string,
  ) => {
    setBusy(true)
    try {
      const row = await updateStudent(
        teacherId,
        student.id,
        {
          name: newName,
          grade: student.grade,
          school: student.school,
          phone: student.phone,
          guardian_name: student.guardian_name,
          guardian_phone: student.guardian_phone,
          level_note: student.level_note,
          paused: student.paused,
        },
        student.updated_at,
      )
      setAddFlow(null)
      pushStudentCard(t('assistant.addEditedTitle'), row, groupName)
    } catch (err) {
      push({
        id: nextId(),
        role: 'assistant',
        kind: 'error',
        text: err instanceof Error ? err.message : t('assistant.errService'),
      })
    } finally {
      setBusy(false)
    }
  }

  const sendText = async (rawText: string) => {
    const text = rawText.trim()
    if (!text || busy || !chatReady) return
    // خطوة الاسم المفتوحة تستهلك الرسالة الحالية كاسم — والاسم يُحفظ
    // ويُستخدم، وممنوع يتقال تاني أو تتكرر نفس الجملة.
    if (addFlow?.step === 'name' && isPlausibleStudentName(text)) {
      push({ id: nextId(), role: 'user', text })
      await askGroupStep(text)
      return
    }
    if (addFlow?.step === 'editName' && isPlausibleStudentName(text)) {
      push({ id: nextId(), role: 'user', text })
      await renameStudentStep(addFlow.student, addFlow.groupName, text)
      return
    }
    // كتابة اسم المجموعة بدل ضغط زرها: تُقبل لو طابقت حرفياً
    if (addFlow?.step === 'group') {
      const groups = await fetchAssistantGroups(teacherId).catch(() => [])
      const typed = groups.find(
        (g) => normalizePersonName(g.name) === normalizePersonName(text),
      )
      if (typed) {
        await pickGroupStep(addFlow.name, typed)
        return
      }
    }
    // رسالة مش اسم ولا اختيار: المسار يتقفل والدالة ترد زي ما هي
    if (addFlow) setAddFlow(null)
    push({ id: nextId(), role: 'user', text })
    // «أضف طالب» وحدها: الخطوة الأولى بلا نداء للدالة
    if (isAddStudentTrigger(text)) {
      setAddFlow({ step: 'name' })
      push({ id: nextId(), role: 'assistant', kind: 'text', text: t('assistant.addAskName') })
      return
    }
    setBusy(true)
    stopRequestedRef.current = false
    try {
      const reply = await sendAssistantMessage(teacherId, text, buildHistory())
      if (stopRequestedRef.current) {
        // الإيقاف أثناء التشغيل: أي اقتراح وصل يُوقَف خادمياً فوراً
        if (reply.kind === 'proposed') {
          await stopAssistantRun(teacherId, reply.runId, 'stop').catch(() => {})
        }
        push({ id: nextId(), role: 'assistant', kind: 'text', text: t('assistant.stoppedMsg') })
        return
      }
      if (reply.kind === 'answered') {
        if (reply.tool === 'assistant_answer') {
          push({
            id: nextId(),
            role: 'assistant',
            kind: 'text',
            text: str(reply.result.text),
            options: reply.options,
          })
        } else {
          push({
            id: nextId(),
            role: 'assistant',
            kind: 'read',
            tool: reply.tool,
            result: reply.result,
            answerText: reply.answerText,
            fullAnswerText: reply.fullAnswerText,
            options: reply.options,
          })
        }
      } else {
        const preview = await resolveProposal(teacherId, reply)
        push({
          id: nextId(),
          role: 'assistant',
          kind: 'proposal',
          tool: reply.tool,
          runId: reply.runId,
          payloadHash: reply.payloadHash,
          expiresAt: reply.expiresAt,
          title: preview.title,
          lines: preview.lines,
          state: 'pending',
        })
      }
    } catch (err) {
      // لا نص تقني على الشاشة أبداً (عيب QA 2026-12-11): رسالة الخطأ
      // تُعرض فقط إن كانت AssistantError (رسائلها عربية مصنّفة)؛ أي
      // استثناء آخر (TypeError من طبقة النداء وغيرها) يرجع لرسالة
      // الخدمة المصممة.
      push({
        id: nextId(),
        role: 'assistant',
        kind: 'error',
        text: err instanceof AssistantError ? err.message : t('assistant.errService'),
      })
    } finally {
      setBusy(false)
    }
  }

  const handleSend = async () => {
    const text = input.trim()
    if (!text || busy || !chatReady) return
    setInput('')
    await sendText(text)
  }

  /** قالب جاهز في صندوق الكتابة (إضافة طالب/توليد حصص) — يحرّره المدرّس ثم يرسل */
  const prefillComposer = (text: string) => {
    setInput(text)
  }

  const setProposalState = (id: number, state: ProposalState) =>
    setMessages((prev) =>
      prev.map((m) =>
        m.id === id && m.role === 'assistant' && m.kind === 'proposal'
          ? { ...m, state }
          : m,
      ),
    )

  const handleConfirm = async (msg: Extract<ChatMessage, { kind: 'proposal' }>) => {
    setConfirmingId(msg.id)
    try {
      const { result, options } = await confirmAssistantProposal(teacherId, msg.runId, msg.payloadHash)
      setProposalState(msg.id, 'executed')
      // حفظ ذاكرة (0131): فقاعة بما اتحفظ فعلاً + زر «انسَ ده» اللي
      // بترجعه الدالة مع نتيجة التنفيذ — استثناء كتوليد الحصص لأن
      // الفقاعة تحمل معلومة (نص البند) لا يعرضها سطر حالة البطاقة.
      if (msg.tool === 'memory_remember') {
        push({
          id: nextId(),
          role: 'assistant',
          kind: 'text',
          text: t('assistant.memSavedMsg', { value: str(result.mem_value) }),
          ...(options.length > 0 ? { options } : {}),
        })
      }
      // لا فقاعة «اتنفذ بنجاح» منفصلة: البطاقة تنكمش لسطر الحالة بنفس
      // النص (نفس إصلاح تكرار رسالة الإلغاء). الاستثناء الوحيد:
      // توليد الحصص — فقرته تحمل معلومة زائدة (عدد الحصص المنشأة)
      // لا يعرضها سطر حالة البطاقة.
      if (msg.tool === 'add_student') {
        await invalidatePrefixes(qc, [
          ...INVALIDATION_SETS.students,
          ...INVALIDATION_SETS.groups,
        ])
      } else if (msg.tool === 'set_homework') {
        await invalidatePrefixes(qc, [...INVALIDATION_SETS.attendance])
      } else if (msg.tool === 'generate_sessions') {
        await invalidatePrefixes(qc, [...INVALIDATION_SETS.schedule])
        // نتيجة صفر ليست نجاحاً (عيب QA 2026-12-11): التوليد كان يقول
        // «اتنفذ» بينما لم تُنشأ ولا حصة — الشهر عدّى أو المجموعة بلا
        // مواعيد. الرسالة تصرّح بذلك بدل «تم».
        const createdCount = num(result.created)
        push({
          id: nextId(),
          role: 'assistant',
          kind: 'text',
          text:
            createdCount > 0
              ? t('assistant.executedCreated', { count: createdCount })
              : t('assistant.executedCreatedNone'),
        })
      } else if (msg.tool === 'batch_actions') {
        // الحزمة قد تلمس أي مجال — إبطال شامل لمجموعات الكاش الأربع
        await invalidatePrefixes(qc, [
          ...INVALIDATION_SETS.students,
          ...INVALIDATION_SETS.groups,
          ...INVALIDATION_SETS.schedule,
          ...INVALIDATION_SETS.attendance,
        ])
        // تنفيذ جزئي عند التأكيد (كيان مات بعد الاقتراح): فقاعة
        // تصريح بما نُفّذ وما تُخطّي ولماذا — لا نجاح صامت أبداً
        const skippedSteps = recs(result.skipped)
        if (skippedSteps.length > 0) {
          const doneCount = recs(result.steps).length
          const detail = skippedSteps
            .map((s) => `• ${batchToolLabel(str(s.tool))}: ${str(s.reason)}`)
            .join('\n')
          push({
            id: nextId(),
            role: 'assistant',
            kind: 'text',
            text: `${t('assistant.batchPartialMsg', {
              done: doneCount,
              skipped: skippedSteps.length,
            })}\n${detail}`,
          })
        }
      }
    } catch (err) {
      setProposalState(msg.id, 'failed')
      push({
        id: nextId(),
        role: 'assistant',
        kind: 'error',
        text:
          err instanceof AssistantError && err.status === 409
            ? t('assistant.errConflict')
            : t('assistant.failedMsg'),
      })
    } finally {
      setConfirmingId(null)
    }
  }

  const handleCancelProposal = async (
    msg: Extract<ChatMessage, { kind: 'proposal' }>,
    mode: 'stop' | 'cancel',
  ) => {
    try {
      await stopAssistantRun(teacherId, msg.runId, mode)
    } catch {
      // البطاقة تُقفل محلياً على أي حال — الخادم يرفض تأكيدها بعد انتهائها
    }
    // لا فقاعة نص منفصلة بنفس الرسالة: البطاقة نفسها تنكمش لسطر حالة
    // يعرض «اتلغى/اتوقف» — فقاعة ثانية كانت تكرّر الرسالة حرفياً
    // مرتين على الشاشة (عيب حي من اختبار المالك 2026-12-04).
    setProposalState(msg.id, mode === 'stop' ? 'stopped' : 'cancelled')
  }

  return (
    <div className="chat-bg flex flex-col gap-3 max-w-[720px] mx-auto w-full min-w-0">
      <FeatureIntro featureId="assistant-deterministic" />
      {/* رأس نحيف: عنوان + سطر حالة مضغوط واحد — بلا بطاقة تعريف */}
      <div className="min-w-0">
        <h2 className="type-section mt-0 mb-0 flex items-center gap-2">
          <Sparkles size={22} className="text-primary" /> {t('assistant.title')}
        </h2>
        {statusBits.length > 0 && (
          <p className="text-muted text-[13px] mt-1 mb-0">
            {statusBits.map((bit, i) => (
              <Fragment key={i}>
                {i > 0 && <span aria-hidden="true"> · </span>}
                {bit}
              </Fragment>
            ))}
          </p>
        )}
      </div>

      {/* كشف الصلاحيات المعلنة: المحتوى حرفي كما هو منشور، مطوي
          افتراضياً وراء صف بيفتح في مكانه — فشل الجلب بيخفي الصف
          كله (قسم ثانوي، المحادثة لا تعتمد عليه) */}
      {matrix && (
        <div className="min-w-0">
          <button
            type="button"
            aria-expanded={matrixOpen}
            onClick={() => setMatrixOpen((open) => !open)}
            className="flex w-full items-center gap-2 text-start cursor-pointer py-1"
          >
            <ChevronDown
              size={16}
              className={`text-muted shrink-0 transition-transform ${matrixOpen ? 'rotate-180' : ''}`}
            />
            <span className="font-semibold text-[14.5px]">{t('assistant.matrixTitle')}</span>
          </button>
          {matrixOpen && (
            <div>
              <p className="text-muted text-[13.5px] mt-1 mb-0">{t('assistant.intro')}</p>
              <p className="text-muted text-[13.5px] mt-2 mb-0">{t('assistant.matrixIntro')}</p>
              {matrix.reads.length === 0 && matrix.confirm.length === 0 ? (
                <p className="text-muted text-[13.5px] mt-2 mb-0">{t('assistant.matrixEmpty')}</p>
              ) : (
                <>
                  <MatrixGroup title={t('assistant.matrixReads')} entries={matrix.reads} />
                  <MatrixGroup
                    title={t('assistant.matrixDirect')}
                    note={t('assistant.matrixDirectNote')}
                    entries={[]}
                  />
                  <MatrixGroup title={t('assistant.matrixConfirm')} entries={matrix.confirm} />
                </>
              )}
            </div>
          )}
        </div>
      )}

      {/* لينك بوت مستر على تليجرام (طلب المالك 2026-12-11): عنصر واضح
          تحت «صلاحيات المساعد» بيفتح البوت — بنفس لغة صفوف الشاشة
          (بطاقة بظلّ القشرة)، بلا أي تغيير في الهوية أو الألوان. */}
      <a
        href="https://t.me/MisterTeacherBot"
        target="_blank"
        rel="noopener noreferrer"
        className="flex items-center gap-2.5 rounded-2xl bg-card shadow-card px-3 py-2.5 no-underline text-text transition hover:opacity-90 active:scale-[0.99]"
      >
        <Send size={18} className="text-primary shrink-0 rtl:-scale-x-100" />
        <span className="min-w-0">
          <span className="block font-semibold text-[14.5px]">{t('assistant.botLinkName')}</span>
          <span className="block text-muted text-[12.5px]">
            {t('assistant.botLinkHandle')}
          </span>
        </span>
        <ExternalLink size={15} className="ms-auto text-muted shrink-0" />
      </a>

      {statusQ.isLoading && (
        <p className="text-muted text-[13.5px] min-w-0">{t('assistant.loadingStatus')}</p>
      )}
      {statusQ.isError &&
        (statusErrKind === 'disabled' ? (
          <Card className="min-w-0">
            <p className="mt-0 mb-1 font-semibold text-[15px]">{t('assistant.disabledTitle')}</p>
            <p className="text-muted text-[13.5px] mt-0 mb-0">{t('assistant.disabledBody')}</p>
          </Card>
        ) : statusErrKind === 'session' ? (
          <div
            className="text-[13.5px] bg-soft rounded-xl px-3 py-2 min-w-0 flex flex-wrap items-center gap-2"
            role="alert"
          >
            <span className="flex-1 min-w-0">{t('assistant.errSession')}</span>
            <Button size="sm" variant="soft" onClick={() => navigate('/login')}>
              {t('assistant.errSessionCta')}
            </Button>
          </div>
        ) : (
          <div
            className="text-[13.5px] bg-soft rounded-xl px-3 py-2 min-w-0 flex flex-wrap items-center gap-2"
            role="alert"
          >
            <span className="flex-1 min-w-0">
              {statusErrKind === 'network'
                ? t('assistant.errNetwork')
                : t('assistant.errService')}
            </span>
            <Button
              size="sm"
              variant="soft"
              disabled={statusQ.isFetching}
              onClick={() => void statusQ.refetch()}
            >
              {t('common.retry')}
            </Button>
          </div>
        ))}
      {status && !status.enabled && (
        <Card className="min-w-0">
          <p className="mt-0 mb-1 font-semibold text-[15px]">{t('assistant.disabledTitle')}</p>
          <p className="text-muted text-[13.5px] mt-0 mb-0">{t('assistant.disabledBody')}</p>
        </Card>
      )}
      {/* بطاقة «من غير مفتاح» اتشالت نهائياً من جهة العميل (بند مالك
          2026-12-01 رقم ⑥-أ): المساعد بيشتغل للعميل بالوضع الحتمي/
          مفتاح المنصة، وكارت «أضف مفتاحك» ممنوع يظهر للعميل أبداً —
          حتى لو رجع نشر قديم للدالة needs_key=true. إعداد المفتاح
          الشخصي نفسه مخفي في v1 (lib/v1Hidden) ومساره بيردّ للإعدادات. */}

      <div className="flex flex-col gap-2 min-w-0">
        {/* حالة الفراغ (بيت المساعد): تحية قصيرة + الاقتراحات — وبتختفي
            نهائياً مع أول رسالة؛ المحادثة بعدها رسائل بس */}
        {messages.length > 0 && (
          <div className="flex justify-end">
            <button
              type="button"
              onClick={startNewChat}
              disabled={busy}
              className="rounded-full border border-line bg-surface px-3 py-1 text-[12.5px] text-muted hover:text-ink disabled:opacity-50"
            >
              {t('assistant.newChat')}
            </button>
          </div>
        )}
        {messages.length === 0 && chatReady && (
          <>
            <p className="text-muted text-[13.5px] mt-0 mb-0">{t('assistant.emptyState')}</p>
            <AssistantQuickActions
              teacherId={teacherId}
              disabled={busy}
              onSend={(text) => void sendText(text)}
              onPrefill={prefillComposer}
            />
          </>
        )}
        {messages.map((m) => {
          if (m.role === 'user') {
            return (
              <div key={m.id} className="self-start max-w-[92%] flex items-start gap-2">
                <UserAvatar photoUrl={userPhoto} />
                <div className="bg-soft rounded-2xl px-3 py-2 text-[14.5px] min-w-0">
                  {m.text}
                </div>
              </div>
            )
          }
          if (m.kind === 'text') {
            // الخيارات السريعة تُعرض تحت أحدث رد فقط (هي موجّه الخطوة
            // الجاية) — الردود الأقدم تبقى نصاً نظيفاً في السجل
            const showOptions =
              m.id === messages[messages.length - 1]?.id &&
              !busy &&
              (m.options?.length ?? 0) > 0
            return (
              <div key={m.id} className="self-end max-w-[92%] flex items-start gap-2">
                <div className="min-w-0">
                  <div className="bg-card shadow-card rounded-2xl px-3 py-2 min-w-0">
                    <p className="mt-0 mb-0 text-[14.5px] whitespace-pre-wrap">{m.text}</p>
                  </div>
                  {showOptions && m.options && (
                    <ReplyOptions
                      options={m.options}
                      onPick={m.onPick ?? ((message) => void sendText(message))}
                    />
                  )}
                </div>
                <AssistantAvatar />
              </div>
            )
          }
          if (m.kind === 'error') {
            return (
              <div key={m.id} className="self-end max-w-[92%] flex items-start gap-2">
                <p
                  className="text-[13.5px] bg-soft rounded-xl px-3 py-2 mt-0 mb-0 min-w-0"
                  role="alert"
                >
                  {m.text}
                </p>
                <AssistantAvatar />
              </div>
            )
          }
          if (m.kind === 'read') {
            // خيارات المتابعة تحت أحدث نتيجة قراءة فقط (نفس قاعدة
            // الردود النصية) — النتائج الأقدم تبقى نظيفة في السجل
            const showOptions =
              m.id === messages[messages.length - 1]?.id &&
              !busy &&
              (m.options?.length ?? 0) > 0
            return (
              <div key={m.id} className="self-end max-w-[92%] flex items-start gap-2">
                <div className="min-w-0">
                  <div className="bg-card shadow-card rounded-2xl px-3 py-2 min-w-0">
                    <ReadResult
                      tool={m.tool}
                      result={m.result}
                      answerText={m.answerText}
                      fullAnswerText={m.fullAnswerText}
                    />
                    <ResultBars tool={m.tool} result={m.result} />
                    <ReadActions
                      text={readShareText(m.result, m.answerText, m.fullAnswerText)}
                    />
                  </div>
                  {showOptions && m.options && (
                    <ReplyOptions
                      options={m.options}
                      onPick={(message) => void sendText(message)}
                    />
                  )}
                </div>
                <AssistantAvatar />
              </div>
            )
          }
          // فقاعة اقتراح كتابة: مميزة بصرياً (حدّ بلون الأساسي) لأنها
          // بوابة تأكيد أمان — وبعد الحسم بتنكمش لسطر حالة واحد.
          if (m.state !== 'pending') {
            return (
              <div key={m.id} className="self-end max-w-[92%] flex items-start gap-2">
                <p className="text-muted text-[13px] bg-soft rounded-xl px-3 py-2 mt-0 mb-0 min-w-0">
                  {m.state === 'executed'
                    ? t('assistant.executedMsg')
                    : m.state === 'cancelled'
                      ? t('assistant.cancelledMsg')
                      : m.state === 'stopped'
                        ? t('assistant.stoppedMsg')
                        : t('assistant.failedMsg')}
                </p>
                <AssistantAvatar />
              </div>
            )
          }
          return (
            <div key={m.id} className="self-end w-full max-w-[92%] flex items-start gap-2">
              <div className="flex-1 min-w-0 bg-primary/5 shadow-card rounded-2xl px-3 py-2">
              <p className="mt-0 mb-2 font-semibold text-[14.5px] flex items-center gap-2">
                <Sparkles size={16} className="text-primary shrink-0" />
                {t('assistant.proposalTitle')}
              </p>
              <p className="mt-0 mb-2 text-[14.5px]">{m.title}</p>
              <dl className="grid gap-1 mt-0 mb-3">
                {m.lines.map((line, i) => (
                  <div key={i} className="flex gap-2 text-[13.5px]">
                    <dt className="text-muted shrink-0">{line.label}:</dt>
                    <dd className="mt-0 mb-0 font-medium">{line.value}</dd>
                  </div>
                ))}
              </dl>
              <div className="flex flex-wrap gap-2">
                <Button
                  size="sm"
                  onClick={() => void handleConfirm(m)}
                  disabled={confirmingId === m.id}
                >
                  <Check size={16} />
                  {confirmingId === m.id
                    ? t('assistant.confirming')
                    : t('assistant.confirm')}
                </Button>
                <Button
                  size="sm"
                  variant="ghost"
                  onClick={() => void handleCancelProposal(m, 'cancel')}
                  disabled={confirmingId === m.id}
                >
                  <X size={16} />
                  {t('assistant.cancel')}
                </Button>
                <Button
                  size="sm"
                  variant="ghost"
                  onClick={() => void handleCancelProposal(m, 'stop')}
                  disabled={confirmingId === m.id}
                >
                  <Square size={14} />
                  {t('assistant.stop')}
                </Button>
              </div>
              {m.expiresAt && (
                <p className="text-muted text-[12px] mt-2 mb-0">
                  {t('assistant.proposalExpires', {
                    time: formatDateTimeAr(m.expiresAt),
                  })}
                </p>
              )}
              </div>
              <AssistantAvatar />
            </div>
          )
        })}
        {busy && <TypingBubble />}
        {/* حاجز حجز مكان الملّحن في التدفق على الموبايل: الملّحن نفسه
            مثبّت (fixed) خارج التدفق تحت lg حتى لا تحكم موضعه حالة
            التمرير، وهذا الحاجز بنفس ارتفاعه (~64px) يبقي آخر رسالة
            ظاهرة فوقه عند نهاية التمرير كما كان وهو داخل التدفق. */}
        {chatReady && <div aria-hidden="true" className="h-[64px] shrink-0 lg:hidden" />}
        <div ref={bottomRef} />
        {/* شريط إدخال المحادثة (3A-949): صندوق الكتابة في بطاقة
            إدخال واحدة. على الديسكتوب لاصق (sticky) داخل التدفق
            كما صُمم أصلًا. وعلى الموبايل مثبّت (fixed) خارج التدفق
            فوق شريط التبويبات بنفس الإزاحة المصممة ومحاذيًا لعمود
            المحادثة (720px + حشوة الصفحة)، وحين تفتح لوحة المفاتيح
            يرفعه خطاف useKeyboardComposerPin إلى حافتها العليا
            مباشرة (MR-D74) فلا يتحرك أثناء الكتابة. */}
        {chatReady && (
          <div
            ref={composerRef}
            data-testid="assistant-composer"
            className="sticky max-lg:fixed max-lg:inset-x-0 max-lg:mx-auto max-lg:w-full max-lg:max-w-[752px] max-lg:px-4 bottom-[calc(88px+env(safe-area-inset-bottom,0px))] lg:bottom-4 z-10 flex flex-col gap-2 bg-bg pt-1"
          >
            {/* ملّحن عائم عصري (طلب مالك 2026-12-03، وتنقيح مالك
                2026-12-04 من لقطة الديمو الجديد: بلا حدّ خالص وأصغر —
                «شكل أنضف وأصغر»): كبسولة مرفوعة بظلّ القشرة وحدها،
                الحقل مدمج فيها، وزرّ الإرسال دائرة أيقونة بلون العلامة
                تنعكس في RTL. تركيز الحقل بيحلّق الشريط بس من غير حدّ.
                الارتفاع الكلي بقى ~64px وحاجز الحجز فوقه اتظبط عليه،
                وسلوك الإرسال/الإيقاف حرفي كما هو. */}
            <div className="bg-card shadow-raised rounded-full p-1.5 transition focus-within:bg-soft/70">
              <div className="flex items-center gap-2">
                <div className="grow">
                  <input
                    value={input}
                    onChange={(e) => setInput(e.target.value)}
                    onKeyDown={(e) => {
                      if (e.key === 'Enter') {
                        e.preventDefault()
                        void handleSend()
                      }
                    }}
                    placeholder={t('assistant.inputPlaceholder')}
                    aria-label={t('assistant.inputPlaceholder')}
                    className="w-full bg-transparent border-none rounded-full ps-3 pe-1 min-h-[44px] text-text text-[15px] leading-[1.6] outline-none assistant-composer-input placeholder:text-muted"
                    style={{ outline: 'none' }}
                  />
                </div>
                {busy ? (
                  <button
                    type="button"
                    aria-label={t('assistant.stop')}
                    onClick={() => {
                      stopRequestedRef.current = true
                    }}
                    className="shrink-0 inline-flex items-center justify-center w-10 h-10 rounded-full bg-bad text-on-status cursor-pointer transition hover:opacity-90 active:scale-95"
                  >
                    <Square size={16} />
                  </button>
                ) : (
                  <button
                    type="button"
                    aria-label={t('assistant.send')}
                    onClick={() => void handleSend()}
                    disabled={!input.trim()}
                    className="shrink-0 inline-flex items-center justify-center w-10 h-10 rounded-full bg-primary text-on-primary cursor-pointer transition hover:bg-primary-d active:scale-95 disabled:opacity-40 disabled:cursor-not-allowed disabled:hover:bg-primary disabled:active:scale-100"
                  >
                    <Send size={18} className="rtl:-scale-x-100" />
                  </button>
                )}
              </div>
            </div>
          </div>
        )}
      </div>
    </div>
  )
}
