import { normalizeHandleInput } from '../../lib/handle'

// ===========================================================================
// اسم المستخدم المعلّق (D121): الحساب الجديد يُنشأ غير مفعّل، وبوابة
// التفعيل (0091) ترفض أي كتابة قبل التفعيل — ومنها set_teacher_handle.
// فاسم المستخدم الذي يكتبه المدرس في شاشة الإعداد لا يمكن حفظه في الصف
// لحظتها، وكان يُفقد ويُستبدل لاحقاً باسم مولَّد من الاسم.
// الحل: نحفظ اختياره محلياً (localStorage) ونطبّقه أول ما يُفعّل الحساب،
// فلا يضيع اختياره ولا يظهر له خطأ عام.
// ===========================================================================

const STORAGE_KEY = 'teacher-app-pending-handle-v1'

function readAll(): Record<string, string> {
  try {
    const raw = localStorage.getItem(STORAGE_KEY)
    if (!raw) return {}
    const parsed: unknown = JSON.parse(raw)
    return typeof parsed === 'object' && parsed !== null ? (parsed as Record<string, string>) : {}
  } catch {
    return {}
  }
}

function writeAll(map: Record<string, string>) {
  try {
    localStorage.setItem(STORAGE_KEY, JSON.stringify(map))
  } catch {
    // تعذّر التخزين (وضع خاص/امتلاء) لا يكسر الإعداد: الاسم يُولَّد لاحقاً
  }
}

/** يحفظ اسم المستخدم المطلوب لحين تفعيل الحساب */
export function savePendingHandle(teacherId: string, handle: string): void {
  const wanted = normalizeHandleInput(handle)
  if (!wanted) return
  const map = readAll()
  map[teacherId] = wanted
  writeAll(map)
}

/** يقرأ الاسم المعلّق بلا مسح (للمقارنة قبل الادعاء) */
export function peekPendingHandle(teacherId: string): string | null {
  const map = readAll()
  return map[teacherId] ?? null
}

/** يمسح الاسم المعلّق بعد نجاح ادعائه */
export function clearPendingHandle(teacherId: string): void {
  const map = readAll()
  if (!(teacherId in map)) return
  delete map[teacherId]
  writeAll(map)
}
