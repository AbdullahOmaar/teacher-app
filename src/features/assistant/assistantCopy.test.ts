import { describe, expect, it } from 'vitest'
import { assistant as arAssistant } from '../../i18n/ar/assistant'
import { assistant as enAssistant } from '../../i18n/en/assistant'

// ============================================================================
// حارس نسخ المساعد (تصحيح المالك 2026-12-03): ممنوع أي صياغة عجز أو
// إنكار فهم في نصوص المساعد — «مقدرش/مبيعرفش/لا أستطيع/مش فاهم» وأخواتها
// عربياً وإنجليزياً. القدرة غير الجاهزة تُعرض زر «قريبًا» معطّلاً
// (حالة مصممة) ولا تُوصف بجملة عجز أبداً. الفحص على قيم القاموسين
// كاملة حتى لا تتسلل الصياغة لأي مفتاح جديد.
// ============================================================================

const BANNED_PATTERNS: { label: string; re: RegExp }[] = [
  { label: 'مقدرش', re: /مقدرش/ },
  { label: 'مبيعرفش', re: /مبيعرفش/ },
  { label: 'لا أستطيع', re: /لا أستطيع/ },
  { label: 'مش هقدر/مش بقدر', re: /مش (هقدر|بقدر)/ },
  { label: 'لا يمكنني', re: /لا يمكنني/ },
  { label: 'غير قادر', re: /غير قادر/ },
  { label: 'مش فاهم', re: /مش فاهم/ },
  { label: 'لا أفهم', re: /لا أفهم/ },
  { label: "can't", re: /can'?t/i },
  { label: 'cannot', re: /cannot/i },
  { label: 'unable', re: /unable/i },
  { label: "don't understand", re: /don'?t understand/i },
  { label: 'do not understand', re: /do not understand/i },
]

function bannedHits(dict: Record<string, string>): string[] {
  const hits: string[] = []
  for (const [key, value] of Object.entries(dict)) {
    for (const { label, re } of BANNED_PATTERNS) {
      if (re.test(value)) hits.push(`${key} ~ ${label}`)
    }
  }
  return hits
}

describe('assistant copy — no inability phrasing (owner 2026-12-03)', () => {
  it('Arabic assistant dictionary carries no banned formulation', () => {
    expect(bannedHits(arAssistant)).toEqual([])
  })

  it('English assistant dictionary carries no banned formulation', () => {
    expect(bannedHits(enAssistant)).toEqual([])
  })

  it('the soon badge exists in both dictionaries (designed state for unready capabilities)', () => {
    expect(arAssistant.soonBadge).toBe('قريبًا')
    expect(enAssistant.soonBadge).toBe('Soon')
  })
})
