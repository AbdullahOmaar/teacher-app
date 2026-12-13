import { useState } from 'react'
import { MessageSquareText } from 'lucide-react'
import { t } from '../../i18n'
import { Button } from '../../components/ui/Button'
import { Card } from '../../components/ui/Card'
import { Field, FormError, Select } from '../../components/ui/form'
import { PanelSection } from './PanelSection'
import { panelSectionState } from './panel'
import { useAdminFeedback, useSetTeacherFeedbackStatus } from './hooks'
import {
  FEEDBACK_STATUSES,
  feedbackKindLabel,
  feedbackStatusLabel,
} from './feedback'
import type { FeedbackStatus } from '../../types/database'

/**
 * قسم «ملاحظات المدرسين» في تاب الدعم بلوحة الأدمن (0156).
 *
 * قبل كده فورم «ملاحظاتك لفريق مستر» كان بيحفظ في teacher_feedback
 * ومحدش بيقراه. هنا القايمة كلها + عدّاد الجديد + «مقروء»/«مغلق»،
 * والملاحظة الأصلية تفضل ظاهرة بنصها وتاريخها وصاحبها.
 *
 * العدّاد بيُحسب من نفس القايمة (فلترة على العميل) — طلب واحد بس،
 * ومفيش رقم مخترع لو الدالة غابت: القسم يبقى «قريباً» المصممة.
 */
export function TeacherFeedbackSection() {
  const [filter, setFilter] = useState<FeedbackStatus | null>(null)
  const listQ = useAdminFeedback(null, true)
  const statusM = useSetTeacherFeedbackStatus()

  const state = panelSectionState({
    pending: listQ.isPending,
    failed: listQ.isError,
    missing: listQ.data === null,
  })
  const all = listQ.data ?? []
  const unread = all.filter((row) => row.status === 'new').length
  const items = filter === null ? all : all.filter((r) => r.status === filter)

  return (
    <PanelSection
      title={t('platformAdmin.feedbackTitle')}
      state={state}
      onRetry={() => void listQ.refetch()}
    >
      <div className="space-y-3">
        <Card className="space-y-3">
          <div className="flex items-center gap-2 flex-wrap">
            <span className="w-9 h-9 rounded-full bg-soft text-primary flex items-center justify-center shrink-0">
              <MessageSquareText size={18} />
            </span>
            <span className="text-[14px] font-semibold flex-1 min-w-0">
              {t('platformAdmin.feedbackUnreadLine', { count: unread })}
            </span>
            <span
              className="text-[12.5px] font-bold bg-soft text-text rounded-full px-2.5 py-0.5"
              data-testid="admin-feedback-unread-badge"
            >
              {unread}
            </span>
          </div>
          <Field label={t('platformAdmin.feedbackFilterLabel')}>
            <Select
              value={filter ?? 'all'}
              onChange={(e) =>
                setFilter(
                  e.target.value === 'all'
                    ? null
                    : (e.target.value as FeedbackStatus),
                )
              }
            >
              <option value="all">{t('platformAdmin.feedbackFilterAll')}</option>
              {FEEDBACK_STATUSES.map((s) => (
                <option key={s} value={s}>
                  {feedbackStatusLabel(s)}
                </option>
              ))}
            </Select>
          </Field>
        </Card>

        {items.length === 0 ? (
          <Card>
            <p className="text-muted type-secondary mb-0">
              {t('platformAdmin.feedbackEmpty')}
            </p>
          </Card>
        ) : (
          <div className="space-y-2">
            {items.map((row) => (
              <Card key={row.id} className="space-y-2">
                <div className="flex items-center gap-2 mb-1 flex-wrap">
                  <span className="text-[12.5px] font-bold bg-soft text-primary rounded-full px-2.5 py-0.5">
                    {feedbackKindLabel(row.kind)}
                  </span>
                  <span
                    className={`text-[12.5px] font-bold rounded-full px-2.5 py-0.5 ${
                      row.status === 'new'
                        ? 'bg-warn-soft text-text'
                        : 'bg-soft text-text'
                    }`}
                  >
                    {feedbackStatusLabel(row.status)}
                  </span>
                  <span className="text-muted text-[12.5px] flex-1 min-w-0">
                    {t('platformAdmin.feedbackTeacherLabel')}:{' '}
                    {row.teacherName ??
                      t('platformAdmin.feedbackUnknownTeacher')}{' '}
                    — {new Date(row.createdAt).toLocaleDateString('ar-EG')}
                  </span>
                </div>
                <p className="whitespace-pre-wrap text-[14px] leading-[1.8] m-0">
                  {row.body}
                </p>
                <div className="flex gap-2 flex-wrap pt-1">
                  {/* «تحديد كمقروءة» للحالة الجديدة بس — الملاحظة المغلقة
                      تتعامل بإعادة الفتح، لا بتعليمها مقروءة */}
                  {row.status === 'new' && (
                    <Button
                      size="sm"
                      variant="ghost"
                      disabled={statusM.isPending}
                      onClick={() =>
                        statusM.mutate({ id: row.id, status: 'read' })
                      }
                    >
                      {t('platformAdmin.feedbackMarkRead')}
                    </Button>
                  )}
                  {row.status !== 'closed' ? (
                    <Button
                      size="sm"
                      variant="ghost"
                      disabled={statusM.isPending}
                      onClick={() =>
                        statusM.mutate({ id: row.id, status: 'closed' })
                      }
                    >
                      {t('platformAdmin.feedbackMarkClosed')}
                    </Button>
                  ) : (
                    <Button
                      size="sm"
                      variant="ghost"
                      disabled={statusM.isPending}
                      onClick={() =>
                        statusM.mutate({ id: row.id, status: 'new' })
                      }
                    >
                      {t('platformAdmin.feedbackReopen')}
                    </Button>
                  )}
                </div>
              </Card>
            ))}
          </div>
        )}

        {statusM.isError && (
          <FormError message={t('platformAdmin.actionError')} />
        )}
      </div>
    </PanelSection>
  )
}
