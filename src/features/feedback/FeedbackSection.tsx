import { useRef, useState } from 'react'
import { useQueryClient } from '@tanstack/react-query'
import { CheckCheck, Lock, MessageSquarePlus, Send } from 'lucide-react'
import { t } from '../../i18n'
import { Button } from '../../components/ui/Button'
import { Card } from '../../components/ui/Card'
import { EmptyState } from '../../components/ui/EmptyState'
import { Chip, ChipRow, Field, TextArea, TextInput } from '../../components/ui/form'
import { ErrorState, LoadingState } from '../../components/ui/states'
import { useToast } from '../../components/ui/toast'
import { invalidatePrefixes } from '../../lib/invalidate'
import { readComposerOpen, writeComposerOpen } from '../../lib/composerState'
import { useAuth } from '../../lib/useAuth'
import type { FeedbackKind, FeedbackStatus, TeacherFeedbackRow } from '../../types/database'
import { formatDateLabel } from '../schedule/api'
import { FEEDBACK, useFeedbackList, useSetFeedbackStatus, useSubmitFeedback } from './hooks'

/** مفتاح حالة مربّع الملاحظة (sessionStorage) */
const COMPOSER_KEY = 'feedback'

const KIND_OPTIONS: { id: FeedbackKind; label: string }[] = [
  { id: 'suggestion', label: t('feedback.kindSuggestion') },
  { id: 'problem', label: t('feedback.kindProblem') },
  { id: 'praise', label: t('feedback.kindPraise') },
  { id: 'other', label: t('feedback.kindOther') },
]

const KIND_LABELS: Record<FeedbackKind, string> = {
  suggestion: t('feedback.kindSuggestion'),
  problem: t('feedback.kindProblem'),
  praise: t('feedback.kindPraise'),
  other: t('feedback.kindOther'),
}

const STATUS_LABELS: Record<FeedbackStatus, string> = {
  new: t('feedback.statusNew'),
  read: t('feedback.statusRead'),
  closed: t('feedback.statusClosed'),
}

const STATUS_BADGE: Record<FeedbackStatus, string> = {
  new: 'bg-warn/15 text-warn-text',
  read: 'bg-soft text-muted',
  closed: 'bg-ok-soft text-ok-text',
}

/**
 * قسم قناة ملاحظات المدرس (مهمة 11 — 0052) — بطاقة الإرسال + قائمة
 * الحساب للمالك: يُستخدم كما هو في صفحة الملاحظات المستقلة، وفي
 * صفحة «الدعم والملاحظات» المدمجة (3A-955) أسفل قسم التذاكر — نفس
 * المكوّن لا نسخة منه، فلا يفترق سلوك القناتين.
 * الإرسال من أي مستخدم في الحساب (مالك أو مساعد) عبر RPC وحده،
 * وقائمة الحساب وحالاتها للمالك فقط — للمساعد تظهر بطاقة الإرسال
 * وحدها مع تنبيه صريح أن القائمة للمالك، فلا تُعرض له قائمة فارغة
 * كاذبة (RLS تمنع قراءته أصلاً).
 */
export function FeedbackSection({
  teacherId,
  isOwner,
}: {
  teacherId: string | undefined
  isOwner: boolean
}) {
  const { user } = useAuth()
  const toast = useToast()
  const qc = useQueryClient()
  const [kind, setKind] = useState<FeedbackKind>('suggestion')
  const [body, setBody] = useState('')
  const [bodyError, setBodyError] = useState<string | null>(null)
  const [composerOpen, setComposerOpen] = useState(() =>
    readComposerOpen(COMPOSER_KEY),
  )
  const bodyRef = useRef<HTMLTextAreaElement | null>(null)

  const setComposer = (open: boolean) => {
    setComposerOpen(open)
    writeComposerOpen(COMPOSER_KEY, open)
  }

  const openComposer = (focusBody = false) => {
    setComposer(true)
    if (focusBody) {
      requestAnimationFrame(() => bodyRef.current?.focus())
    }
  }

  /** يتقفل تلقائياً لو خرج التركيز من المربّع وهو فاضي */
  const collapseIfEmpty = () => {
    if (body.trim() === '') setComposer(false)
  }

  const listQ = useFeedbackList(teacherId, isOwner)
  const submit = useSubmitFeedback(teacherId ?? '')
  const setStatus = useSetFeedbackStatus()

  const onSend = () => {
    const text = body.trim()
    if (!text) {
      setBodyError(t('feedback.bodyRequired'))
      return
    }
    setBodyError(null)
    submit.mutate(
      { kind, body: text },
      {
        onSuccess: () => {
          setBody('')
          setComposer(false)
          toast(t('feedback.sentToast'))
        },
        onError: () => toast(t('feedback.sendError')),
      },
    )
  }

  const onSetStatus = (row: TeacherFeedbackRow, status: FeedbackStatus) => {
    setStatus.mutate(
      { id: row.id, status },
      { onError: () => toast(t('feedback.statusError')) },
    )
  }

  const items = listQ.data ?? []

  return (
    <>
      <Card
        className="rise-in mb-4"
        style={{ animationDelay: '35ms' }}
        onBlur={collapseIfEmpty}
      >
        {composerOpen ? (
          <>
            <h2 className="text-[15px] font-bold mt-0 mb-3 flex items-center gap-2">
              <MessageSquarePlus size={19} className="text-primary" />
              {t('feedback.composeTitle')}
            </h2>
            {/* صفّ الاقتراحات (الأنواع) يتفتح ويقفل مع المربّع — شكوى
                المالك 2026-12-13: المربّع والاقتراحات واخدين الشاشة */}
            <ChipRow>
              {KIND_OPTIONS.map((k) => (
                <Chip key={k.id} active={kind === k.id} onClick={() => setKind(k.id)}>
                  {k.label}
                </Chip>
              ))}
            </ChipRow>
            <Field label={t('feedback.bodyLabel')} error={bodyError}>
              <TextArea
                ref={bodyRef}
                value={body}
                onChange={(e) => setBody(e.target.value)}
                placeholder={t('feedback.bodyPlaceholder')}
                maxLength={4000}
                rows={4}
              />
            </Field>
            <div className="flex">
              <Button onClick={onSend} disabled={submit.isPending}>
                {t('feedback.send')}
              </Button>
            </div>
          </>
        ) : (
          /* الحالة المقفولة: صفّ واحد — سطر كتابة + إرسال */
          <div className="flex items-center gap-2">
            <div className="flex-1 min-w-0">
              <TextInput
                value={body}
                onChange={(e) => setBody(e.target.value)}
                onFocus={() => openComposer()}
                placeholder={t('feedback.composerOpenPlaceholder')}
                aria-label={t('feedback.bodyLabel')}
                maxLength={4000}
              />
            </div>
            <Button
              size="sm"
              onClick={() => (body.trim() === '' ? openComposer(true) : onSend())}
              disabled={submit.isPending}
              aria-label={t('feedback.send')}
              title={t('feedback.send')}
            >
              <Send size={18} />
            </Button>
          </div>
        )}
      </Card>

      {isOwner ? (
        <>
          <h2 className="text-[15px] font-bold mb-3">{t('feedback.listTitle')}</h2>
          {listQ.isPending ? (
            <LoadingState />
          ) : listQ.error ? (
            <ErrorState
              message={t('feedback.listError')}
              onRetry={() => void invalidatePrefixes(qc, [FEEDBACK])}
            />
          ) : items.length === 0 ? (
            <Card>
              <EmptyState
                icon={MessageSquarePlus}
                title={t('feedback.emptyTitle')}
                hint={t('feedback.emptyHint')}
              />
            </Card>
          ) : (
            /* شبكة بطاقات عند الديسكتوب (3A-930) */
            <div className="lg:grid lg:grid-cols-2 xl:grid-cols-3 lg:gap-3 lg:items-stretch">
              {items.map((row, i) => {
                const busy = setStatus.isPending && setStatus.variables?.id === row.id
                return (
                  <Card
                    key={row.id}
                    className="rise-in mb-3 lg:mb-0 lg:h-full"
                    style={{ animationDelay: `${Math.min(i, 8) * 35}ms` }}
                  >
                    <div className="flex items-center gap-2 mb-2">
                      <span className="text-[13px] font-bold bg-soft text-text rounded-full px-2.5 py-0.5">
                        {KIND_LABELS[row.kind]}
                      </span>
                      <span
                        className={`text-[13px] font-bold rounded-full px-2.5 py-0.5 ${STATUS_BADGE[row.status]}`}
                      >
                        {STATUS_LABELS[row.status]}
                      </span>
                      <span className="flex-1" />
                      <span className="text-[12.5px] text-muted">
                        {formatDateLabel(row.created_at.slice(0, 10))}
                      </span>
                    </div>
                    <p className="text-[14.5px] leading-[1.8] whitespace-pre-wrap mt-0 mb-2">
                      {row.body}
                    </p>
                    <div className="flex items-center gap-2">
                      <span className="text-[12.5px] text-muted">
                        {row.author_user_id === user?.id
                          ? t('feedback.authorYou')
                          : t('feedback.authorMember')}
                      </span>
                      <span className="flex-1" />
                      {row.status === 'new' ? (
                        <Button
                          size="sm"
                          variant="soft"
                          disabled={busy}
                          onClick={() => onSetStatus(row, 'read')}
                        >
                          <CheckCheck size={16} />
                          {t('feedback.markRead')}
                        </Button>
                      ) : null}
                      {row.status !== 'closed' ? (
                        <Button
                          size="sm"
                          variant="soft"
                          disabled={busy}
                          onClick={() => onSetStatus(row, 'closed')}
                        >
                          <Lock size={16} />
                          {t('feedback.closeItem')}
                        </Button>
                      ) : null}
                    </div>
                  </Card>
                )
              })}
            </div>
          )}
        </>
      ) : (
        <p className="text-muted text-[13.5px] leading-[1.8] rise-in">
          {t('feedback.listOwnerOnly')}
        </p>
      )}
    </>
  )
}
