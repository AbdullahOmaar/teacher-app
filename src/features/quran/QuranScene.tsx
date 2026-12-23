/**
 * مشهد «الحفظ والقرآن» الليلي — خلفية الصفحة ومركزها البصري.
 * (طلب المالك 2026-12-21، والمراجعة «الباك جراوند محتاج يتحسن».)
 *
 * مشهد مرسوم بطبقات SVG:
 *   ١. سماء بتدرّج ثلاثي + هالة ضوء خلف القمر (مفيش أي حواف مستطيلة).
 *   ٢. نجوم بثلاث طبقات: بعيدة خافتة، متوسطة، وقليلة لامعة.
 *   ٣. الهلال وبهاؤه.
 *   ٤. القبة والمنارتان: تدرّج مضاء من أعلى (ناحية القمر) لغامق تحت،
 *      حافة مضيئة، أضلاع خفيفة، ونوافذ مقوّسة دافئة — مش سيلويت أسود صلد.
 *   ٥. ظل أرضي ناعم تحت القبة بدل أي خط أرضية.
 * مفيش أي حروف عربية ولا آيات في الخلفية — عمارة وسماء فقط.
 */

type Star = { x: number; y: number; r: number; o: number }

function makeStars(seed: number, count: number, area: [number, number], size: [number, number], alpha: [number, number]): Star[] {
  let s = seed
  const rnd = () => {
    s = (s * 1664525 + 1013904223) % 4294967296
    return s / 4294967296
  }
  const out: Star[] = []
  for (let i = 0; i < count; i++) {
    out.push({
      x: +(rnd() * area[0]).toFixed(1),
      y: +(rnd() * area[1]).toFixed(1),
      r: +(size[0] + rnd() * (size[1] - size[0])).toFixed(2),
      o: +(alpha[0] + rnd() * (alpha[1] - alpha[0])).toFixed(2),
    })
  }
  return out
}

const STARS_FAR = makeStars(20261221, 90, [1200, 780], [0.5, 0.9], [0.12, 0.3])
const STARS_MID = makeStars(77712, 44, [1200, 720], [0.9, 1.5], [0.28, 0.58])
const STARS_NEAR = makeStars(31337, 12, [1200, 640], [1.6, 2.2], [0.55, 0.85])
const INNER_STARS = makeStars(5150, 24, [300, 320], [0.7, 1.4], [0.18, 0.55])

const ARCH = 'M40 470 V196 Q40 158 72 128 Q180 52 210 18 Q240 52 348 128 Q380 158 380 196 V470'

/** طبقة السماء: تدرّج + نجوم بثلاث طبقات — تغطي الصفحة كلها */
export function QuranSky() {
  const groups: [Star[], string][] = [
    [STARS_FAR, 'q-star-far'],
    [STARS_MID, 'q-star-mid'],
    [STARS_NEAR, 'q-star-near'],
  ]
  return (
    <div className="absolute inset-0 q-sky" aria-hidden="true">
      <svg className="absolute inset-0 w-full h-full" viewBox="0 0 1200 900" preserveAspectRatio="xMidYMid slice" focusable="false">
        <defs>
          <radialGradient id="q-sky-haze" cx="50%" cy="30%" r="70%">
            <stop offset="0%" style={{ stopColor: 'var(--q-sky-haze)' }} />
            <stop offset="100%" style={{ stopColor: 'var(--q-glow-none)' }} />
          </radialGradient>
        </defs>
        <rect x="0" y="0" width="1200" height="900" fill="url(#q-sky-haze)" />
        {groups.map(([stars, cls], gi) =>
          stars.map((s, i) => (
            <g key={`${gi}-${i}`}>
              <circle className={cls} cx={s.x} cy={s.y} r={s.r} opacity={s.o} />
              {cls === 'q-star-near' && (
                <circle className="q-star-halo" cx={s.x} cy={s.y} r={s.r * 2.4} opacity={s.o * 0.12} />
              )}
            </g>
          )),
        )}
      </svg>
    </div>
  )
}

/** المشهد: قوس + هلال + قبة ومنارتين — الفن هو الشاشة (مرجع المالك 2026-12-22) */
export function QuranArchScene({ className = 'w-full h-full' }: { className?: string } = {}) {
  return (
    <svg
      className={`q-arch-svg block ${className}`}
      viewBox="0 0 420 470"
      preserveAspectRatio="xMidYMax meet"
      role="presentation"
      focusable="false"
    >
      <defs>
        <linearGradient id="q-arch-grad" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" style={{ stopColor: 'var(--q-arch-top)' }} />
          <stop offset="60%" style={{ stopColor: 'var(--q-arch-mid)' }} />
          <stop offset="100%" style={{ stopColor: 'var(--q-arch-floor)' }} />
        </linearGradient>
        <radialGradient id="q-moon-glow">
          <stop offset="0%" style={{ stopColor: 'var(--q-glow-strong)' }} />
          <stop offset="42%" style={{ stopColor: 'var(--q-glow-mid)' }} />
          <stop offset="100%" style={{ stopColor: 'var(--q-glow-none)' }} />
        </radialGradient>
        <linearGradient id="q-dome-grad" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" style={{ stopColor: 'var(--q-dome-top)' }} />
          <stop offset="60%" style={{ stopColor: 'var(--q-dome-mid)' }} />
          <stop offset="100%" style={{ stopColor: 'var(--q-dome-bottom)' }} />
        </linearGradient>
        <linearGradient id="q-window-warm" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" style={{ stopColor: 'var(--q-window-warm-a)' }} />
          <stop offset="100%" style={{ stopColor: 'var(--q-window-warm-b)' }} />
        </linearGradient>
        <radialGradient id="q-ground-shadow" cx="50%" cy="50%" r="50%">
          <stop offset="0%" style={{ stopColor: 'var(--q-ground-shadow)' }} />
          <stop offset="100%" style={{ stopColor: 'var(--q-glow-none)' }} />
        </radialGradient>
        <filter id="q-warm-glow" x="-120%" y="-120%" width="340%" height="340%">
          <feGaussianBlur stdDeviation="3" />
        </filter>
        <mask id="q-moon-mask">
          <circle cx="210" cy="146" r="33" fill="#fff" />
          <circle cx="223" cy="134" r="28" fill="#000" />
        </mask>
      </defs>

      {/* داخل القوس — أفتح قليلاً من السماء */}
      <path d={ARCH} fill="url(#q-arch-grad)" />
      {INNER_STARS.map((s, i) => (
        <circle key={i} className="q-star-mid" cx={62 + s.x} cy={44 + s.y} r={s.r} opacity={s.o} />
      ))}

      {/* الهلال وبهاؤه */}
      <circle cx="210" cy="146" r="128" fill="url(#q-moon-glow)" />
      <circle className="q-crescent" cx="210" cy="146" r="33" mask="url(#q-moon-mask)" />

      {/* ظل أرضي ناعم — يثبّت القبة بدون أي خط */}
      <ellipse cx="210" cy="452" rx="180" ry="34" fill="url(#q-ground-shadow)" />

      {/* القبة والمنارتان */}
      <g>
        {/* منارة يسار */}
        <g>
          <rect x="74" y="330" width="15" height="160" rx="3" fill="url(#q-dome-grad)" />
          <rect x="74" y="352" width="15" height="2.5" className="q-trim" />
          <rect x="74" y="382" width="15" height="2.5" className="q-trim" />
          <path d="M74 333 Q81.5 308 89 333 Z" fill="url(#q-dome-grad)" />
          <rect x="79.9" y="288" width="2.2" height="22" rx="1.1" className="q-spire" />
          <circle cx="81" cy="285" r="2.8" className="q-spire" />
        </g>
        {/* منارة يمين */}
        <g>
          <rect x="331" y="330" width="15" height="160" rx="3" fill="url(#q-dome-grad)" />
          <rect x="331" y="352" width="15" height="2.5" className="q-trim" />
          <rect x="331" y="382" width="15" height="2.5" className="q-trim" />
          <path d="M331 333 Q338.5 308 346 333 Z" fill="url(#q-dome-grad)" />
          <rect x="337.9" y="288" width="2.2" height="22" rx="1.1" className="q-spire" />
          <circle cx="339" cy="285" r="2.8" className="q-spire" />
        </g>

        {/* القبة */}
        <path d="M114 486 V356 C114 312 158 280 210 280 C262 280 306 312 306 356 V486 Z" fill="url(#q-dome-grad)" />
        {/* أضلاع خفيفة */}
        <g className="q-rib" fill="none" strokeWidth="0.8">
          <path d="M170 296 C160 336 158 396 160 470" />
          <path d="M250 296 C260 336 262 396 260 470" />
        </g>
        {/* نوافذ مقوّسة دافئة */}
        <g filter="url(#q-warm-glow)" opacity="0.6">
          <g fill="url(#q-window-warm)">
            <path d="M150 446 V424 Q150 410 160 405 Q170 410 170 424 V446 Z" />
            <path d="M200 446 V424 Q200 410 210 405 Q220 410 220 424 V446 Z" />
            <path d="M250 446 V424 Q250 410 260 405 Q270 410 270 424 V446 Z" />
          </g>
        </g>
        {/* حافة مضيئة */}
        <path className="q-dome-rim" d="M114 356 C114 312 158 280 210 280 C262 280 306 312 306 356" fill="none" strokeWidth="1.4" />
        <path className="q-dome-rim" d="M74 333 Q81.5 308 89 333" fill="none" strokeWidth="1.1" />
        <path className="q-dome-rim" d="M331 333 Q338.5 308 346 333" fill="none" strokeWidth="1.1" />
        {/* صاروخ القبة */}
        <rect x="208.3" y="246" width="3.4" height="36" rx="1.7" className="q-spire" />
        <circle cx="210" cy="242" r="3.6" className="q-spire" />
      </g>

      {/* إطار القوس — خافت جداً */}
      <path className="q-arch-stroke" d={`${ARCH} Z`} fill="none" strokeWidth="1.1" strokeLinejoin="round" />
    </svg>
  )
}
