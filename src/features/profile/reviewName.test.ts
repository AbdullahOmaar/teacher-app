import { describe, expect, it } from 'vitest'
import { firstNameOnly } from './reviewName'

describe('firstNameOnly — اسم المقيّم على الصفحة العامة', () => {
  it('ياخد الاسم الأول من اسم كامل', () => {
    expect(firstNameOnly('أحمد محمد علي')).toBe('أحمد')
  })

  it('يسيب الاسم المفرد زي ما هو', () => {
    expect(firstNameOnly('أحمد')).toBe('أحمد')
  })

  it('ينظّف المسافات الزايدة في الطرفين', () => {
    expect(firstNameOnly('  سارة عبد الله  ')).toBe('سارة')
  })

  it('يرجع فاضي لاسم فاضي أو مسافات', () => {
    expect(firstNameOnly('')).toBe('')
    expect(firstNameOnly('   ')).toBe('')
  })

  it('يرجع فاضي لغياب الاسم (null/undefined)', () => {
    expect(firstNameOnly(null)).toBe('')
    expect(firstNameOnly(undefined)).toBe('')
  })

  it('يتعامل مع مسافة غير فاصلة (nbsp) بين الاسمين', () => {
    expect(firstNameOnly('منى\u00a0حسن')).toBe('منى')
  })
})
