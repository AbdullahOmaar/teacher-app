import { beforeEach, describe, expect, it, vi } from 'vitest'
import type { OnlineExamTokenRow } from '../../types/database'
import { t } from '../../i18n'
import { examErrorInfo, examTokenStatus, startExamAttempt, startExamAttemptWithAccount } from './api'

const token = (overrides: Partial<OnlineExamTokenRow>): OnlineExamTokenRow => ({
  id: 'tok1',
  teacher_id: 't1',
  exam_id: 'e1',
  // المخطط الحي: expires_at ‏NOT NULL — كل رابط له انتهاء فعلي (صحّحه COD-1)
  expires_at: '2027-01-01T00:00:00.000Z',
  revoked_at: null,
  last_used_at: null,
  created_at: '2026-11-01T00:00:00.000Z',
  ...overrides,
})

describe('examTokenStatus — حالة رابط الامتحان للعرض', () => {
  it('انتهاء مستقبلي ولا إلغاء = نشط', () => {
    expect(examTokenStatus(token({}))).toBe('active')
  })

  it('انتهاء في المستقبل = نشط', () => {
    expect(
      examTokenStatus(token({ expires_at: new Date(Date.now() + 3_600_000).toISOString() })),
    ).toBe('active')
  })

  it('انتهاء في الماضي = منتهٍ', () => {
    expect(
      examTokenStatus(token({ expires_at: new Date(Date.now() - 1000).toISOString() })),
    ).toBe('expired')
  })

  it('لحظة الانتهاء نفسها = منتهٍ (المقارنة <= الآن)', () => {
    // تثبيت الزمن: بدونه يتقدم Date.now() داخل الدالة بضعة ms فينجح
    // الاختبار مع `<` أيضًا ولا يثبّت الحدودية فعليًا.
    vi.useFakeTimers()
    try {
      const frozen = new Date('2030-06-15T12:00:00.000Z')
      vi.setSystemTime(frozen)
      expect(examTokenStatus(token({ expires_at: frozen.toISOString() }))).toBe('expired')
    } finally {
      vi.useRealTimers()
    }
  })

  it('ملغى صراحة = ملغى حتى لو لم ينتهِ وقته', () => {
    expect(
      examTokenStatus(
        token({
          expires_at: new Date(Date.now() + 3_600_000).toISOString(),
          revoked_at: '2026-11-20T10:00:00.000Z',
        }),
      ),
    ).toBe('revoked')
  })

  it('الإلغاء يغلب الانتهاء أيضاً (ملغى ومنتهٍ معاً = ملغى)', () => {
    expect(
      examTokenStatus(
        token({
          expires_at: new Date(Date.now() - 1000).toISOString(),
          revoked_at: '2026-11-20T10:00:00.000Z',
        }),
      ),
    ).toBe('revoked')
  })
})

// ---------------------------------------------------------------------------
// بدء المحاولة — عقد العميل مع دالتي البدء (الكود 0010/0025 والحساب
// 0121): الحمولة نفسها تُبنى بنفس الخريطة، وأخطاء العمل {error}
// تُرمى برسائلها الخادمية حتى يترجمها examErrorInfo كالمعتاد.
// ---------------------------------------------------------------------------

const rpcH = vi.hoisted(() => ({
  result: { data: null as unknown, error: null as unknown },
  calls: [] as { name: string; args: unknown }[],
}))

vi.mock('../../lib/supabase', () => ({
  db: () => ({
    rpc: (name: string, args: unknown) => {
      rpcH.calls.push({ name, args })
      return Promise.resolve(rpcH.result)
    },
  }),
}))

const startPayload = {
  attempt_id: 'att-1',
  resumed: false,
  attempt_no: 1,
  started_at: '2026-12-03T10:00:00.000Z',
  deadline_at: null,
  duration_minutes: null,
  max_attempts: 2,
  attempts_used: 0,
  student: { name: 'طالب الاختبار' },
  exam: { title: 'امتحان تجريبي', allow_review: false },
  presentation: [{ id: 'q1', text: 'سؤال؟', points: '5', options: ['أ', 'ب'] }],
}

describe('startExamAttemptWithAccount — بدء المحاولة بحساب الطالب (0121)', () => {
  beforeEach(() => {
    rpcH.calls = []
    rpcH.result = { data: startPayload, error: null }
  })

  it('ينادي دالة الحساب بتوكن الامتحان وتوكن الجلسة ويبني النتيجة كمسار الكود', async () => {
    const res = await startExamAttemptWithAccount('EXAMTOK', 'SESSIONTOK')
    expect(rpcH.calls).toEqual([
      {
        name: 'exam_start_attempt_account',
        args: { p_token: 'EXAMTOK', p_session_token: 'SESSIONTOK' },
      },
    ])
    expect(res.attempt_id).toBe('att-1')
    expect(res.student_name).toBe('طالب الاختبار')
    expect(res.exam_title).toBe('امتحان تجريبي')
    expect(res.presentation).toEqual([{ id: 'q1', text: 'سؤال؟', points: 5, options: ['أ', 'ب'] }])
  })

  it('رفض الجمهور {error} يُرمى برسالة الخادم نفسها (طالب مش في مجموعة الامتحان)', async () => {
    rpcH.result = { data: { error: 'student not in exam group' }, error: null }
    await expect(startExamAttemptWithAccount('EXAMTOK', 'SESSIONTOK')).rejects.toThrow(
      'student not in exam group',
    )
  })

  it('جلسة فاسدة تُرمى «portal session invalid» وتُترجم لرسالة الجلسة المصممة', async () => {
    rpcH.result = { data: { error: 'portal session invalid' }, error: null }
    const err = await startExamAttemptWithAccount('EXAMTOK', 'DEADTOK').catch((e: unknown) => e)
    expect(err).toBeInstanceOf(Error)
    expect(examErrorInfo(err).title).toBe(t('exams.apiErrSessionInvalidTitle'))
    expect(examErrorInfo(err).hint).toBe(t('exams.apiErrSessionInvalidHint'))
  })

  it('حساب غير الطالب يُترجم لرسالة «محتاج حساب طالب»', async () => {
    rpcH.result = { data: { error: 'student account required' }, error: null }
    const err = await startExamAttemptWithAccount('EXAMTOK', 'GTOK').catch((e: unknown) => e)
    expect(examErrorInfo(err).title).toBe(t('exams.apiErrStudentAccountTitle'))
  })
})

describe('startExamAttempt — مسار الكود كما هو بعد استخراج الخريطة المشتركة', () => {
  beforeEach(() => {
    rpcH.calls = []
    rpcH.result = { data: startPayload, error: null }
  })

  it('ينادي exam_start_attempt بالتوكن والكود ويبني نفس النتيجة', async () => {
    const res = await startExamAttempt('EXAMTOK', 'E2DY27UC')
    expect(rpcH.calls).toEqual([
      { name: 'exam_start_attempt', args: { p_token: 'EXAMTOK', p_student_code: 'E2DY27UC' } },
    ])
    expect(res.attempt_id).toBe('att-1')
    expect(res.student_name).toBe('طالب الاختبار')
  })
})
