import { beforeEach, describe, expect, it } from 'vitest'
import {
  chatStorageKey,
  clearAllChats,
  clearChat,
  loadChat,
  saveChat,
} from './chatPersistence'

// عيب 2026-12-11: الـreload كان بيمسح المحادثة. التخزين محلي بمفتاح
// لكل مدرّس، والمسح بيحصل مع «محادثة جديدة» أو الخروج من الحساب.
describe('chatPersistence — المحادثة بتعيش بعد الـreload', () => {
  beforeEach(() => window.localStorage.clear())

  it('بيحفظ ويرجّع نفس الرسائل', () => {
    const key = chatStorageKey('t1')
    saveChat(key, [{ id: 1, role: 'user', text: 'مين عليه متأخرات؟' }])
    expect(loadChat<{ id: number }>(key)).toEqual([
      { id: 1, role: 'user', text: 'مين عليه متأخرات؟' },
    ])
  })

  it('مفتاح كل مدرّس منفصل', () => {
    saveChat(chatStorageKey('t1'), [{ id: 1 }])
    expect(loadChat(chatStorageKey('t2'))).toEqual([])
  })

  it('«محادثة جديدة» بتمسح', () => {
    const key = chatStorageKey('t1')
    saveChat(key, [{ id: 1 }])
    clearChat(key)
    expect(loadChat(key)).toEqual([])
  })

  it('حفظ قايمة فاضية بيمسح المفتاح', () => {
    const key = chatStorageKey('t1')
    saveChat(key, [{ id: 1 }])
    saveChat(key, [])
    expect(window.localStorage.getItem(key)).toBeNull()
  })

  it('الخروج من الحساب بيمسح محادثات كل المدرّسين', () => {
    saveChat(chatStorageKey('t1'), [{ id: 1 }])
    saveChat(chatStorageKey('t2'), [{ id: 2 }])
    clearAllChats()
    expect(loadChat(chatStorageKey('t1'))).toEqual([])
    expect(loadChat(chatStorageKey('t2'))).toEqual([])
  })

  it('بيانات تالفة ما تكسرش الصفحة', () => {
    const key = chatStorageKey('t1')
    window.localStorage.setItem(key, '{not json')
    expect(loadChat(key)).toEqual([])
  })
})
