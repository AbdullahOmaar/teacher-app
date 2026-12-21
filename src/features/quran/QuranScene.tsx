/**
 * مشهد «الحفظ والقرآن» الليلي — خلفية الصفحة ومركزها البصري (طلب المالك
 * 2026-12-21): سماء كحلي غامق بنجوم، إطار قوس مدبب، هلال بوهج، وسيلويت
 * قبة ومنارتين. كله SVG/CSS — لا صور ولا آيات ولا حروف عربية في الخلفية،
 * فقط العمارة والسماء كما طلب المالك.
 *
 * الألوان كلها من متغيرات `.quran-scene` في index.css (استثناء موثّق
 * لقاعدة التوكنز: المشهد لوحة مرسومة كصورة الخلفية، زي lib/brand.ts).
 */

/** نجوم السماء — مولّد شبه عشوائي ثابت (نفس النتيجة كل رسم، بلا Math.random) */
const STARS = (() => {
  const out: { x: number; y: number; r: number; o: number }[] = []
  let seed = 20261221
  const rnd = () => {
    seed = (seed * 1664525 + 1013904223) % 4294967296
    return seed / 4294967296
  }
  for (let i = 0; i < 120; i++) {
    out.push({
      x: Math.round(rnd() * 1200),
      y: Math.round(rnd() * 900),
      r: +(0.7 + rnd() * 1.2).toFixed(2),
      o: +(0.18 + rnd() * 0.6).toFixed(2),
    })
  }
  return out
})()

/** نجوم داخل القوس — فوق أرضية القبة */
const INNER_STARS = [
  { x: 108, y: 150, r: 1.2, o: 0.55 },
  { x: 158, y: 92, r: 1, o: 0.4 },
  { x: 262, y: 84, r: 1.3, o: 0.58 },
  { x: 318, y: 148, r: 1.1, o: 0.44 },
  { x: 210, y: 40, r: 1.4, o: 0.62 },
  { x: 84, y: 236, r: 1, o: 0.32 },
  { x: 336, y: 244, r: 1.1, o: 0.36 },
  { x: 268, y: 196, r: 0.9, o: 0.3 },
]

const ARCH =
  'M40 430 V196 Q40 158 72 128 Q180 52 210 18 Q240 52 348 128 Q380 158 380 196 V430'

/** طبقة السماء: تدرّج كحلي + نجوم — تغطي الصفحة كلها */
export function QuranSky() {
  return (
    <div className="absolute inset-0 q-sky" aria-hidden="true">
      <svg
        className="absolute inset-0 w-full h-full"
        viewBox="0 0 1200 900"
        preserveAspectRatio="xMidYMid slice"
        focusable="false"
      >
        {STARS.map((s, i) => (
          <circle key={i} className="q-star" cx={s.x} cy={s.y} r={s.r} opacity={s.o} />
        ))}
      </svg>
    </div>
  )
}

/** المركز البصري: قوس مدبب + هلال بوهج + سيلويت القبة والمنارتين */
export function QuranArchScene() {
  return (
    <svg
      className="w-full h-full block"
      viewBox="0 0 420 440"
      preserveAspectRatio="xMidYMid meet"
      role="presentation"
      focusable="false"
    >
      <defs>
        <linearGradient id="q-arch-grad" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" style={{ stopColor: 'var(--q-arch-top)' }} />
          <stop offset="55%" style={{ stopColor: 'var(--q-arch-mid)' }} />
          <stop offset="100%" style={{ stopColor: 'var(--q-arch-floor)' }} />
        </linearGradient>
        <radialGradient id="q-moon-glow">
          <stop offset="0%" style={{ stopColor: 'var(--q-glow-strong)' }} />
          <stop offset="42%" style={{ stopColor: 'var(--q-glow-mid)' }} />
          <stop offset="100%" style={{ stopColor: 'var(--q-glow-none)' }} />
        </radialGradient>
        <radialGradient id="q-floor-glow" cx="50%" cy="100%" r="70%">
          <stop offset="0%" style={{ stopColor: 'var(--q-floor-glow)' }} />
          <stop offset="100%" style={{ stopColor: 'var(--q-glow-none)' }} />
        </radialGradient>
        <linearGradient id="q-horizon" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" style={{ stopColor: 'var(--q-glow-none)' }} />
          <stop offset="100%" style={{ stopColor: 'var(--q-sky-bottom)' }} />
        </linearGradient>
        <mask id="q-moon-mask">
          <circle cx="210" cy="150" r="34" fill="#fff" />
          <circle cx="224" cy="137" r="29" fill="#000" />
        </mask>
      </defs>

      {/* داخل القوس — أفتح قليلاً من السماء، وفيه نجوم */}
      <path d={ARCH} fill="url(#q-arch-grad)" />
      {INNER_STARS.map((s, i) => (
        <circle key={i} className="q-star" cx={s.x} cy={s.y} r={s.r} opacity={s.o} />
      ))}

      {/* هلال بوهج */}
      <circle cx="210" cy="150" r="120" fill="url(#q-moon-glow)" />
      <circle className="q-crescent" cx="210" cy="150" r="34" mask="url(#q-moon-mask)" />

      {/* وهج أرضية القوس خلف القبة */}
      <ellipse cx="210" cy="430" rx="190" ry="90" fill="url(#q-floor-glow)" />

      {/* سيلويت القبة والمنارتين */}
      <g className="q-dome">
        {/* منارة يسار */}
        <rect x="74" y="330" width="16" height="100" rx="3" />
        <path d="M74 333 Q82 310 90 333 Z" />
        <rect x="80.4" y="288" width="2.4" height="24" rx="1.2" />
        <circle cx="81.6" cy="285" r="3.4" />
        {/* منارة يمين */}
        <rect x="330" y="330" width="16" height="100" rx="3" />
        <path d="M330 333 Q338 310 346 333 Z" />
        <rect x="337.2" y="288" width="2.4" height="24" rx="1.2" />
        <circle cx="338.4" cy="285" r="3.4" />
        {/* القبة */}
        <path d="M110 430 V358 C110 314 154 282 210 282 C266 282 310 314 310 358 V430 Z" />
        <rect x="208.2" y="248" width="3.6" height="36" rx="1.8" />
        <circle cx="210" cy="244" r="4" />
      </g>
      {/* نوافذ مقوّسة على أرضية القبة */}
      <g className="q-window">
        <path d="M148 430 V410 Q148 396 160 390 Q172 396 172 410 V430 Z" />
        <path d="M198 430 V410 Q198 396 210 390 Q222 396 222 410 V430 Z" />
        <path d="M248 430 V410 Q248 396 260 390 Q272 396 272 410 V430 Z" />
      </g>
      {/* حدّ ضوء رفيع على حرف القبة والمنارتين */}
      <path
        className="q-dome-rim"
        d="M110 358 C110 314 154 282 210 282 C266 282 310 314 310 358"
        fill="none"
        strokeWidth="1.2"
      />
      <path className="q-dome-rim" d="M74 333 Q82 310 90 333" fill="none" strokeWidth="1.1" />
      <path className="q-dome-rim" d="M330 333 Q338 310 346 333" fill="none" strokeWidth="1.1" />
      {/* إطار القوس المدبب — مقفول من تحت فالقاعدة جزء من الإطار */}
      <path
        className="q-arch-stroke"
        d={`${ARCH} Z`}
        fill="none"
        strokeWidth="1.6"
        strokeLinejoin="round"
      />
    </svg>
  )
}
