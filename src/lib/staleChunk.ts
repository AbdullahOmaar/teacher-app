/**
 * شفاء الشانك القديم (D141 — بلاغ زين): تاب مفتوح وقت النشر يطلب
 * شانكاً من البناء القديم الذي أُزيل من السيرفر، فيفشل التحميل
 * الديناميكي («Failed to fetch dynamically imported module») وتبقى
 * الصفحة مكسورة. هذا المستمع يعيد التحميل مرة واحدة أوتوماتيك لكل
 * بناء، وإن تكرر الفشل على نفس البناء يعرض رسالة «حدّث الصفحة»
 * عبر إشارة العميل القديم القائمة (UpdateAlert) بدل شاشة مكسورة.
 *
 * منع الحلقة: العلامة في sessionStorage تحمل ختم البناء الحالي؛
 * إعادة التحميل تجلب بناءً جديداً (فيتغير الختم وتُسمح محاولة واحدة
 * أخرى عند النشر التالي)، أما إن عاد نفس الختم فالمحاولة انتهت
 * والكلمة للمستخدم — لا reload ثانٍ أبداً.
 */
import { markStaleClient } from './staleClient'

/**
 * مفتاح علامة «أعدنا التحميل لهذا البناء» في sessionStorage (يعيش عبر
 * إعادة التحميل فيمنع الحلقة). المفتاح قصير عمداً: الحزمة الأولية محكومة
 * بميزانية gzip في scripts/check-bundle-size.mjs، وتقليل الكود أولى من
 * رفع السقف.
 */
export const STALE_CHUNK_MARK_KEY = 'mister.scr'

export type StaleChunkAction = 'reload' | 'message'

/**
 * القرار النقي: إعادة تحميل واحدة لكل بناء. بلا ختم بناء معروف
 * (بيئة غير إنتاجية أو ختم مفقود) لا نعيد التحميل أبداً — الرسالة
 * أأمن من حلقة محتملة.
 */
export function decideStaleChunkAction(
  currentBuild: string,
  markedBuild: string | null | undefined,
): StaleChunkAction {
  return currentBuild && markedBuild !== currentBuild ? 'reload' : 'message'
}

type StorageLike = Pick<Storage, 'getItem' | 'setItem'>

/**
 * معالجة فشل تحميل شانك: محاولة واحدة (علامة + إعادة تحميل)، ثم
 * تسليم الأمر لرسالة التحديث. تُحقن التبعيات لتُختبر بلا متصفح.
 */
export function handlePreloadError(
  currentBuild: string,
  storage: StorageLike,
  reload: () => void,
  giveUp: () => void,
): StaleChunkAction {
  const marked = storage.getItem(STALE_CHUNK_MARK_KEY)
  const action = decideStaleChunkAction(currentBuild, marked)
  if (action === 'reload') {
    storage.setItem(STALE_CHUNK_MARK_KEY, currentBuild)
    reload()
    return 'reload'
  }
  giveUp()
  return 'message'
}

/**
 * تركيب المستمع على حدث Vite القياسي. أي فشل في التخزين أو الحدث
 * نفسه لا يكسر التطبيق: نسقط إلى الرسالة مباشرة.
 */
export function installStaleChunkRecovery(currentBuild: string = __BUILD_TIME__): void {
  window.addEventListener('vite:preloadError', (event) => {
    // منع ظهور الخطأ الخام في الكونسول/الألرت الافتراضي — نتعامل معه
    event.preventDefault()
    try {
      handlePreloadError(
        currentBuild,
        window.sessionStorage,
        () => window.location.reload(),
        markStaleClient,
      )
    } catch {
      markStaleClient()
    }
  })
}
