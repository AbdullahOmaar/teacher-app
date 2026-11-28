/**
 * سطر تفاصيل الطالب في قائمة الطلاب (الصف ثم المجموعات) — تركيب نقي
 * قابل للاختبار، يُبنى منه سطر التفاصيل تحت اسم الطالب.
 *
 * أسماء المجموعات عند المدرّسين تحمل غالباً لاحقة الصف
 * («فيزياء — أولى ثانوي») بينما صف الطالب نفسه يُعرض في أول السطر
 * بصيغته الكاملة («الصف الأول الثانوي») — فيتكرّر الصف مرتين في نفس
 * السطر (تسجيل معز السابق + ملاحظة المالك الحية 2026-11-28).
 * القاعدة: الصف يُعرض مرة واحدة — عبارة الصف التي تساوي صف الطالب
 * نفسه (بأي صيغة: الكاملة «الصف الأول الثانوي» أو المختصرة المصرية
 * «أولى ثانوي») تُزال من لاحقة اسم المجموعة داخل هذا السطر فقط،
 * ويبقى ذيل اللاحقة (أيام المجموعة) كما هو. اسم المجموعة الأصلي لا
 * يتغيّر في أي سطح آخر، ولاحقة صفٍّ مختلف أو لاحقة غير صفّية لا
 * تُمسّ أبداً (الحذف مشروط بإثبات التساوي).
 */

const STAGE_PATTERNS: { key: string; re: RegExp }[] = [
  { key: 'sec', re: /ثانوي/ },
  { key: 'prep', re: /إعدادي|اعدادي/ },
  { key: 'prim', re: /ابتدائي/ },
]

const ORDINAL_PATTERNS: { key: string; re: RegExp }[] = [
  { key: '1', re: /أول|اول/ },
  { key: '2', re: /ثان|تان/ },
  { key: '3', re: /ثالث|تالت/ },
  { key: '4', re: /رابع/ },
  { key: '5', re: /خامس/ },
  { key: '6', re: /سادس/ },
]

/**
 * مفتاح الصف الدلالي (ترتيبي + مرحلة) من أي صيغة عربية له، أو null
 * إن لم يكن النص عبارة صفّية مفهومة — فلا حذف بلا إثبات.
 */
function gradeKey(text: string): string | null {
  const stage = STAGE_PATTERNS.find((s) => s.re.test(text))
  if (!stage) return null
  // كلمة المرحلة نفسها تُزال قبل فحص الترتيبي — «ثانوي» تحوي «ثان»
  const rest = text.replace(/ثانوية?|إعدادية?|اعدادية?|ابتدائية?/g, ' ')
  const ord = ORDINAL_PATTERNS.find((o) => o.re.test(rest))
  if (!ord) return null
  return `${ord.key}-${stage.key}`
}

/**
 * عبارة الصف نفسها في أول لاحقة الاسم (ترتيبي + مرحلة، بـ«الصف» أو
 * بدونها) — تُزال وحدها ويبقى ما بعدها من اللاحقة (أيام المجموعة بين
 * قوسين غالباً: «فيزياء — أول ثانوي (السبت والثلاثاء)» تصبح
 * «فيزياء (السبت والثلاثاء)»: المادة والأيام يبقيان، والصف وحده
 * هو المكرّر المحذوف).
 */
const GRADE_PHRASE_RE =
  /^\s*(?:الصف\s+)?(?:أولى|اولى|الأول|الاول|أول|اول|تانية|الثانية|الثاني|تالتة|الثالثة|الثالث|رابعة|الرابعة|الرابع|خامسة|الخامسة|الخامس|سادسة|السادسة|السادس)\s+(?:الثانوي|ثانوي|ثانوية|الإعدادي|الاعدادي|إعدادي|اعدادي|الابتدائي|ابتدائي)\s*/

/**
 * اسم المجموعة بلا عبارة الصف المكرّرة: إن انتهى الاسم بفاصل
 * (— أو -) ثم لاحقة عبارتها الصفّية الأولى تساوي صف الطالب، تُزال
 * العبارة الصفّية وحدها من اللاحقة (ويبقى ذيلها كالأيام)؛ وإلا
 * يرجع الاسم كما هو حرفياً.
 */
export function stripDuplicatedGradeSuffix(
  groupName: string,
  studentGradeKey: string | null,
): string {
  if (!studentGradeKey) return groupName
  const m = /^(.+?)\s*[—-]\s*([^—-]+)$/.exec(groupName.trim())
  if (!m) return groupName
  const head = m[1].trim()
  const suffix = m[2].trim()
  if (!head || !suffix) return groupName
  if (gradeKey(suffix) !== studentGradeKey) return groupName
  const phrase = GRADE_PHRASE_RE.exec(suffix)
  if (!phrase) return groupName
  const rest = suffix.slice(phrase[0].length).trim()
  return rest ? `${head} ${rest}` : head
}

/**
 * سطر التفاصيل الكامل: «الصف · المجموعة، المجموعة» — الصف مرة واحدة
 * في المقدمة، وكل اسم مجموعة بلا لاحقته المكرّرة.
 */
export function studentDetailsLine(
  grade: string | null | undefined,
  groupNames: string[],
  nameSeparator: string,
): string {
  const g = (grade ?? '').trim()
  const key = g ? gradeKey(g) : null
  const names = groupNames
    .map((n) => stripDuplicatedGradeSuffix(n, key))
    .filter((n) => n.length > 0)
    .join(nameSeparator)
  if (g && names) return `${g} · ${names}`
  return g || names
}
