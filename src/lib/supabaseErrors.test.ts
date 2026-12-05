import { describe, expect, it } from 'vitest'
import { t } from '../i18n'
import { displayErrorMessage, errText, friendlyDbError } from './supabaseErrors'

// فجوة 44 (المهمة 7): مسار العميل عند فشل قاعدة البيانات — الخطأ الخام
// لا يصل للمستخدم أبداً؛ رسالة عربية صادقة بدل شاشة مكسورة أو ابتلاع صامت.
describe('friendlyDbError — ترجمة أخطاء قاعدة البيانات لرسائل صادقة', () => {
  it('علّامة بوابة التفعيل (0091) كـ Error = رسالة التصميم الواحدة لا الخام', () => {
    const out = friendlyDbError(new Error('account_not_activated'), 'احتياطي')
    expect(out.message).toBe(t('common.accountNotActivated'))
    expect(out.message).toBe('حسابك لسه مش مفعّل — في انتظار موافقة الإدارة')
  })

  it('علّامة بوابة التفعيل ككائن PostgREST بسيط = نفس رسالة التصميم', () => {
    const out = friendlyDbError(
      { code: 'P0001', message: 'account_not_activated' },
      'احتياطي',
    )
    expect(out.message).toBe(t('common.accountNotActivated'))
  })

  it('انتهاك مفتاح خارجي (23503) عند الحذف = رسالة الحظر العربية لا الخطأ الخام', () => {
    const raw = new Error('update or delete on table "groups" violates foreign key constraint')
    const out = friendlyDbError(Object.assign(raw, { code: '23503' }), 'احتياطي')
    expect(out).toBeInstanceOf(Error)
    expect(out.message).toBe(t('common.deleteBlockedByLinks'))
    expect(out.message).not.toContain('foreign key')
  })

  it('نفس الانتهاك عند الحفظ يستخدم رسالة fkMessage الممررة', () => {
    const out = friendlyDbError({ code: '23503' }, 'احتياطي', 'السجل المرتبط غير موجود — حدّث الصفحة')
    expect(out.message).toBe('السجل المرتبط غير موجود — حدّث الصفحة')
  })

  it('خطأ Error عادي يمرّ كما هو (لا يُبتلع ولا يُستبدل)', () => {
    const raw = new Error('network unreachable')
    expect(friendlyDbError(raw, 'احتياطي')).toBe(raw)
  })

  it('رفع حارس الخصم الخادمي (0092) يصل كرسالة القاموس المصممة نفسها', () => {
    const over = friendlyDbError(new Error('الخصم أكبر من إجمالي الفاتورة'), 'احتياطي')
    expect(over.message).toBe(t('invoices.apiErrorDiscountExceedsTotal'))
    const negative = friendlyDbError(new Error('قيمة الخصم لا يمكن أن تكون سالبة'), 'احتياطي')
    expect(negative.message).toBe(t('invoices.apiErrorDiscountNegative'))
  })

  it('قيمة غير Error (فشل شبكة خام من العميل) تسقط للاحتياطي الموثق', () => {
    expect(friendlyDbError('socket hangup', 'تعذر الاتصال بقاعدة البيانات').message).toBe(
      'تعذر الاتصال بقاعدة البيانات',
    )
    expect(friendlyDbError(null, 'تعذر الاتصال بقاعدة البيانات').message).toBe(
      'تعذر الاتصال بقاعدة البيانات',
    )
  })
})

describe('errText — نص آمن للعرض من أي قيمة مرمية', () => {
  it('Error يرجع رسالته، وغير ذلك رسالة «غير متوقع» المترجمة', () => {
    expect(errText(new Error('رسالة واضحة'))).toBe('رسالة واضحة')
    expect(errText(42)).toBe(t('common.unexpectedError'))
    expect(errText(undefined)).toBe(t('common.unexpectedError'))
  })
})

describe('displayErrorMessage — لا خطأ خام في حالات القراءة (جولة بوس الداخلية)', () => {
  it('خطأ شبكة المتصفح الخام يُستبدل بالاحتياطية المصممة', () => {
    expect(
      displayErrorMessage(new TypeError('Failed to fetch'), 'رسالة مصممة'),
    ).toBe('رسالة مصممة')
  })

  it('كود PostgREST تقني يُستبدل بالاحتياطية', () => {
    expect(
      displayErrorMessage(
        new Error('PGRST116: JSON object requested, multiple rows returned'),
        'رسالة مصممة',
      ),
    ).toBe('رسالة مصممة')
  })

  it('رسالة مصممة من طبقة الترجمة تمر كما هي', () => {
    expect(
      displayErrorMessage(new Error('حسابك لسه مش مفعّل'), 'احتياطي'),
    ).toBe('حسابك لسه مش مفعّل')
  })

  it('قيمة ليست Error تُرجع الاحتياطية', () => {
    expect(displayErrorMessage({ message: 'raw object' }, 'احتياطي')).toBe(
      'احتياطي',
    )
    expect(displayErrorMessage(null, 'احتياطي')).toBe('احتياطي')
  })
})
