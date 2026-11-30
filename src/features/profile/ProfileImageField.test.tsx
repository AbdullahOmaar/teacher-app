import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { t } from '../../i18n'
import { ProfileImageField } from './ProfileImageField'

// ============================================================================
// حقل صورة الملف: منتقي ملفات حقيقي بدل حقل الرابط — اختيار يسلم الملف
// فوراً، حالات مصممة للرفع والخطأ، ورابط خارجي قديم يُعرض كما هو.
// ============================================================================

afterEach(() => {
  cleanup()
})

function fileInput(container: HTMLElement): HTMLInputElement {
  const input = container.querySelector('input[type="file"]')
  if (!input) throw new Error('no file input')
  return input as HTMLInputElement
}

describe('ProfileImageField', () => {
  it('بلا قيمة: زر «رفع صورة» ومنتقي يقبل JPG/PNG/WebP فقط', () => {
    const { container } = render(
      <ProfileImageField
        kind="avatar"
        label={t('settings.avatarUrlLabel')}
        value={null}
        uploading={false}
        error={null}
        onPick={() => {}}
        onRemove={() => {}}
      />,
    )
    expect(screen.getByText(t('profile.imgUpload'))).not.toBeNull()
    expect(fileInput(container).getAttribute('accept')).toBe('image/jpeg,image/png,image/webp')
    expect(container.querySelector('input[type="text"]')).toBeNull()
    expect(screen.queryByText(t('profile.deleteAction'))).toBeNull()
  })

  it('اختيار ملف يسلّمه للأب فوراً', () => {
    const onPick = vi.fn()
    const { container } = render(
      <ProfileImageField
        kind="cover"
        label={t('profile.coverLabel')}
        value={null}
        uploading={false}
        error={null}
        onPick={onPick}
        onRemove={() => {}}
      />,
    )
    const file = new File(['x'], 'cover.png', { type: 'image/png' })
    fireEvent.change(fileInput(container), { target: { files: [file] } })
    expect(onPick).toHaveBeenCalledTimes(1)
    expect(onPick).toHaveBeenCalledWith(file)
  })

  it('رابط خارجي قديم يُعرض كمعاينة كما هو + «تغيير الصورة» + حذف', () => {
    const onRemove = vi.fn()
    const { container } = render(
      <ProfileImageField
        kind="avatar"
        label={t('settings.avatarUrlLabel')}
        value="https://example.com/old-avatar.jpg"
        uploading={false}
        error={null}
        onPick={() => {}}
        onRemove={onRemove}
      />,
    )
    const img = container.querySelector('img')
    expect(img?.getAttribute('src')).toBe('https://example.com/old-avatar.jpg')
    expect(screen.getByText(t('profile.imgChange'))).not.toBeNull()
    fireEvent.click(screen.getByText(t('profile.deleteAction')))
    expect(onRemove).toHaveBeenCalledTimes(1)
  })

  it('أثناء الرفع: «جارٍ الرفع…» والمنتقي معطّل', () => {
    const { container } = render(
      <ProfileImageField
        kind="avatar"
        label={t('settings.avatarUrlLabel')}
        value={null}
        uploading
        error={null}
        onPick={() => {}}
        onRemove={() => {}}
      />,
    )
    expect(screen.getByText(t('settings.uploading'))).not.toBeNull()
    expect(fileInput(container).disabled).toBe(true)
  })

  it('خطأ التحقق يظهر كرسالة حقل مصممة', () => {
    render(
      <ProfileImageField
        kind="cover"
        label={t('profile.coverLabel')}
        value={null}
        uploading={false}
        error={t('profile.imgTooLarge')}
        onPick={() => {}}
        onRemove={() => {}}
      />,
    )
    expect(screen.getByRole('alert').textContent).toContain(t('profile.imgTooLarge'))
  })

  it('قيمة غير آمنة مخزّنة لا تصل لـ <img src> أبداً', () => {
    const { container } = render(
      <ProfileImageField
        kind="avatar"
        label={t('settings.avatarUrlLabel')}
        value="javascript:alert(1)"
        uploading={false}
        error={null}
        onPick={() => {}}
        onRemove={() => {}}
      />,
    )
    expect(container.querySelectorAll('img')).toHaveLength(0)
    expect(container.innerHTML).not.toContain('javascript:')
  })
})
