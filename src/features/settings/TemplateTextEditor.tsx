import {
  forwardRef,
  useEffect,
  useImperativeHandle,
  useRef,
  type ClipboardEvent,
  type KeyboardEvent,
} from 'react'
import { t } from '../../i18n'
import { RECEIPT_TEMPLATE_KEYS } from '../invoices/api'
import {
  TEMPLATE_KEY_ATTR,
  parseTemplateSegments,
  serializeEditorContent,
} from './templateInsert'

// ===========================================================================
// محرر نص قالب رسالة الإيصال (إصلاح مالك 2026-12-03 من معاينته
// الحية): المتغيرات كانت بتظهر جوه النص خاماً ({guardian}…) فبقت
// شرائح موسومة بكلمتها العربية بس وبلون شرائح المنتقي (bg-soft) —
// بلا أقواس ولا أسماء إنجليزية في أي موضع مرئي. الشريحة عنصر واحد
// غير قابل للتحرير من جواه (contentEditable=false) فبتتحرك وتتمسح
// كوحدة واحدة زي ما ذرّية بند المالك 25 كانت عايزة. النص المخزَّن
// ما اتغيرش: المحرر بيبني محتواه من النص الخام (parseTemplateSegments)
// وبيسلسل أي تعديل راجعاً لنفس الصيغة الخام بالظبط
// (serializeEditorContent) — خط التعويض والحفظ بلا أي تغيير.
// المحتوى بيتبني بأوامر DOM مباشرة (مش أبناء React) لأن محتوى
// contentEditable بيتعدل من المتصفح نفسه أثناء الكتابة؛ إعادة البناء
// بتحصل بس عند تغيير خارجي للقيمة (تحميل الإعدادات مثلاً)، والتغيير
// الصادر من الكتابة نفسها قيمته مطابقة للمحتوى فلا يعيد البناء.
// ===========================================================================

const KNOWN_KEYS: ReadonlySet<string> = new Set(
  RECEIPT_TEMPLATE_KEYS.map(({ key }) => key),
)

const LABEL_BY_KEY: ReadonlyMap<string, string> = new Map(
  RECEIPT_TEMPLATE_KEYS.map(({ key, labelKey }) => [key, t(labelKey)]),
)

/** كلاس شريحة المتغير جوه النص — نفس لون شرائح المنتقي تحت المحرر */
const CHIP_CLASS =
  'mx-0.5 inline-block select-none whitespace-nowrap rounded-full bg-soft px-2 align-baseline text-[13px] font-semibold leading-[1.55] text-primary'

function buildChip(key: string): HTMLSpanElement {
  const span = document.createElement('span')
  span.setAttribute(TEMPLATE_KEY_ATTR, key)
  span.setAttribute('contenteditable', 'false')
  span.className = CHIP_CLASS
  // التسمية من كتالوج المفاتيح نفسه (مصدر الحقيقة الوحيد)؛ المفتاح
  // الخام لا يظهر نصاً أبداً — بيتحفظ في خاصية البيانات بس.
  span.textContent = LABEL_BY_KEY.get(key) ?? key
  return span
}

export interface TemplateTextEditorHandle {
  /** إدراج متغير عند المؤشر المحفوظ (أو في الآخر لو مفيش مؤشر) */
  insertVariable: (key: string) => void
  focus: () => void
}

export const TemplateTextEditor = forwardRef<
  TemplateTextEditorHandle,
  {
    /** النص الخام المخزَّن (بالمفاتيح {key}) */
    value: string
    /** أي تعديل — بالنص الخام بنفس صيغة التخزين بالظبط */
    onChange: (raw: string) => void
    ariaLabel: string
  }
>(function TemplateTextEditor({ value, onChange, ariaLabel }, ref) {
  const editorRef = useRef<HTMLDivElement | null>(null)
  /** آخر نص خام صادر من المحرر نفسه أو مبني منه — لمنع إعادة بناء لولبية */
  const lastRawRef = useRef<string | null>(null)
  const savedRangeRef = useRef<Range | null>(null)

  const rebuildFrom = (raw: string) => {
    const el = editorRef.current
    if (!el) return
    el.replaceChildren()
    for (const seg of parseTemplateSegments(raw, KNOWN_KEYS)) {
      el.appendChild(
        seg.kind === 'text' ? document.createTextNode(seg.text) : buildChip(seg.key),
      )
    }
    lastRawRef.current = raw
  }

  // بناء أولي + أي تغيير خارجي للقيمة؛ تغيير الكتابة نفسه قيمته
  // مطابقة لآخر خام صادر فبيتخطى.
  useEffect(() => {
    if (value !== lastRawRef.current) rebuildFrom(value)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [value])

  const emit = () => {
    const el = editorRef.current
    if (!el) return
    const raw = serializeEditorContent(el)
    lastRawRef.current = raw
    onChange(raw)
  }

  const saveSelection = () => {
    const el = editorRef.current
    const sel = window.getSelection()
    if (!el || !sel || sel.rangeCount === 0) return
    const range = sel.getRangeAt(0)
    if (el.contains(range.startContainer)) {
      savedRangeRef.current = range.cloneRange()
    }
  }

  /** مدى إدراج صالح جوه المحرر: المحفوظ لو لسه متصل، وإلا آخر المحتوى */
  const insertionRange = (): Range => {
    const el = editorRef.current!
    const saved = savedRangeRef.current
    if (saved && el.contains(saved.startContainer)) return saved.cloneRange()
    const range = document.createRange()
    range.selectNodeContents(el)
    range.collapse(false)
    return range
  }

  const placeCaret = (node: Node, offset: number) => {
    const sel = window.getSelection()
    if (!sel) return
    const range = document.createRange()
    range.setStart(node, offset)
    range.collapse(true)
    sel.removeAllRanges()
    sel.addRange(range)
    savedRangeRef.current = range.cloneRange()
  }

  useImperativeHandle(ref, () => ({
    focus: () => editorRef.current?.focus(),
    insertVariable: (key: string) => {
      const el = editorRef.current
      if (!el) return
      // المدى بيتحسب قبل التركيز: إعادة التركيز قد تحرك تحديد
      // المتصفح لبداية المحتوى فتلخبط موضع الإدراج المحفوظ.
      const range = insertionRange()
      el.focus()
      if (!range.collapsed) range.deleteContents()
      const chip = buildChip(key)
      const anchor = document.createTextNode('')
      const frag = document.createDocumentFragment()
      frag.append(chip, anchor)
      range.insertNode(frag)
      placeCaret(anchor, 0)
      emit()
    },
  }))

  const handleKeyDown = (e: KeyboardEvent<HTMLDivElement>) => {
    if (e.key !== 'Enter') return
    // سطر جديد كنص صريح (\n) بدل عناصر كتلية من المتصفح — عشان
    // التسلسل يفضل مطابقاً لصيغة التخزين (نفس سلوك الـtextarea).
    e.preventDefault()
    const el = editorRef.current
    if (!el) return
    const range = insertionRange()
    if (!range.collapsed) range.deleteContents()
    const nl = document.createTextNode('\n')
    range.insertNode(nl)
    placeCaret(nl, 1)
    emit()
  }

  const handlePaste = (e: ClipboardEvent<HTMLDivElement>) => {
    // لصق نصي فقط — بلا HTML غريب يكسر التسلسل.
    e.preventDefault()
    const text = e.clipboardData.getData('text/plain')
    if (!text) return
    const range = insertionRange()
    if (!range.collapsed) range.deleteContents()
    const node = document.createTextNode(text)
    range.insertNode(node)
    placeCaret(node, text.length)
    emit()
  }

  return (
    <div
      ref={editorRef}
      role="textbox"
      aria-multiline="true"
      aria-label={ariaLabel}
      contentEditable
      suppressContentEditableWarning
      onInput={emit}
      onKeyUp={saveSelection}
      onMouseUp={saveSelection}
      onFocus={saveSelection}
      onKeyDown={handleKeyDown}
      onPaste={handlePaste}
      onBlur={() => {
        // أي مفتاح معروف اتكتب حرفياً بإيد المدرس بيتحول لشريحة
        // موسومة عند مغادرة الحقل — النص الخام نفسه بلا أي تغيير.
        const el = editorRef.current
        if (el) rebuildFrom(serializeEditorContent(el))
      }}
      className="w-full cursor-text whitespace-pre-wrap break-words rounded-xl border border-border-interactive bg-card px-3 py-2 text-[15px] leading-[1.75] text-text outline-none focus:border-primary-d focus:ring-2 focus:ring-primary-d/35 min-h-[94px]"
    />
  )
})
