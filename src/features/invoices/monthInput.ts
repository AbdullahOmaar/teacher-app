/**
 * تحقق صريح من شهر الإصدار بصيغة 'YYYY-MM' (D142).
 *
 * كانت خانة الشهر بتعتمد على المتصفح وحده: النموذج noValidate، فأي قيمة
 * توصل للحالة (لصق، إكمال تلقائي، أو متصفح بيفتح الخانة كنص) بتتحول
 * لـ '2026-13-01' وتتكتب كشهر غير موجود. الشهر لازم 01..12.
 */
export type MonthInputResult = { ym: string } | { error: 'invalid' }

export function parseMonthInput(value: string): MonthInputResult {
  const trimmed = value.trim()
  const m = /^(\d{4})-(0[1-9]|1[0-2])$/.exec(trimmed)
  if (!m) return { error: 'invalid' }
  const year = Number(m[1])
  if (year < 2000 || year > 2100) return { error: 'invalid' }
  return { ym: `${m[1]}-${m[2]}` }
}
