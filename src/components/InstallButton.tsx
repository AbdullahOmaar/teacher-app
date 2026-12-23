import { useEffect, useRef, useState } from 'react'
import { useLocation } from 'react-router-dom'
import { Download, X } from 'lucide-react'
import { useInstallPrompt } from '../lib/installPrompt'
import { t } from '../i18n'

/**
 * مفتاح جلسة: ضغطة/تجاهل التنقّل يُخفي الزر لبقية الجلسة فقط —
 * جلسة جديدة (إعادة فتح المتصفح/تبويب جديد) تُعيد إظهاره (3A-317).
 */
const SESSION_HIDDEN_KEY = 'pwa-install-cta-hidden'

/**
 * إخفاء دائم على الجهاز (طلب المالك 2026-12-21: «عايز ليها حل أنها تختفي
 * لو المستخدم مش عايزها») — يُكتب مرة واحدة عند ضغط × ولا يُمسح أبداً.
 */
const DISMISSED_KEY = 'pwa-install-dismissed'

function sessionHidden(): boolean {
  try {
    return sessionStorage.getItem(SESSION_HIDDEN_KEY) === '1'
  } catch {
    // sessionStorage قد يُحجب (وضع خاص/متصفحات مقيّدة) — الحالة في الذاكرة تكفي
    return false
  }
}

function markSessionHidden() {
  try {
    sessionStorage.setItem(SESSION_HIDDEN_KEY, '1')
  } catch {
    // نفس تعليل القراءة: الإخفاء بالحالة المحلية يظل فعّالاً لهذه الجلسة
  }
}

function readDismissed(): boolean {
  try {
    return localStorage.getItem(DISMISSED_KEY) === '1'
  } catch {
    return false
  }
}

function markDismissed() {
  try {
    localStorage.setItem(DISMISSED_KEY, '1')
  } catch {
    // حجب التخزين: الحالة في الذاكرة تُخفيه لبقية الجلسة على الأقل
  }
}

/**
 * شاشات فيها مربّع كتابة أو شات: الزرار العائم كان يقعد فوق المربّع وزر
 * الإرسال (ملاحظة المالك 2026-12-13). مدخل التثبيت الدائم في الإعدادات
 * (InstallAppCard) باقٍ، فالزر العائم مش ضروري هنا.
 */
// ‏/quran (2026-12-22): شاشة تعريفية بملء الشاشة بزر واحد أساسي، والزر
// العائم كان يغطي الـCTA — ومدخل التثبيت باقٍ في الإعدادات
const HIDDEN_ROUTES = ['/support', '/feedback', '/assistant', '/quran']

function isTextField(el: EventTarget | null): boolean {
  if (!(el instanceof HTMLElement)) return false
  if (el.isContentEditable) return true
  if (el.tagName === 'TEXTAREA') return true
  if (el.tagName !== 'INPUT') return false
  const type = (el as HTMLInputElement).type
  return !['button', 'checkbox', 'radio', 'submit', 'reset', 'range', 'color', 'file'].includes(type)
}

/**
 * سياق الجهاز (طلب المالك 2026-12-21 — «متظهرش على الديسكتوب»):
 * - ios: سفاري على iOS — لا يدعم beforeinstallprompt، فالتثبيت بتعليمات
 *   (مشاركة ← إضافة إلى الشاشة الرئيسية).
 * - mobile: هاتف/تابلت (مؤشر خشن أو UA موبايل) ويقدر المتصفح يعرض التثبيت.
 * - desktop: أي حاجة تانية — الزر ما يظهرش خالص.
 */
export type InstallContext = 'mobile' | 'ios' | 'desktop'

export function installContext(): InstallContext {
  if (typeof window === 'undefined') return 'desktop'
  const nav = window.navigator
  const ua = nav.userAgent || ''
  const touchMac = nav.platform === 'MacIntel' && (nav.maxTouchPoints || 0) > 1
  const isIos = /iPad|iPhone|iPod/.test(ua) || touchMac
  if (isIos) {
    // متصفحات iOS غير سفاري (Chrome/Edge/Firefox) ما تقدرش تثبّت —
    // الزر ما يظهرش عليها بدل ما يوعد بحاجة مش هتحصل
    return /CriOS|FxiOS|EdgiOS|OPiOS/.test(ua) ? 'desktop' : 'ios'
  }
  const coarse = window.matchMedia?.('(pointer: coarse)').matches ?? false
  const mobileUa = /Android|Mobile|Windows Phone/i.test(ua)
  return coarse || mobileUa ? 'mobile' : 'desktop'
}

/**
 * زر تثبيت PWA بسلوك ذكي (3A-317 — ملاحظات المالك ٣، بند ٢، وتحديث
 * 2026-12-21):
 * - لا يظهر أبداً لو التطبيق مثبّت/يعمل standalone أو بعد appinstalled
 *   (عبر useInstallPrompt القائم) — ولا على الديسكتوب.
 * - × يخفيه نهائياً على الجهاز ده (localStorage).
 * - لو لم يُضغط وانتقل المستخدم لصفحة أخرى: يختفي لبقية الجلسة.
 * - موضعه فوق الشريط السفلي وبعيد عن الـ Fab، ولا يظهر في شاشات
 *   الشات/الفورم ولا أثناء الكتابة في أي حقل نصي.
 * بطاقة الإعدادات تبقى سطح التثبيت الدائم كما هي.
 */
export function InstallButton() {
  const { canPrompt, isInstalled, promptInstall } = useInstallPrompt()
  const location = useLocation()
  const [hidden, setHidden] = useState(sessionHidden)
  const [dismissed, setDismissed] = useState(readDismissed)
  const [context] = useState<InstallContext>(installContext)
  const [iosHint, setIosHint] = useState(false)
  const firstPath = useRef(location.pathname)
  const interacted = useRef(false)
  const [fieldFocused, setFieldFocused] = useState(false)
  // نفس سلوك زر الفواتير (طلب المالك 2026-12-21): كلمة كاملة، وعند أول
  // تمرير ينكمش للأيقونة وحدها، ويرجع للكلمة عند العودة لأعلى الصفحة
  const [compact, setCompact] = useState(false)

  useEffect(() => {
    const onScroll = () => setCompact(window.scrollY > 8)
    onScroll()
    window.addEventListener('scroll', onScroll, { passive: true })
    return () => window.removeEventListener('scroll', onScroll)
  }, [])

  useEffect(() => {
    const onFocusIn = (e: FocusEvent) => {
      if (isTextField(e.target)) setFieldFocused(true)
    }
    const onFocusOut = () => setFieldFocused(false)
    document.addEventListener('focusin', onFocusIn)
    document.addEventListener('focusout', onFocusOut)
    return () => {
      document.removeEventListener('focusin', onFocusIn)
      document.removeEventListener('focusout', onFocusOut)
    }
  }, [])

  useEffect(() => {
    if (location.pathname !== firstPath.current && !interacted.current) {
      markSessionHidden()
      setHidden(true)
    }
  }, [location.pathname])

  // الديسكتوب خارج اللعبة، والمثبّت والمُخفى يدوياً كذلك
  if (context === 'desktop' || isInstalled || dismissed || hidden) return null
  // على iOS مفيش حدث تثبيت — التثبيت بتعليمات، فالزر يظهر من غير canPrompt
  if (context === 'mobile' && !canPrompt) return null
  if (HIDDEN_ROUTES.some((r) => location.pathname === r || location.pathname.startsWith(`${r}/`)))
    return null
  if (fieldFocused) return null

  const dismiss = () => {
    markDismissed()
    setDismissed(true)
  }

  return (
    <>
      {iosHint && (
        <div
          role="status"
          className="fixed z-30 bottom-[calc(148px+env(safe-area-inset-bottom,0px))] start-4 end-4 max-w-[320px] rounded-xl bg-card text-text border border-border p-3 text-[13px] leading-5 shadow-raised"
        >
          {t('settings.installIosHint')}
        </div>
      )}
      <div className="fixed z-30 bottom-[calc(88px+env(safe-area-inset-bottom,0px))] start-4 flex items-center rounded-full bg-card text-text border border-border-interactive shadow-raised">
        <button
          type="button"
          aria-label={t('settings.installTitle')}
          onClick={() => {
            interacted.current = true
            if (context === 'ios') {
              setIosHint((v) => !v)
              return
            }
            void promptInstall().finally(() => {
              markSessionHidden()
              setHidden(true)
            })
          }}
          className={`h-12 rounded-full bg-transparent border-0 cursor-pointer flex items-center gap-2 font-bold text-[14px] text-text transition-[width,padding] duration-300 ease-out ${
            compact ? 'w-12 justify-center p-0' : 'ps-4 pe-3'
          }`}
        >
          <Download size={20} className="text-primary shrink-0" />
          <span
            className={`overflow-hidden whitespace-nowrap transition-all duration-300 ease-out ${
              compact ? 'max-w-0 opacity-0' : 'max-w-[160px] opacity-100'
            }`}
          >
            {t('settings.installTitle')}
          </span>
        </button>
        {!compact && (
          <button
            type="button"
            aria-label={t('settings.installDismiss')}
            onClick={dismiss}
            className="h-12 w-9 me-1 flex items-center justify-center rounded-full bg-transparent border-0 cursor-pointer text-muted hover:text-text"
          >
            <X size={16} />
          </button>
        )}
      </div>
    </>
  )
}
