import { beforeEach, describe, expect, it } from 'vitest'
import { clearPendingHandle, peekPendingHandle, savePendingHandle } from './pendingHandle'

const KEY = 'teacher-app-pending-handle-v1'

describe('pendingHandle — اسم المستخدم المعلّق (D121)', () => {
  beforeEach(() => {
    localStorage.clear()
  })

  it('يحفظ الاسم مطبَّعاً ويقرأه بلا مسح', () => {
    savePendingHandle('t1', '  QA_Perf.Probe ')
    expect(peekPendingHandle('t1')).toBe('qa_perf.probe')
    expect(peekPendingHandle('t1')).toBe('qa_perf.probe')
  })

  it('يعزل كل حساب عن الآخر', () => {
    savePendingHandle('t1', 'first_name')
    savePendingHandle('t2', 'second_name')
    expect(peekPendingHandle('t1')).toBe('first_name')
    expect(peekPendingHandle('t2')).toBe('second_name')
    expect(peekPendingHandle('t3')).toBeNull()
  })

  it('يتجاهل الاسم الفارغ فلا يكتب مفتاحاً بلا قيمة', () => {
    savePendingHandle('t1', '   ')
    expect(peekPendingHandle('t1')).toBeNull()
    expect(localStorage.getItem(KEY)).toBeNull()
  })

  it('المسح يزيل الاسم بعد نجاح ادعائه فقط', () => {
    savePendingHandle('t1', 'chosen_name')
    clearPendingHandle('t1')
    expect(peekPendingHandle('t1')).toBeNull()
    // مسح حساب غير موجود لا يكسر شيئاً
    expect(() => clearPendingHandle('nobody')).not.toThrow()
  })

  it('تخزين تالف لا يرمي خطأ', () => {
    localStorage.setItem(KEY, 'not json at all')
    expect(peekPendingHandle('t1')).toBeNull()
    savePendingHandle('t1', 'recovered_name')
    expect(peekPendingHandle('t1')).toBe('recovered_name')
  })
})
