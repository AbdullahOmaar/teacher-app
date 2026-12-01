import { useCallback, useEffect, useState } from 'react'
import { Bell, BellOff, CheckCircle2, Newspaper } from 'lucide-react'
import { Card } from '../../components/ui/Card'
import { LoadingState } from '../../components/ui/states'
import { Button } from '../../components/ui/Button'
import { TextInput } from '../../components/ui/form'
import { useAuth } from '../../lib/useAuth'
import { useCurrentTeacher } from '../../hooks/useCurrentTeacher'
import {
  getBrowserPushState,
  subscribeTeacherPush,
  unsubscribeTeacherPush,
  type BrowserPushState,
} from '../../lib/push'
import { useTeacherSettings, useUpdatePushDigestSettings } from './hooks'
import { isValidDigestTime } from './api'
import { t } from '../../i18n'

/**
 * بطاقة «إشعارات Push» في الإعدادات (Phase 4 — الخطوة 1: البنية،
 * والخطوة 3: الملخص اليومي).
 *
 * قسم الاشتراك: تفعيل/إيقاف اشتراك متصفح المدرس الحالي عبر lib/push
 * (يُحفظ في push_subscriptions كاشتراك teacher) — عليه تصل التنبيهات
 * الفورية (إثبات دفع جديد/امتحان مُسلَّم، مشغّلات 0015 خادمياً).
 * بنفس نمط بطاقة التثبيت: لا طلب إذن تلقائي أبداً، التفعيل بضغطة
 * صريحة فقط.
 *
 * قسم الملخص اليومي (الخطوة 3، migration ‏0015): مفتاح تفعيل + وقت
 * إرسال (بتوقيت القاهرة) محفوظان في teacher_settings — الإرسال نفسه
 * خادمي بالكامل (pg_cron يفحص كل 15 دقيقة من حان وقته)، والبطاقة هنا
 * تحفظ التفضيل فقط. القسم يظهر للمالك فقط لأن teacher_settings
 * بسياسة مالك فقط أصلاً.
 */
export function PushNotificationsCard() {
  const { user } = useAuth()
  const teacher = useCurrentTeacher()
  const teacherId = teacher.status === 'ready' ? teacher.teacherId : ''
  // المالك = دوره في السنتر النشط مالك (0016: أي سنتر يملكه، لا الأساسي فقط)
  const isOwner = teacher.status === 'ready' && teacher.role === 'owner'
  const [state, setState] = useState<BrowserPushState | 'loading' | 'error'>('loading')
  const [msg, setMsg] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)

  const refresh = useCallback(async () => {
    if (!user) return
    try {
      setState(await getBrowserPushState(user.id))
    } catch (err) {
      // خطأ قراءة الحالة ليس «غير مشترك» — حالة خطأ صريحة بإعادة محاولة
      // بدل تصنيف خاطئ يخفي مشاكل الخادم (PAT-2)
      console.warn('[push] failed to read browser push state', err)
      setState('error')
    }
  }, [user])

  useEffect(() => {
    let cancelled = false
    void (async () => {
      if (!user) {
        if (!cancelled) setState('unsupported')
        return
      }
      try {
        const s = await getBrowserPushState(user.id)
        if (!cancelled) setState(s)
      } catch (err) {
        console.warn('[push] failed to read browser push state', err)
        if (!cancelled) setState('error')
      }
    })()
    return () => {
      cancelled = true
    }
  }, [user])

  const handleSubscribe = async () => {
    if (!user || !teacherId) return
    setBusy(true)
    setMsg(null)
    try {
      await subscribeTeacherPush({ teacherId, userId: user.id })
      setMsg(t('settings.pushEnabledMsg'))
      await refresh()
    } catch (err) {
      setMsg(err instanceof Error ? err.message : t('settings.pushSubscribeFailed'))
    } finally {
      setBusy(false)
    }
  }

  const handleUnsubscribe = async () => {
    setBusy(true)
    setMsg(null)
    try {
      await unsubscribeTeacherPush()
      setMsg(t('settings.pushDisabledMsg'))
      await refresh()
    } catch {
      setMsg(t('settings.pushUnsubscribeFailed'))
    } finally {
      setBusy(false)
    }
  }

  return (
    <Card>
      <h2 className="type-section mt-0 mb-3 flex items-center gap-2">
        <Bell size={22} className="text-primary" /> {t('settings.pushTitle')}
      </h2>
      <p className="text-muted text-[13.5px] mt-0 mb-3">
        {t('settings.pushIntro')}
      </p>
      {state === 'loading' && (
        <p className="text-muted text-[13.5px] mb-0">{t('settings.pushChecking')}</p>
      )}
      {state === 'unsupported' && (
        <p className="text-[13.5px] bg-soft rounded-xl px-3 py-2 mb-0">
          {t('settings.pushUnsupported')}
        </p>
      )}
      {state === 'unconfigured' && (
        <p className="text-[13.5px] bg-soft rounded-xl px-3 py-2 mb-0">
          {t('settings.pushUnconfigured')}
        </p>
      )}
      {state === 'denied' && (
        <p className="text-[13.5px] bg-soft rounded-xl px-3 py-2 mb-0">
          {t('settings.pushDenied')}
        </p>
      )}
      {state === 'subscribed' && (
        <>
          <p className="text-[13.5px] bg-ok-soft text-ok-text rounded-xl px-3 py-2 mb-3 mt-0 flex items-center gap-2 font-semibold">
            <CheckCircle2 size={18} className="shrink-0" />
            {t('settings.pushEnabledBanner')}
          </p>
          <Button full variant="ghost" onClick={handleUnsubscribe} disabled={busy}>
            <BellOff size={20} />
            {busy ? t('settings.pushStopping') : t('settings.pushStop')}
          </Button>
        </>
      )}
      {state === 'error' && (
        <div>
          <p className="text-muted text-[13.5px] mt-0">
            {t('settings.pushErrorBody')}
          </p>
          <Button variant="soft" disabled={busy} onClick={() => void refresh()}>
            {t('common.retry')}
          </Button>
        </div>
      )}
      {state === 'not-subscribed' && (
        <Button full onClick={handleSubscribe} disabled={busy || !teacherId}>
          <Bell size={20} />
          {busy ? t('settings.pushStarting') : t('settings.pushStart')}
        </Button>
      )}
      {msg && (
        <p className="text-[13.5px] bg-soft rounded-xl px-3 py-2 mb-0 mt-3">{msg}</p>
      )}
      {isOwner && teacherId && <DailyDigestSection teacherId={teacherId} />}
    </Card>
  )
}

/**
 * إعدادات الملخص اليومي — تفضيل محفوظ في teacher_settings (تفعيل +
 * وقت بتوقيت القاهرة). الحفظ فوري عند تغيير المفتاح أو الوقت معاً
 * عبر updatePushDigestSettings الجزئي (لا يمسّ بقية الإعدادات).
 */
function DailyDigestSection({ teacherId }: { teacherId: string }) {
  const settingsQ = useTeacherSettings(teacherId, true)
  const updateDigest = useUpdatePushDigestSettings(teacherId)
  const [enabled, setEnabled] = useState<boolean | null>(null)
  const [time, setTime] = useState<string | null>(null)
  const [msg, setMsg] = useState<string | null>(null)

  const row = settingsQ.data ?? null
  const effEnabled = enabled ?? row?.push_daily_digest_enabled ?? true
  const effTime = time ?? row?.push_daily_digest_time?.slice(0, 5) ?? '07:30'

  const save = (next: { enabled: boolean; time: string }) => {
    setMsg(null)
    if (!isValidDigestTime(next.time)) {
      setMsg(t('settings.digestInvalidTime'))
      return
    }
    updateDigest.mutate(next, {
      onSuccess: () => setMsg(t('settings.digestSaved')),
      onError: (err) =>
        setMsg(err instanceof Error ? err.message : t('settings.digestSaveFailed')),
    })
  }

  return (
    <div className="mt-5 border-t border-border pt-4">
      <h3 className="type-section mt-0 mb-2 flex items-center gap-2 text-[15px]">
        <Newspaper size={20} className="text-primary" /> {t('settings.digestTitle')}
      </h3>
      <p className="text-muted text-[13.5px] mt-0 mb-3">
        {t('settings.digestIntro')}
      </p>
      {settingsQ.isPending ? (
        <LoadingState label={t('settings.digestLoading')} />
      ) : settingsQ.isError ? (
        <p className="text-[13.5px] bg-soft rounded-xl px-3 py-2 mb-0">
          {t('settings.digestLoadFailed')}
        </p>
      ) : (
        <>
          <label className="flex items-center justify-between gap-3 mb-3 cursor-pointer">
            <span className="text-[14px] font-semibold">{t('settings.digestEnableLabel')}</span>
            <input
              type="checkbox"
              className="h-6 w-6 shrink-0 accent-primary"
              checked={effEnabled}
              disabled={updateDigest.isPending}
              onChange={(e) => {
                setEnabled(e.target.checked)
                save({ enabled: e.target.checked, time: effTime })
              }}
            />
          </label>
          <label className="block mb-1 text-[13.5px] font-semibold" htmlFor="digest-time">
            {t('settings.digestTimeLabel')}
          </label>
          <TextInput
            id="digest-time"
            type="time"
            value={effTime}
            disabled={!effEnabled || updateDigest.isPending}
            onChange={(e) => {
              setTime(e.target.value)
              if (isValidDigestTime(e.target.value)) {
                save({ enabled: effEnabled, time: e.target.value })
              }
            }}
          />
          {row?.push_daily_digest_last_sent_on && (
            <p className="text-muted text-[12.5px] mb-0 mt-2">
              {t('settings.digestLastSent', { date: row.push_daily_digest_last_sent_on ?? '' })}
            </p>
          )}
        </>
      )}
      {msg && (
        <p className="text-[13.5px] bg-soft rounded-xl px-3 py-2 mb-0 mt-3">{msg}</p>
      )}
    </div>
  )
}
