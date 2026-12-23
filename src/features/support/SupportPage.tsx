import { useRef, useState } from 'react'
import { useQueryClient } from '@tanstack/react-query'
import {
  ChevronLeft,
  LifeBuoy,
  MessageSquarePlus,
  MessageSquareText,
  Plus,
  Send,
  X,
} from 'lucide-react'
import { t } from '../../i18n'
import { Button } from '../../components/ui/Button'
import { Card } from '../../components/ui/Card'
import { EmptyState } from '../../components/ui/EmptyState'
import { Field, FieldError, TextArea, TextInput } from '../../components/ui/form'
import { PullToRefresh } from '../../components/ui/PullToRefresh'
import {
  ErrorState,
  LoadingState,
  NoTeacherProfile,
  SignInRequired,
} from '../../components/ui/states'
import { useToast } from '../../components/ui/toast'
import { useCurrentTeacher } from '../../hooks/useCurrentTeacher'
import { invalidatePrefixes } from '../../lib/invalidate'
import { readComposerOpen, writeComposerOpen } from '../../lib/composerState'
import { formatDateTimeLabel } from '../schedule/api'
import { ticketStatusLabel, type SupportTicket, type TicketStatus } from './api'
import {
  SUPPORT,
  useMyTickets,
  useReplyToTicket,
  useSubmitSupportTicket,
  useTicketThread,
} from './hooks'
import { FeedbackSection } from '../feedback/FeedbackSection'
import { FeatureIntro } from '../newFeatures/FeatureIntro'

const STATUS_BADGE: Record<TicketStatus, string> = {
  new: 'bg-warn/15 text-warn-text',
  in_progress: 'bg-soft text-muted',
  waiting_teacher: 'bg-warn/15 text-warn-text',
  closed: 'bg-ok-soft text-ok-text',
}

/** مفتاح حالة مربّع التذكرة (sessionStorage) */
const COMPOSER_KEY = 'support-ticket'

/**
 * الدعم الفني لطرف المدرس (مهمة 23 — 0065): فتح تذكرة + قائمة
 * تذاكر الحساب + خيط الردود مع إدارة المنصة. حتى تطبيق 0065 تعرض
 * «قريباً» مصممة (لا خطأ خام — قاعدة مالك 2026-11-26).
 */
/**
 * الدعم الفني لطرف المدرس (مهمة 23 — 0065): فتح تذكرة + قائمة
 * تذاكر الحساب + خيط الردود مع إدارة المنصة. حتى تطبيق 0065 تعرض
 * «قريباً» مصممة (لا خطأ خام — قاعدة مالك 2026-11-26).
 *
 * مربّع التذكرة مقفول افتراضياً (شكوى المالك 2026-12-13: «واخد الشاشة
 * كلها») — صفّ سطر واحد يتفتح بلمسة أو بالكتابة، ويتقفل تلقائياً لو
 * اتفضّى وفقد التركيز، فترجع المساحة لقائمة الرسائل. الحالة للجلسة.
 */
export function SupportPage() {
  const teacher = useCurrentTeacher()
  const toast = useToast()
  const qc = useQueryClient()
  const [subject, setSubject] = useState('')
  const [body, setBody] = useState('')
  const [subjectError, setSubjectError] = useState<string | null>(null)
  const [bodyError, setBodyError] = useState<string | null>(null)
  const [composerOpen, setComposerOpen] = useState(() =>
    readComposerOpen(COMPOSER_KEY),
  )

  const setComposer = (open: boolean) => {
    setComposerOpen(open)
    writeComposerOpen(COMPOSER_KEY, open)
  }

  /** فتح الفورم — الكارت المقفول هو نقطة الفتح الوحيدة */
  const openComposer = () => {
    setComposer(true)
  }

  /** يتقفل تلقائياً لو خرج التركيز من المربّع وهو فاضي */
  const collapseIfEmpty = () => {
    if (subject.trim() === '' && body.trim() === '') setComposer(false)
  }

  const teacherId = teacher.status === 'ready' ? teacher.teacherId : undefined
  const isOwner = teacher.status === 'ready' && teacher.role === 'owner'
  const listQ = useMyTickets(teacherId, teacher.status === 'ready')
  const submit = useSubmitSupportTicket(teacherId ?? '')

  if (teacher.status === 'loading') return <LoadingState />
  if (teacher.status === 'signed-out') return <SignInRequired />
  if (teacher.status === 'no-teacher') return <NoTeacherProfile />

  const items = listQ.data ?? []

  const onSend = () => {
    const s = subject.trim()
    const b = body.trim()
    setSubjectError(s === '' ? t('support.subjectRequired') : null)
    setBodyError(b === '' ? t('support.bodyRequired') : null)
    if (s === '' || b === '') return
    submit.mutate(
      { subject: s, body: b },
      {
        onSuccess: () => {
          setSubject('')
          setBody('')
          setComposer(false)
          toast(t('support.ticketSentToast'))
        },
        onError: () => toast(t('support.ticketSendError')),
      },
    )
  }

  return (
    <PullToRefresh onRefresh={() => invalidatePrefixes(qc, [SUPPORT])}>
      <div>
        <FeatureIntro featureId="support-tickets" />
        <p className="text-muted text-[13.5px] leading-[1.8] mb-3 mt-0 rise-in">
          {t('support.ticketsIntro')}
        </p>

        {listQ.data === null ? (
          <Card>
            <EmptyState
              icon={LifeBuoy}
              title={t('support.ticketsComingSoonTitle')}
              hint={t('support.ticketsComingSoonHint')}
            />
          </Card>
        ) : (
          <>
            {composerOpen ? (
              /* الحالة المفتوحة: فورم واضح بعنوان وحدود وزر إغلاق */
              <Card
                className="rise-in mb-4 border-primary/40"
                style={{ animationDelay: '35ms' }}
                onBlur={collapseIfEmpty}
              >
                <div className="flex items-center gap-2 mb-3">
                  <span className="h-8 w-8 shrink-0 rounded-full bg-primary/10 text-primary flex items-center justify-center">
                    <Plus size={18} />
                  </span>
                  <h2 className="text-[15px] font-bold m-0 flex-1">
                    {t('support.newTicketTitle')}
                  </h2>
                  <button
                    type="button"
                    onClick={() => setComposer(false)}
                    aria-label={t('common.close')}
                    title={t('common.close')}
                    className="h-8 w-8 shrink-0 rounded-full bg-soft text-muted border-0 cursor-pointer flex items-center justify-center"
                  >
                    <X size={17} />
                  </button>
                </div>
                <Field label={t('support.subjectLabel')} error={subjectError}>
                  <TextInput
                    value={subject}
                    onChange={(e) => setSubject(e.target.value)}
                    placeholder={t('support.subjectPlaceholder')}
                    maxLength={200}
                  />
                </Field>
                <Field label={t('support.bodyLabel')} error={bodyError}>
                  <TextArea
                    value={body}
                    onChange={(e) => setBody(e.target.value)}
                    placeholder={t('support.bodyPlaceholder')}
                    maxLength={4000}
                    rows={4}
                  />
                </Field>
                <div className="flex">
                  <Button onClick={onSend} disabled={submit.isPending}>
                    {t('support.sendTicket')}
                  </Button>
                </div>
              </Card>
            ) : (
              /* الحالة المقفولة: إجراء (action) لا حقل كتابة — كارت بزر (+)
                 بلا أيقونة إرسال، حتى لا يتشابه مع حقل الرد */
              <button
                type="button"
                onClick={() => openComposer()}
                className="rise-in mb-4 w-full flex items-center gap-3 rounded-2xl border border-dashed border-border-interactive bg-soft px-4 py-3 text-start text-text cursor-pointer hover:border-primary transition-colors"
              >
                <span className="h-10 w-10 shrink-0 rounded-full bg-primary text-on-primary flex items-center justify-center">
                  <Plus size={20} />
                </span>
                <span className="flex-1 min-w-0 font-bold text-[14.5px]">
                  {t('support.newTicketTitle')}
                </span>
                <ChevronLeft size={18} className="text-muted shrink-0" />
              </button>
            )}

            <h2 className="text-[15px] font-bold mb-3">
              {t('support.ticketsTitle')}
            </h2>
            {listQ.isPending ? (
              <LoadingState />
            ) : listQ.isError ? (
              <ErrorState
                message={t('support.ticketsLoadError')}
                onRetry={() => void listQ.refetch()}
              />
            ) : items.length === 0 ? (
              <Card>
                <EmptyState
                  icon={MessageSquareText}
                  title={t('support.ticketsEmpty')}
                  hint={t('support.ticketsEmptyHint')}
                />
              </Card>
            ) : (
              /* شبكة بطاقات عند الديسكتوب (3A-930) — items-start حتى
                 لا يشدّ فتح تذكرة جاراتها */
              <div className="lg:grid lg:grid-cols-2 lg:gap-3 lg:items-start">
                {items.map((row, i) => (
                  <TicketCard key={row.id} row={row} index={i} />
                ))}
              </div>
            )}
          </>
        )}

        {/* قناة الملاحظات مدمجة هنا (3A-955): صفّ «الدعم والملاحظات»
            الواحد في فهرس الإعدادات يفتح هذه الصفحة، وقسم الملاحظات
            أسفل التذاكر هو نفس مكوّن صفحة /feedback — إرسال + قائمة
            المالك بلا نسخة ثانية. حتى تطبيق 0065 يبقى قسم التذاكر
            «قريباً» مصممة وقناة الملاحظات شغالة مستقلة (0052). */}
        <h2 className="text-[15px] font-bold mt-6 mb-3 flex items-center gap-2">
          <MessageSquarePlus size={19} className="text-primary" />
          {t('feedback.pageTitle')}
        </h2>
        <FeedbackSection teacherId={teacherId} isOwner={isOwner} />
      </div>
    </PullToRefresh>
  )
}

/**
 * ديل الفقاعة (bubble tail) زي واتس — طلب المالك 2026-12-13:
 * «كيرف في طرف الشات زي رسائل واتس». نتوء صغير منحنى في ركن الفقاعة،
 * بلون الفقاعة نفسه، وبيظهر على أول رسالة في المجموعة بس.
 */
function BubbleTail({ side, tone }: { side: 'left' | 'right'; tone: 'ok' | 'soft' }) {
  const fill = tone === 'ok' ? 'text-ok-soft' : 'text-soft'
  return (
    <svg
      aria-hidden="true"
      viewBox="0 0 7 12"
      preserveAspectRatio="none"
      className={`absolute top-0 h-3 w-[7px] ${fill} ${
        side === 'right' ? '-right-[6px]' : '-left-[6px] -scale-x-100'
      }`}
    >
      <path fill="currentColor" d="M0 0h7c0 4.2-2.6 7.6-7 9.4V0z" />
    </svg>
  )
}

/**
 * بطاقة تذكرة واحدة: العنوان والحالة، وتحتها الخيط ظاهر دايمًا.
 * طلب المالك 2026-12-13: «الرسائل سيبها موجودة على شكل رسائل وردود» —
 * فلا طيّ ولا إخفاء للخيط، وآخر الخيط حقل رد بشكل كومنت.
 */
function TicketCard({ row, index }: { row: SupportTicket; index: number }) {
  return (
    <Card
      className="rise-in mb-3 lg:mb-0"
      style={{ animationDelay: `${Math.min(index, 8) * 35}ms` }}
    >
      <div className="flex items-center gap-2 mb-1">
        <span className="font-bold text-[15px] flex-1">{row.subject}</span>
        <span
          className={`text-[12.5px] font-bold rounded-full px-2.5 py-0.5 ${STATUS_BADGE[row.status]}`}
        >
          {ticketStatusLabel(row.status)}
        </span>
      </div>
      <div className="text-muted text-[12.5px] mb-3">
        {t('support.messagesCount', { count: row.messageCount })}
        {row.lastMessageAt
          ? ` — ${t('support.lastReplyLabel')}: ${formatDateTimeLabel(row.lastMessageAt)}`
          : ''}
      </div>
      <TicketThread ticketId={row.id} />
    </Card>
  )
}

/** خيط التذكرة: الرسائل والردود زي الشات، وفوقهم حقل الرد */
function TicketThread({ ticketId }: { ticketId: string }) {
  const threadQ = useTicketThread(ticketId, true)

  if (threadQ.isPending) return <LoadingState />
  if (threadQ.isError || !threadQ.data) {
    return (
      <ErrorState
        message={t('support.ticketsLoadError')}
        onRetry={() => void threadQ.refetch()}
      />
    )
  }

  const thread = threadQ.data

  return (
    <div className="pt-3 border-t border-border space-y-3">
      {thread.messages.length === 0 ? (
        <p className="text-muted type-secondary mb-0">
          {t('support.ticketsEmpty')}
        </p>
      ) : (
        thread.messages.map((m, i) => {
          const mine = m.authorKind !== 'admin'
          const prev = i > 0 ? thread.messages[i - 1] : null
          /* ديل الفقاعة على أول رسالة في المجموعة بس — زي واتس */
          const firstOfGroup =
            prev === null || (prev.authorKind !== 'admin') !== mine
          return (
            /* فقاعات شات: ردودك على جهة، ردود إدارة المنصة على الجهة التانية */
            <div
              key={m.id}
              className={`flex ${mine ? 'justify-end' : 'justify-start'}`}
            >
              <div
                className={`relative max-w-[85%] rounded-2xl px-3.5 py-2.5 text-[14px] leading-[1.8] ${
                  mine ? 'bg-ok-soft' : 'bg-soft'
                } ${firstOfGroup ? (mine ? 'rounded-tr-sm' : 'rounded-tl-sm') : ''}`}
              >
                {firstOfGroup ? (
                  <BubbleTail side={mine ? 'right' : 'left'} tone={mine ? 'ok' : 'soft'} />
                ) : null}
                <div className="text-[11.5px] font-bold mb-1 text-muted">
                  {mine ? t('support.authorYou') : t('support.authorAdmin')}
                  {' · '}
                  <span className="font-normal">
                    {formatDateTimeLabel(m.createdAt)}
                  </span>
                </div>
                <div className="whitespace-pre-wrap">{m.body}</div>
              </div>
            </div>
          )
        })
      )}
      {thread.status === 'closed' ? (
        <p className="text-muted type-secondary mb-0">
          {t('support.ticketClosedNote')}
        </p>
      ) : (
        <ReplyField ticketId={ticketId} />
      )}
    </div>
  )
}

/**
 * حقل الرد على الرسائل بشكل «كومنت» (طلب المالك 2026-12-13): سطر واحد
 * رفيع تحت آخر رسالة، يتوسّع بلمسة، ويتقفل بعد الإرسال — بدل بلوك
 * كبير (عنوان + مربّع ٣ أسطر + زر في سطر لوحده) كان بياخد ١٨١px.
 */
function ReplyField({ ticketId }: { ticketId: string }) {
  const toast = useToast()
  const replyM = useReplyToTicket()
  const [open, setOpen] = useState(false)
  const [text, setText] = useState('')
  const [error, setError] = useState<string | null>(null)
  const areaRef = useRef<HTMLTextAreaElement | null>(null)

  const expand = () => {
    setOpen(true)
    requestAnimationFrame(() => areaRef.current?.focus())
  }

  const submit = () => {
    const body = text.trim()
    if (body === '') {
      setError(t('support.replyRequired'))
      return
    }
    setError(null)
    replyM.mutate(
      { ticketId, body },
      {
        onSuccess: () => {
          setText('')
          setOpen(false)
          toast(t('support.replySentToast'))
        },
        onError: () => toast(t('support.replyError')),
      },
    )
  }

  if (!open) {
    /* الحالة المطوية: سطر واحد — سطر الكتابة + أيقونة إرسال صغيرة */
    return (
      <div className="flex items-center gap-2">
        <div className="flex-1 min-w-0">
          <TextInput
            value={text}
            onChange={(e) => setText(e.target.value)}
            onFocus={expand}
            placeholder={t('support.replyPlaceholder')}
            aria-label={t('support.replyLabel')}
            maxLength={4000}
          />
        </div>
        <Button
          size="sm"
          onClick={() => (text.trim() === '' ? expand() : submit())}
          disabled={replyM.isPending}
          aria-label={t('support.sendReply')}
          title={t('support.sendReply')}
        >
          <Send size={18} />
        </Button>
      </div>
    )
  }

  return (
    <div
      onBlur={(e) => {
        if (
          !e.currentTarget.contains(e.relatedTarget as Node | null) &&
          text.trim() === ''
        ) {
          setOpen(false)
        }
      }}
    >
      <TextArea
        ref={areaRef}
        value={text}
        onChange={(e) => setText(e.target.value)}
        placeholder={t('support.replyPlaceholder')}
        aria-label={t('support.replyLabel')}
        maxLength={4000}
        rows={2}
      />
      {error ? <FieldError message={error} /> : null}
      <div className="flex justify-end mt-2">
        <Button size="sm" onClick={submit} disabled={replyM.isPending}>
          {t('support.sendReply')}
        </Button>
      </div>
    </div>
  )
}
