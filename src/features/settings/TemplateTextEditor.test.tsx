import { createRef } from 'react'
import { act, cleanup, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { TEMPLATE_KEY_ATTR, serializeEditorContent } from './templateInsert'
import { TemplateTextEditor, type TemplateTextEditorHandle } from './TemplateTextEditor'

/**
 * إصلاح المالك 2026-12-03 (من معاينته الحية): متغيرات قالب رسالة
 * الإيصال كانت بتظهر جوه نص المحرر خاماً ({guardian}…) فبقت شرائح
 * موسومة بكلمتها العربية وبلون شرائح المنتقي — والنص المخزَّن يفضل
 * بالمفاتيح الخام (ذهاب وعودة متطابقان).
 */

const FULL_TEMPLATE =
  'أهلاً {guardian}، إيصال الطالب {name} عن {period}: المدفوع {paid} من {total}، والمتبقي {balance}. شكراً لك.'

const LABELS: Record<string, string> = {
  '{guardian}': 'ولي الأمر',
  '{name}': 'اسم الطالب',
  '{period}': 'الشهر',
  '{paid}': 'المدفوع',
  '{total}': 'الإجمالي',
  '{balance}': 'المتبقي',
}

afterEach(cleanup)

function renderEditor(value: string, onChange = vi.fn()) {
  const utils = render(
    <TemplateTextEditor value={value} onChange={onChange} ariaLabel="قالب رسالة واتساب" />,
  )
  const editor = screen.getByRole('textbox')
  return { ...utils, editor, onChange }
}

describe('TemplateTextEditor — شرائح المتغيرات الموسومة', () => {
  it('بيعرض كل متغير شريحة بكلمته العربية — ومفيش مفتاح خام مرئي في أي مكان', () => {
    const { editor } = renderEditor(FULL_TEMPLATE)
    for (const [key, label] of Object.entries(LABELS)) {
      const chip = editor.querySelector(`[${TEMPLATE_KEY_ATTR}="${key}"]`)
      expect(chip).not.toBeNull()
      expect(chip?.textContent).toBe(label)
      expect(chip?.className).toContain('bg-soft')
      expect(chip?.getAttribute('contenteditable')).toBe('false')
    }
    // انحدار ممنوع: لا أقواس ولا أسماء إنجليزية في النص المرئي كله
    expect(editor.textContent).not.toMatch(/\{[a-zA-Z][a-zA-Z0-9_]*\}/)
    expect(editor.textContent).toContain('ولي الأمر')
    expect(editor.textContent).toContain('شكراً لك.')
  })

  it('التحميل بيحافظ على النص الخام بالظبط (تسلسل المحتوى = الأصل)', () => {
    const { editor } = renderEditor(FULL_TEMPLATE)
    expect(serializeEditorContent(editor)).toBe(FULL_TEMPLATE)
  })

  it('الكتابة جنب الشرائح بترجع نصاً خاماً بنفس المفاتيح', () => {
    const { editor, onChange } = renderEditor(FULL_TEMPLATE)
    editor.appendChild(document.createTextNode(' — تم'))
    fireEvent.input(editor)
    expect(onChange).toHaveBeenLastCalledWith(`${FULL_TEMPLATE} — تم`)
  })

  it('مسح شريحة بيشيل مفتاحها من النص الخام ويسيب الباقي سليم', () => {
    const { editor, onChange } = renderEditor(FULL_TEMPLATE)
    const chip = editor.querySelector(`[${TEMPLATE_KEY_ATTR}="{paid}"]`)
    chip?.remove()
    fireEvent.input(editor)
    const raw = onChange.mock.calls.at(-1)?.[0] as string
    expect(raw).not.toContain('{paid}')
    expect(raw).toContain('{total}')
    expect(raw).toContain('{guardian}')
  })

  it('insertVariable بيدرج شريحة موسومة في الآخر (بلا مؤشر محفوظ) والمخزَّن بياخد المفتاح الخام', () => {
    const ref = createRef<TemplateTextEditorHandle>()
    const onChange = vi.fn()
    render(
      <TemplateTextEditor
        ref={ref}
        value="المتبقي {balance}"
        onChange={onChange}
        ariaLabel="قالب رسالة واتساب"
      />,
    )
    act(() => {
      ref.current?.insertVariable('{period}')
    })
    expect(onChange).toHaveBeenLastCalledWith('المتبقي {balance}{period}')
    const editor = screen.getByRole('textbox')
    const chip = editor.querySelector(`[${TEMPLATE_KEY_ATTR}="{period}"]`)
    expect(chip?.textContent).toBe('الشهر')
    expect(editor.textContent).not.toMatch(/\{[a-zA-Z][a-zA-Z0-9_]*\}/)
  })

  it('قالب فيه كل المتغيرات + سطر جديد بيتحمل ويرجع زي ما هو', () => {
    const tpl = `${FULL_TEMPLATE}\nللاستفسار رد على الرسالة دي {name}`
    const { editor } = renderEditor(tpl)
    expect(serializeEditorContent(editor)).toBe(tpl)
    expect(editor.querySelectorAll(`[${TEMPLATE_KEY_ATTR}]`)).toHaveLength(7)
  })
})
