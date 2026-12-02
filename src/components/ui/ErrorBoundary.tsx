import { Component, type ErrorInfo, type ReactNode } from 'react'
import { AlertTriangle, RotateCcw } from 'lucide-react'
import { Card } from './Card'
import { Button } from './Button'
import { t } from '../../i18n'
import { reportClientError } from '../../lib/errorReporter'
import { claimCrashAutoReload } from '../../lib/resumeRecovery'
import { readMascotMirror } from '../mascot/useMascotVisible'
import oopsImg from '../../assets/mascot/oops.webp'

interface ErrorBoundaryProps {
  children: ReactNode
}

interface ErrorBoundaryState {
  failed: boolean
  /** فشل تحميل رسمة الأوبس نفسها — السقوط يرجع لدائرة الأيقونة */
  oopsFailed: boolean
  /** إعادة تحميل تلقائية مجدولة (MR-D70) — سطرها يظهر فوق الزر */
  autoReloading: boolean
}

/**
 * حدّ خطأ جذري (3A-302 — §7-A10 «معالج عام برسالة عامة»): قبل هذا المكوّن
 * لم يكن في التطبيق أي ErrorBoundary، فأي انهيار تصيير غير متوقّع كان
 * يعني شاشة بيضاء صامتة. الآن: رسالة عربية عامة (بلا أي تفاصيل تقنية أو
 * بيانات) + زر تحديث كامل للصفحة، والخطأ نفسه يُسجَّل في وحدة التحكم
 * فقط لتشخيص التطوير. يُركَّب مرة واحدة حول <App/> في main.tsx.
 *
 * شخصية دُفّي (خطة الهوية P-5): الحدّ يعمل خارج <App/> — قبل/بلا أي
 * مزوّدات (لا QueryClient ولا جلسة)، فلا يستخدم مكوّن Mascot ولا أي
 * خطاف؛ رؤية الأوبس تتبع مرآة الجهاز المحلية ثم الافتراضي «يظهر» (نفس
 * نمط سبلاش الإقلاع الموثّق في 3A-303)، وسطر الخطأ من §٨ حرفياً.
 *
 * تعافٍ ذاتي (MR-D70 — بند مالك 2026-12-01): أول انهيار يعيد التحميل
 * تلقائياً بعد ٢٫٥ ثانية بحارس lib/resumeRecovery (الرجوع من الخلفية
 * بحالة فاسدة عابرة هو السيناريو الأصلي للعيب)؛ انهيار متكرر داخل
 * النافذة يبقى على هذه البطاقة بزرّها اليدوي — لا حلقات أبداً.
 */
export class ErrorBoundary extends Component<ErrorBoundaryProps, ErrorBoundaryState> {
  state: ErrorBoundaryState = { failed: false, oopsFailed: false, autoReloading: false }

  static getDerivedStateFromError(): Partial<ErrorBoundaryState> {
    return { failed: true }
  }

  componentDidCatch(error: Error, info: ErrorInfo): void {
    console.error('[app] unhandled render error', error, info.componentStack)
    // قياس الأخطاء الداخلي (مهمة 11 — فجوة 21): بلاغ مُجرّد الحمولة
    // لسجل error_reports عبر lib/errorReporter — لا يكسر الحدّ أبداً
    // ومصير فشله موثق هناك (إسقاط صامت حتى تُطبَّق 0053 عند البوابة)
    reportClientError('render', error, info.componentStack)
    // تعافٍ ذاتي (MR-D70 — بند مالك 2026-12-01): أول انهيار يعيد
    // التحميل تلقائياً بعد ثوانٍ (الانهيار عند الرجوع من الخلفية
    // غالباً حالة فاسدة عابرة يصلحها ريلود نظيف) — والحارس في
    // lib/resumeRecovery يمنع الحلقات: انهيار ثانٍ داخل النافذة
    // يبقى على البطاقة اليدوية دي كما هي.
    if (claimCrashAutoReload()) {
      this.setState({ autoReloading: true })
      setTimeout(() => window.location.reload(), 2500)
    }
  }

  render(): ReactNode {
    if (!this.state.failed) return this.props.children
    const showOops = readMascotMirror() !== false && !this.state.oopsFailed
    return (
      <div className="min-h-screen bg-bg text-text flex items-center justify-center p-4">
        <Card className="text-center py-8 max-w-sm w-full">
          {showOops ? (
            <img
              src={oopsImg}
              alt=""
              aria-hidden="true"
              width={92}
              draggable={false}
              onError={() => this.setState({ oopsFailed: true })}
              className="select-none mx-auto mb-2"
              style={{ width: 92, height: 'auto', display: 'block' }}
            />
          ) : (
            <div className="mx-auto mb-3 w-14 h-14 rounded-full bg-bad-soft text-bad-text flex items-center justify-center">
              <AlertTriangle size={28} />
            </div>
          )}
          <div className="type-section text-bad-text mb-1">{t('common.crashTitle')}</div>
          <p className="type-secondary mb-1">{t('mascot.error')}</p>
          <p className="text-muted type-secondary mb-4">{t('common.crashBody')}</p>
          {this.state.autoReloading && (
            <p className="type-secondary font-semibold mb-3" role="status">
              {t('common.crashAutoReloading')}
            </p>
          )}
          <Button variant="soft" onClick={() => window.location.reload()}>
            <RotateCcw size={18} />
            {t('common.crashReload')}
          </Button>
        </Card>
      </div>
    )
  }
}
