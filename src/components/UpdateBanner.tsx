import { useState, useSyncExternalStore } from 'react'
import { RefreshCw } from 'lucide-react'
import { t } from '../i18n'
import { getStaleClientSnapshot, subscribeStaleClient } from '../lib/staleClient'
import {
  dismissUpdateAvailable,
  getUpdateAvailableSnapshot,
  getUpdateDismissedSnapshot,
  subscribeUpdateAvailable,
} from '../lib/updateAvailable'
import { hasDirtyForms } from '../lib/dirtyForms'
import { forceClientUpdate } from '../lib/versionGuard'
import { Button } from './ui/Button'

/**
 * شريط «في نسخة جديدة جاهزة» (التحديث الذاتي للتطبيق المثبّت —
 * أمر المالك 2026-12-01): حين يكتشف مراقب التحديث أثناء الجلسة
 * (فحص كل ساعة وعند العودة للواجهة) أن بناء الخادم أحدث، يظهر
 * هذا الشريط — تحديث واعٍ بضغطة «حدّث الآن» عبر إجراء التحديث
 * القسري نفسه (مسار عامل الخدمة أولاً ثم النووي)، أو تأجيل
 * بـ«لاحقًا» فيتطبق التحديث تلقائيًا عند أول فتح بارد تالٍ عبر
 * حارس الإقلاع. الجلسة وبيانات المستخدم لا يمسّهما التحديث
 * (المسح كاشات قشرة وتسجيلات عمال فقط — لا تخزين محلي).
 *
 * حماية النماذج المعدّلة: إن وُجد نموذج مفتوح بتعديلات لم تُحفظ
 * (سجل lib/dirtyForms) تتحول الضغطة الأولى لتأكيد صريح داخل
 * الشريط نفسه — فلا إعادة تحميل في نص تعديل أبدًا بلا قرار واعٍ
 * ثانٍ من المستخدم.
 *
 * علاقته بألرت «عميل قديم» (UpdateAlert): ذاك ألرت فشل الشفاء
 * عند الإقلاع وهو الأقوى — إن كان ظاهرًا يختفي هذا الشريط حتى
 * لا يتزاحم شريطان على نفس الموضع والقرار.
 *
 * يُركَّب عند جذر التطبيق في App بجانب UpdateAlert فيظهر قبل
 * الدخول وبعده. فحص 375px (من كود التخطيط — نفس نمط UpdateAlert):
 * شريط بعرض الشاشة مع حشوة 16px ومحتوى عمودي وأزرار بعرض كامل
 * (هدف لمس 48px) فلا فيض أفقيًا؛ مكانه أسفل الشاشة (z-80).
 */
export function UpdateBanner() {
  const available = useSyncExternalStore(
    subscribeUpdateAvailable,
    getUpdateAvailableSnapshot,
    () => false,
  )
  const dismissed = useSyncExternalStore(
    subscribeUpdateAvailable,
    getUpdateDismissedSnapshot,
    () => false,
  )
  const stale = useSyncExternalStore(
    subscribeStaleClient,
    getStaleClientSnapshot,
    () => false,
  )
  const [updating, setUpdating] = useState(false)
  const [confirmingDirty, setConfirmingDirty] = useState(false)
  if (!available || dismissed || stale) return null

  const runUpdate = () => {
    setUpdating(true)
    forceClientUpdate().catch(() => {
      // فشل الإجراء نفسه (مسح/تنقّل): يعاد الزر لحالته ليضغط
      // المستخدم ثانية — الشريط لا يختفي من تلقائه أبداً
      setUpdating(false)
    })
  }

  const onUpdate = () => {
    // ضغطة أولى فوق تعديلات مفتوحة = تأكيد صريح، لا تنفيذ
    if (!confirmingDirty && hasDirtyForms()) {
      setConfirmingDirty(true)
      return
    }
    runUpdate()
  }

  return (
    <div className="fixed inset-x-0 bottom-0 z-[80] px-4 pb-[calc(16px+env(safe-area-inset-bottom,0px))]">
      <div
        role="status"
        className="bg-card border border-border rounded-2xl p-4 shadow-raised"
      >
        <div className="flex items-center gap-2 mb-1">
          <span className="w-9 h-9 rounded-full bg-soft text-primary flex items-center justify-center shrink-0">
            <RefreshCw size={18} className={updating ? 'animate-spin' : undefined} />
          </span>
          <div className="type-section">
            {t(confirmingDirty ? 'shell.updateBanner.dirtyTitle' : 'shell.updateBanner.title')}
          </div>
        </div>
        <p className="type-secondary text-muted mb-3">
          {t(confirmingDirty ? 'shell.updateBanner.dirtyBody' : 'shell.updateBanner.body')}
        </p>
        <Button full disabled={updating} onClick={onUpdate}>
          <RefreshCw size={18} />
          {updating
            ? t('shell.updateBanner.updating')
            : t(confirmingDirty ? 'shell.updateBanner.dirtyAction' : 'shell.updateBanner.action')}
        </Button>
        <Button full variant="ghost" className="mt-2" disabled={updating} onClick={dismissUpdateAvailable}>
          {t('shell.updateBanner.later')}
        </Button>
      </div>
    </div>
  )
}
