import { describe, expect, it } from 'vitest'
import {
  dismissUpdateAvailable,
  getUpdateAvailableSnapshot,
  getUpdateDismissedSnapshot,
  markUpdateAvailable,
  resetUpdateAvailableForTests,
} from './updateAvailable'

// إشارة «نسخة جديدة جاهزة» (التحديث الذاتي 2026-12-01): رفع واحد
// أحادي الاتجاه داخل الجلسة، وتأجيل يخفي الشريط لجلسة الصفحة فقط.
describe('updateAvailable — إشارة النسخة الجديدة الجاهزة', () => {
  it('تبدأ مطفأة وغير مؤجلة', () => {
    resetUpdateAvailableForTests()
    expect(getUpdateAvailableSnapshot()).toBe(false)
    expect(getUpdateDismissedSnapshot()).toBe(false)
  })

  it('الرفع يشعل الإشارة ويبقى ثابتًا عند التكرار', () => {
    resetUpdateAvailableForTests()
    markUpdateAvailable()
    markUpdateAvailable()
    expect(getUpdateAvailableSnapshot()).toBe(true)
    expect(getUpdateDismissedSnapshot()).toBe(false)
  })

  it('التأجيل مستقل: يخفي الشريط ولا يطفئ كشف النسخة', () => {
    resetUpdateAvailableForTests()
    markUpdateAvailable()
    dismissUpdateAvailable()
    dismissUpdateAvailable()
    expect(getUpdateAvailableSnapshot()).toBe(true)
    expect(getUpdateDismissedSnapshot()).toBe(true)
  })

  it('التصفير يعيد الحالتين للصفر', () => {
    markUpdateAvailable()
    dismissUpdateAvailable()
    resetUpdateAvailableForTests()
    expect(getUpdateAvailableSnapshot()).toBe(false)
    expect(getUpdateDismissedSnapshot()).toBe(false)
  })
})
