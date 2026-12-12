/**
 * تخزين محادثة المساعد محليًا (عيب 2026-12-11): الـreload كان بيمسح
 * المحادثة كلها، فأي ديمو بيضيع مع أول refresh. بنحفظ الرسائل في
 * localStorage بمفتاح لكل مدرّس، وبنمسحها مع «محادثة جديدة» أو الخروج
 * من الحساب (جهاز مشترك = خصوصية طالب).
 */
const PREFIX = 'mister.assistant.chat.v1.'

export function chatStorageKey(teacherId: string): string {
  return PREFIX + teacherId
}

export function loadChat<T>(key: string): T[] {
  try {
    const raw = window.localStorage.getItem(key)
    if (!raw) return []
    const parsed = JSON.parse(raw)
    if (!Array.isArray(parsed)) return []
    // سقف ٦٠ رسالة: آخر جزء من المحادثة، مش الملف كله
    return parsed.filter((m) => m && typeof m === 'object').slice(-60) as T[]
  } catch {
    return []
  }
}

export function saveChat<T>(key: string, messages: T[]): void {
  try {
    if (messages.length === 0) {
      window.localStorage.removeItem(key)
      return
    }
    window.localStorage.setItem(key, JSON.stringify(messages.slice(-60)))
  } catch {
    // مساحة ممتلئة أو وضع خاص — المحادثة تكمل في الذاكرة بلا تخزين
  }
}

export function clearChat(key: string): void {
  try {
    window.localStorage.removeItem(key)
  } catch {
    // لا شيء
  }
}

export function clearAllChats(): void {
  try {
    const keys: string[] = []
    for (let i = 0; i < window.localStorage.length; i += 1) {
      const k = window.localStorage.key(i)
      if (k && k.startsWith(PREFIX)) keys.push(k)
    }
    for (const k of keys) window.localStorage.removeItem(k)
  } catch {
    // لا شيء
  }
}
