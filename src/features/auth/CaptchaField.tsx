import { useEffect, useRef } from 'react'
import { captchaConfig, removeCaptcha, renderCaptcha } from '../../lib/captcha'

/**
 * حقل CAPTCHA مستقل لكل مسار (تسجيل / دخول / استعادة) — 2026-12-18.
 *
 * السبب: قبل كده كانت حاوية واحدة طويلة العمر مشتركة بين التلات مسارات،
 * فـTurnstile كان بيرفض الرسم التاني في نفس الحاوية («has already been
 * rendered in this container») والطلب كان بيتلغى (ERR_ABORTED)، فالودجت
 * ماكانش بيرسم خالص على شاشة الدخول.
 *
 * التصميم الحالي: كومبوننت بيتعمله mount/unmount مع تغيير المود، بيملك
 * الحاوية والودجت بتاعه، وبينضّف نفسه عند الخروج. إعادة الرسم بعد استهلاك
 * التوكن بتحصل بتغيير `resetKey` (الـeffect بيعيد التركيب من الأول).
 */
export function CaptchaField({
  onToken,
  resetKey = 0,
}: {
  onToken: (token: string | null) => void
  resetKey?: number
}) {
  const containerRef = useRef<HTMLDivElement | null>(null)
  const widgetRef = useRef<string | null>(null)
  const cfg = captchaConfig()

  useEffect(() => {
    if (!cfg.enabled || !cfg.siteKey) return
    const container = containerRef.current
    if (!container) return
    let alive = true
    void renderCaptcha(container, cfg.siteKey, (token) => {
      if (alive) onToken(token)
    }).then((widgetId) => {
      if (!alive) {
        removeCaptcha(widgetId)
        return
      }
      widgetRef.current = widgetId
    })
    return () => {
      alive = false
      removeCaptcha(widgetRef.current)
      widgetRef.current = null
    }
  }, [cfg.enabled, cfg.siteKey, resetKey, onToken])

  if (!cfg.enabled) return null
  return <div ref={containerRef} className="flex justify-center mb-3" dir="ltr" data-testid="captcha-field" />
}
