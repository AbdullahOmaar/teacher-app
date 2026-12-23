/**
 * حالة فتح/قفل مربّعات الكتابة (3A — شكوى المالك 2026-12-13: مربّع
 * التذكرة «واخد الشاشة كلها»). القفل هو الافتراضي: المربّع المفتوح
 * ياخد مساحة قائمة الرسائل، فبيبدأ مقفولاً ويتفتح بلمسة.
 *
 * الحالة تُحفظ للجلسة فقط (sessionStorage لا localStorage): قفل
 * الصفحة ثم العودة لها في نفس الجلسة يرجعها كما تركها المستخدم،
 * وجلسة جديدة تبدأ مقفولة. التخزين قد يُحجب (وضع خاص) — الحالة في
 * الذاكرة تكفي حينها.
 */

const PREFIX = 'composer-open:'

export function readComposerOpen(key: string): boolean {
  try {
    return sessionStorage.getItem(PREFIX + key) === '1'
  } catch {
    return false
  }
}

export function writeComposerOpen(key: string, open: boolean): void {
  try {
    sessionStorage.setItem(PREFIX + key, open ? '1' : '0')
  } catch {
    // التخزين محجوب — الحالة في الذاكرة تكفي
  }
}
