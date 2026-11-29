/**
 * الحصة الجاية من أيام أسبوع متكررة + وقت بداية — حساب محلي خالص من
 * بيانات معروضة أصلاً (أيام/وقت المجموعة في مسار الحجز العام).
 * الأيام بأرقام getDay() (0=الأحد) كمرآة قاعدة توليد الحصص.
 */
export function nextSessionFromDays(
  days: number[],
  startTime: string,
  now: Date = new Date(),
): { date: string; time: string } | null {
  if (days.length === 0) return null
  const time = startTime.slice(0, 5)
  const [hh, mm] = time.split(':').map(Number)
  if (Number.isNaN(hh) || Number.isNaN(mm)) return null
  for (let add = 0; add <= 7; add++) {
    const d = new Date(now.getFullYear(), now.getMonth(), now.getDate() + add)
    if (!days.includes(d.getDay())) continue
    // حصة اليوم التي فات وقتها لا تُعرض «جاية» — التكرار التالي بعد أسبوع
    if (add === 0 && now.getHours() * 60 + now.getMinutes() >= hh * 60 + mm) continue
    const yyyy = d.getFullYear()
    const mo = String(d.getMonth() + 1).padStart(2, '0')
    const dd = String(d.getDate()).padStart(2, '0')
    return { date: `${yyyy}-${mo}-${dd}`, time }
  }
  return null
}
