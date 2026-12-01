import { renderHook } from '@testing-library/react'
import { describe, expect, it } from 'vitest'
import {
  hasDirtyForms,
  registerDirtyForm,
  resetDirtyFormsForTests,
  unregisterDirtyForm,
  useDirtyForm,
} from './dirtyForms'

// سجل النماذج المعدّلة (حماية التحديث 2026-12-01): تسجيل/إزالة
// صريحة + خطاف يربط حالة التعديل بعمر المكوّن.
describe('dirtyForms — سجل النماذج المعدّلة', () => {
  it('فارغ ابتداءً، والتسجيل/الإزالة بالمعرّف', () => {
    resetDirtyFormsForTests()
    expect(hasDirtyForms()).toBe(false)
    registerDirtyForm('a')
    registerDirtyForm('b')
    registerDirtyForm('a')
    expect(hasDirtyForms()).toBe(true)
    unregisterDirtyForm('a')
    expect(hasDirtyForms()).toBe(true)
    unregisterDirtyForm('b')
    expect(hasDirtyForms()).toBe(false)
  })

  it('الخطاف: يسجّل ما دام dirty ويزيل عند زواله وعند التفكيك', () => {
    resetDirtyFormsForTests()
    const { rerender, unmount } = renderHook(
      ({ dirty }: { dirty: boolean }) => useDirtyForm('form-1', dirty),
      { initialProps: { dirty: false } },
    )
    expect(hasDirtyForms()).toBe(false)
    rerender({ dirty: true })
    expect(hasDirtyForms()).toBe(true)
    rerender({ dirty: false })
    expect(hasDirtyForms()).toBe(false)
    rerender({ dirty: true })
    expect(hasDirtyForms()).toBe(true)
    unmount()
    expect(hasDirtyForms()).toBe(false)
    resetDirtyFormsForTests()
  })
})
