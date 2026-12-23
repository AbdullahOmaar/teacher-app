import { cleanup, fireEvent, render, screen, within } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { MemoryRouter, Route, Routes } from 'react-router-dom'
import { afterEach, beforeEach, describe, expect, it } from 'vitest'
import { t } from '../../i18n'
import { ADMIN_INTRO_KEY } from './adminIntro'
import { AdminLayout } from './AdminLayout'

// ============================================================================
// هيكل منطقة الأدمن (التصميم أ — اعتماد المالك 2026-12-12):
// بار ثابت + ستة تبويبات بأسماء قصيرة ظاهرة مرة واحدة، شرح اللوحة في
// كارت «أول زيارة» قابل للإغلاق وورقة معلومات من ⓘ، وزر «رجوع للتطبيق»
// (طلب مالك 2026-12-03) باقٍ كما هو في البار نفسه.
// ============================================================================

beforeEach(() => {
  localStorage.clear()
})

afterEach(() => {
  cleanup()
  localStorage.clear()
})

function renderAdmin(initialPath: string) {
  // AdminLayout بقى بيقرأ حالة «هل الحساب له صف مدرس؟» (مدخل إنشاء الملف
  // للأدمن) — فالمزوّد مطلوب في الاختبار، بلا إعادة محاولة شبكية.
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } })
  return render(
    <QueryClientProvider client={qc}>
    <MemoryRouter initialEntries={[initialPath]}>
      <Routes>
        <Route path="/" element={<div>APP HOME</div>} />
        <Route path="/admin" element={<AdminLayout />}>
          <Route index element={<div>DASHBOARD PAGE</div>} />
          <Route path="teachers" element={<div>TEACHERS PAGE</div>} />
        </Route>
      </Routes>
    </MemoryRouter>
    </QueryClientProvider>,
  )
}

describe('AdminLayout — زر رجوع للتطبيق', () => {
  it('ظاهر في ترويسة الأدمن بالتسمية، وهدفه الرئيسية، والنقر يرجّع للتطبيق', () => {
    renderAdmin('/admin')
    const link = screen.getByRole('link', { name: 'رجوع للتطبيق' })
    expect(link.getAttribute('href')).toBe('/')
    fireEvent.click(link)
    expect(screen.getByText('APP HOME')).toBeTruthy()
  })

  it('ظاهر على الصفحات الفرعية كمان (جزء من الهيكل مش من صفحة واحدة)', () => {
    renderAdmin('/admin/teachers')
    expect(screen.getByText('TEACHERS PAGE')).toBeTruthy()
    const link = screen.getByRole('link', { name: 'رجوع للتطبيق' })
    expect(link.getAttribute('href')).toBe('/')
  })
})

describe('AdminLayout — صف التبويبات (التصميم أ)', () => {
  it('السبعة ظاهرين مرة واحدة بالأسماء القصيرة، بلا أسماء الصفحات الطويلة', () => {
    renderAdmin('/admin')
    const nav = screen.getByRole('navigation', { name: 'لوحة أدمن المنصة' })
    const links = within(nav).getAllByRole('link')
    expect(links).toHaveLength(7)
    const labels = links.map((l) => l.textContent?.trim())
    expect(labels).toEqual(['لوحة القيادة', 'المدرسون', 'الخطط', 'التدقيق', 'الأقسام', 'الفريق', 'النسخ'])
    // الأسماء الطويلة القديمة ما تسرّبتش لصف التبويبات
    expect(within(nav).queryByText('سجل التدقيق')).toBeNull()
    expect(within(nav).queryByText('الخطط والفيتشرز')).toBeNull()
    expect(within(nav).queryByText('أقسام اللوحة')).toBeNull()
    expect(within(nav).queryByText('فريق الأدمن')).toBeNull()
  })

  it('التبويب النشط معلَّم aria-current، والبقية لأ', () => {
    renderAdmin('/admin/teachers')
    const nav = screen.getByRole('navigation', { name: 'لوحة أدمن المنصة' })
    const links = within(nav).getAllByRole('link')
    const active = links.filter((l) => l.getAttribute('aria-current') === 'page')
    expect(active).toHaveLength(1)
    expect(active[0].textContent?.trim()).toBe('المدرسون')
  })

  it('عناوين الصفحات ما اتغيّرتش — التبويب «الخطط» بس، وعنوان الصفحة فضل كامل', () => {
    expect(t('platformAdmin.tab.plans')).toBe('الخطط')
    expect(t('platformAdmin.navPlans')).toBe('الخطط والفيتشرز')
    expect(t('platformAdmin.tab.audit')).toBe('التدقيق')
    expect(t('platformAdmin.navAudit')).toBe('سجل التدقيق')
  })
})

describe('AdminLayout — شرح اللوحة (كارت أول زيارة + ورقة المعلومات)', () => {
  const intro = t('platformAdmin.intro')

  it('الكارت ظاهر بنفس نص الشرح، و× يقفله ويثبّت الإغلاق على الجهاز', () => {
    renderAdmin('/admin')
    expect(screen.getByText(intro)).toBeTruthy()

    fireEvent.click(screen.getByRole('button', { name: 'إغلاق الشرح' }))
    expect(screen.queryByText(intro)).toBeNull()
    expect(localStorage.getItem(ADMIN_INTRO_KEY)).toBe('1')

    // إعادة التركيب: الكارت ما بيرجعش تاني
    cleanup()
    renderAdmin('/admin')
    expect(screen.queryByText(intro)).toBeNull()
  })

  it('أيقونة المعلومات بتفتح ورقة فيها نفس النص وزرار «فهمت» بيقفلها', () => {
    renderAdmin('/admin')
    fireEvent.click(screen.getByRole('button', { name: 'عن لوحة الأدمن' }))

    const dialog = screen.getByRole('dialog')
    expect(within(dialog).getByText(intro)).toBeTruthy()

    fireEvent.click(within(dialog).getByRole('button', { name: 'فهمت' }))
    expect(screen.queryByRole('dialog')).toBeNull()
    // الورقة ما بتغيّرش حالة الكارت — ده إغلاق عرض مؤقت مش إغلاق الشرح
    expect(screen.getByText(intro)).toBeTruthy()
    expect(localStorage.getItem(ADMIN_INTRO_KEY)).toBeNull()
  })

  it('الشرح متاح من ⓘ حتى بعد إغلاق الكارت', () => {
    localStorage.setItem(ADMIN_INTRO_KEY, '1')
    renderAdmin('/admin')
    expect(screen.queryByText(intro)).toBeNull()

    fireEvent.click(screen.getByRole('button', { name: 'عن لوحة الأدمن' }))
    expect(within(screen.getByRole('dialog')).getByText(intro)).toBeTruthy()
  })
})
