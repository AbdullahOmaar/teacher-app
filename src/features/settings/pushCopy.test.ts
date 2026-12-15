import { describe, expect, it } from 'vitest'
import { t } from '../../i18n'

/**
 * QA-3: شاشة الإشعارات كانت بتقول في نفس الوقت «الإشعارات مش مضبوطة» و
 * «آخر ملخص اتبعت بتاريخ …» — جملتين صح لكن معناهم متناقض للمستخدم.
 * النص غير المضبوط بقى يوضّح القناة اللي شغالة فعلًا (الملخص اليومي)،
 * والاختبار ده بيمنع رجوع التناقض لو حد عدّل النص بعدين.
 */
describe('نص «الإشعارات مش متاحة» (QA-3)', () => {
  it('بيوضّح إن الملخص اليومي لسه شغال بدل ما يناقضه', () => {
    expect(t('settings.pushUnconfigured')).toContain(t('settings.digestTitle'))
  })

  it('نص البوابة بيوجّه لشاشة الإشعارات بدل ما يقول إن كل حاجة واقفة', () => {
    const portalCopy = t('components.pushUnconfigured')
    expect(portalCopy).not.toBe(t('settings.pushUnconfigured'))
    expect(portalCopy.length).toBeGreaterThan(40)
  })
})
