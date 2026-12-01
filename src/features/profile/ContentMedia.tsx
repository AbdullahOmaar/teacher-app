import { useState } from 'react'
import { ExternalLink, Eye, EyeOff, FileText, Globe } from 'lucide-react'
import { t } from '../../i18n'
import { isPdfUrl, linkPreviewParts } from './contentMedia'
import { parseYouTubeUrl } from './youtube'
import { YouTubeEmbed } from './YouTubeEmbed'

/**
 * جسم المحتوى الغني داخل كارت أي عنصر (بند مالك 2026-12-01 15:31:
 * العنصر يعرض محتواه نفسه مش عنوانًا بس):
 * - رابط يوتيوب (فيديو/قائمة) ⇒ واجهة المشغّل بالمصغّرة (Facade).
 * - رابط PDF (كتاب مرفوع أو خارجي) ⇒ بطاقة ملف + «افتح» + «معاينة»
 *   بتتوسع بمشاهد داخلي.
 * - أي رابط تاني ⇒ شريط معاينة (أيقونة الموقع + نطاقه) + زر الفتح.
 */
export function ContentMedia({ url, title }: { url: string; title: string }) {
  const [previewOpen, setPreviewOpen] = useState(false)
  const [faviconFailed, setFaviconFailed] = useState(false)

  if (parseYouTubeUrl(url)) {
    return <YouTubeEmbed url={url} title={title} />
  }

  if (isPdfUrl(url)) {
    const host = linkPreviewParts(url)?.host
    return (
      <div>
        <div className="flex items-center gap-3 rounded-xl bg-soft p-3">
          <span className="flex h-11 w-11 shrink-0 items-center justify-center rounded-lg bg-white text-primary shadow-sm">
            <FileText size={22} />
          </span>
          <div className="min-w-0">
            <div className="text-[14px] font-semibold">{t('profile.contentPdfLabel')}</div>
            {host ? (
              <div className="truncate text-[12px] text-muted" dir="ltr">
                {host}
              </div>
            ) : null}
          </div>
        </div>
        <div className="mt-3 flex items-center gap-4">
          <a
            href={url}
            target="_blank"
            rel="noopener noreferrer"
            className="inline-flex items-center gap-1.5 text-[14px] font-semibold text-primary"
          >
            <ExternalLink size={16} />
            {t('profile.openBookPdf')}
          </a>
          <button
            type="button"
            onClick={() => setPreviewOpen((v) => !v)}
            className="inline-flex cursor-pointer items-center gap-1.5 border-0 bg-transparent p-0 text-[14px] font-semibold text-primary"
          >
            {previewOpen ? <EyeOff size={16} /> : <Eye size={16} />}
            {previewOpen ? t('profile.pdfHidePreview') : t('profile.pdfPreview')}
          </button>
        </div>
        {previewOpen ? (
          <div
            className="mt-3 overflow-hidden rounded-xl bg-soft"
            style={{ height: 420 }}
          >
            <iframe
              src={url}
              title={title}
              className="h-full w-full border-0"
              loading="lazy"
            />
          </div>
        ) : null}
      </div>
    )
  }

  const preview = linkPreviewParts(url)
  return (
    <div>
      {preview ? (
        <div className="mb-3 flex items-center gap-2 text-[12.5px] text-muted">
          {faviconFailed ? (
            <Globe size={16} />
          ) : (
            <img
              src={preview.faviconUrl}
              alt=""
              width={16}
              height={16}
              loading="lazy"
              onError={() => setFaviconFailed(true)}
              className="rounded-sm"
            />
          )}
          <span dir="ltr">{preview.host}</span>
        </div>
      ) : null}
      <a
        href={url}
        target="_blank"
        rel="noopener noreferrer"
        className="inline-flex items-center gap-1.5 text-[14px] font-semibold text-primary"
      >
        <ExternalLink size={16} />
        {t('profile.openExternal')}
      </a>
    </div>
  )
}
