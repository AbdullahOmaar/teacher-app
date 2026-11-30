import { useEffect, useRef } from 'react'
import { ImagePlus } from 'lucide-react'
import { Button } from '../../components/ui/Button'
import { FieldError } from '../../components/ui/form'
import { t } from '../../i18n'
import { safeImageUrl } from '../../lib/imageUrl'
import type { ProfileImageKind } from './api'

/**
 * حقل صورة ملف (شخصية/غلاف) بنمط رفع الشعار: معاينة + زر رفع يفتح منتقي
 * ملفات الجهاز + حذف — بلا أي حقل رابط (أمر المالك 2026-11-30 «بلاش
 * اللينكات»). الاختيار يُسلَّم للأب فوراً (onPick) فالرفع والحفظ التلقائي
 * عنده؛ الحالات المصممة هنا: «جارٍ الرفع…» أثناء الرفع وخطأ الحقل تحت
 * الزر — لا خطأ خاماً أبداً. القيمة المعروضة تمر عبر safeImageUrl فتبقى
 * الروابط الخارجية القديمة معروضة كما هي (توافق خلفي بلا ترحيل بيانات).
 */
export function ProfileImageField({
  kind,
  label,
  hint,
  value,
  uploading,
  error,
  autoFocus,
  onPick,
  onRemove,
}: {
  kind: ProfileImageKind
  label: string
  hint?: string
  value: string | null
  uploading: boolean
  error: string | null
  autoFocus?: boolean
  onPick: (file: File) => void
  onRemove: () => void
}) {
  const labelRef = useRef<HTMLLabelElement | null>(null)
  useEffect(() => {
    if (autoFocus) labelRef.current?.focus()
  }, [autoFocus])

  const shown = safeImageUrl(value)

  return (
    <div className="mb-3">
      <span className="block text-[13.5px] leading-[1.7] text-muted font-semibold mb-1">
        {label}
      </span>
      <div className="flex items-center gap-2">
        {shown ? (
          <img
            src={shown}
            alt=""
            className={
              kind === 'cover'
                ? 'w-20 h-12 rounded-xl object-cover border border-border shrink-0'
                : 'w-12 h-12 rounded-full object-cover border border-border shrink-0'
            }
          />
        ) : (
          <span
            className={
              kind === 'cover'
                ? 'w-20 h-12 rounded-xl bg-soft border border-border shrink-0'
                : 'w-12 h-12 rounded-full bg-soft border border-border shrink-0'
            }
          />
        )}
        <label
          ref={labelRef}
          tabIndex={-1}
          className="flex-1 inline-flex items-center justify-center gap-2 min-h-[48px] rounded-xl bg-primary text-on-primary font-semibold text-[15px] cursor-pointer px-3 outline-none"
        >
          <ImagePlus size={20} />
          {uploading
            ? t('settings.uploading')
            : value
              ? t('profile.imgChange')
              : t('profile.imgUpload')}
          <input
            type="file"
            accept="image/jpeg,image/png,image/webp"
            className="hidden"
            disabled={uploading}
            onChange={(e) => {
              const file = e.target.files?.[0]
              e.target.value = ''
              if (file) onPick(file)
            }}
          />
        </label>
        {value ? (
          <Button
            variant="ghost"
            className="min-h-[48px] text-[13.5px] text-bad-text"
            disabled={uploading}
            onClick={onRemove}
          >
            {t('profile.deleteAction')}
          </Button>
        ) : null}
      </div>
      {hint ? <p className="text-muted text-[12.5px] mt-1">{hint}</p> : null}
      {error ? <FieldError message={error} /> : null}
    </div>
  )
}
