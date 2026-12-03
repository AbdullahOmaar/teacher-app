import { describe, expect, it } from 'vitest'
import {
  formatDurationSeconds,
  parseDurationLabelSeconds,
  totalDurationLabel,
} from './lessons'

// اختبارات وحدة لمساعدات مدة الدروس النقية (0113): فهم تسميات
// الساعة M:SS وH:MM:SS (ASCII وعربي مشرقي) وحساب الإجمالي —
// النص الحر يبقى للعرض كما هو ولا يدخل أي حساب.

describe('parseDurationLabelSeconds', () => {
  it('يفهم M:SS', () => {
    expect(parseDurationLabelSeconds('12:30')).toBe(750)
    expect(parseDurationLabelSeconds('0:45')).toBe(45)
    expect(parseDurationLabelSeconds(' 7:05 ')).toBe(425)
  })

  it('يفهم H:MM:SS', () => {
    expect(parseDurationLabelSeconds('1:05:00')).toBe(3900)
    expect(parseDurationLabelSeconds('2:00:09')).toBe(7209)
  })

  it('يفهم الأرقام العربية المشرقية', () => {
    expect(parseDurationLabelSeconds('١٢:٣٠')).toBe(750)
    expect(parseDurationLabelSeconds('١:٠٥:٠٠')).toBe(3900)
  })

  it('يرفض النص الحر والأشكال الفاسدة بـ null', () => {
    expect(parseDurationLabelSeconds('١٥ دقيقة')).toBeNull()
    expect(parseDurationLabelSeconds('15 دقيقة')).toBeNull()
    expect(parseDurationLabelSeconds('12:60')).toBeNull()
    expect(parseDurationLabelSeconds('1:2:3:4')).toBeNull()
    expect(parseDurationLabelSeconds('12:5')).toBeNull()
    expect(parseDurationLabelSeconds('abc')).toBeNull()
    expect(parseDurationLabelSeconds('')).toBeNull()
    expect(parseDurationLabelSeconds(null)).toBeNull()
    expect(parseDurationLabelSeconds(undefined)).toBeNull()
  })
})

describe('formatDurationSeconds / totalDurationLabel', () => {
  it('ينسّق تحت الساعة M:SS وفوقها H:MM:SS', () => {
    expect(formatDurationSeconds(45)).toBe('0:45')
    expect(formatDurationSeconds(750)).toBe('12:30')
    expect(formatDurationSeconds(3900)).toBe('1:05:00')
  })

  it('يجمع التسميات القابلة للفهم ويتخطى النص الحر', () => {
    expect(
      totalDurationLabel([
        { durationLabel: '10:00' },
        { durationLabel: '٢:٣٠' },
        { durationLabel: '١٥ دقيقة' },
        { durationLabel: null },
      ]),
    ).toBe('12:30')
  })

  it('الإجمالي فوق الساعة يتنسّق H:MM:SS', () => {
    expect(
      totalDurationLabel([{ durationLabel: '40:00' }, { durationLabel: '30:00' }]),
    ).toBe('1:10:00')
  })

  it('لا تسمية قابلة للفهم ⇒ null (لا صفر مضلّل)', () => {
    expect(totalDurationLabel([])).toBeNull()
    expect(totalDurationLabel([{ durationLabel: null }])).toBeNull()
    expect(totalDurationLabel([{ durationLabel: 'ربع ساعة' }])).toBeNull()
  })
})
