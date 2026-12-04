/**
 * طبقة النقحرة (فرانكو/Arabizi → عربي) لبوتات مستر — جولة بوس الداخلية
 * 2026-12-04. نفس تصميم طبقة مساعد التطبيق (assistant-chat/core.ts):
 * قاموس كلمات فرانكو شائعة أولًا، ثم قواعد نقحرة مصرية (أزواج حرفية،
 * أرقام-حروف، حروف مفردة)، والمطابقة الضبابية في intent.ts تمتص بقايا
 * التقريب. تُستدعى من normalize() قبل أي تصنيف — الرموز العربية
 * والأرقام الصرفة تمر كما هي، فلا أثر على الصياغات العربية القائمة.
 */
const FRANCO_WORDS: Record<string, string> = {
  meen: 'مين', min: 'مين', elly: 'اللي', eli: 'اللي', ele: 'اللي',
  lessa: 'لسه', lesa: 'لسه', enaharda: 'النهارده', elnaharda: 'النهارده',
  ennaharda: 'النهارده', hesa: 'حصه', hessa: 'حصه', hesas: 'حصص',
  hessas: 'حصص', hasalt: 'حصلت', hasalna: 'حصلنا', hasaltu: 'حصلت',
  gamalt: 'جمعت', gama3t: 'جمعت', gama3na: 'جمعنا', lamet: 'لميت',
  feloos: 'فلوس', floos: 'فلوس', felos: 'فلوس', erad: 'ايراد',
  wageb: 'واجب', elwageb: 'الواجب', wageeb: 'واجب',
  sallem: 'سلم', salem: 'سلم', yisallem: 'يسلم',
  mota2akher: 'متاخر', mot2akher: 'متاخر', motaakher: 'متاخر',
  '3andi': 'عندي', '3andy': 'عندي', '3andena': 'عندنا',
  '3aleikom': 'عليكم', '3alaykom': 'عليكم', salam: 'سلام',
  ghaibeen: 'غايبين', ghaybeen: 'غايبين', ghaib: 'غايب', ghaieb: 'غايب',
  dafa3: 'دفع', dafa3t: 'دفعت', daf3: 'دفع', madfa3sh: 'مدفعش',
  dafa3etsh: 'دفعتش', dafa3et: 'دفعت', madfa3etsh: 'مدفعتش',
  dafa3o: 'دفعو', madfa3osh: 'مدفعوش',
  ma: 'ما', da: 'دا', de: 'دي', eh: 'ايه', kam: 'كام', kteer: 'كتير', men: 'من',
  kter: 'كتير', aktar: 'اكتر', aktr: 'اكتر', marat: 'مرات', marra: 'مره',
  elshahr: 'الشهر', elshaher: 'الشهر', shahr: 'شهر', bokra: 'بكره',
  embare7: 'امبارح', emabare7: 'امبارح', imbarah: 'امبارح',
  sallemo: 'سلمو', salemo: 'سلمو', masallemsh: 'مسلمش',
  ma7adesh: 'محدش', ay: 'اي', hwa: 'هو', heya: 'هي',
  taqs: 'طقس', eltaqs: 'الطقس',
  '7asalt': 'حصلت', '7asalna': 'حصلنا', '7asaltu': 'حصلت',
};

const FRANCO_DIGRAPHS: [string, string][] = [
  ['sh', 'ش'], ['kh', 'خ'], ['gh', 'غ'], ['th', 'ث'], ['dh', 'ذ'],
  ['ch', 'تش'], ['ph', 'ف'], ['aa', 'ا'], ['ee', 'ي'], ['oo', 'و'],
  ['ou', 'و'], ['ie', 'ي'], ['ei', 'ي'],
];

const FRANCO_DIGITS: Record<string, string> = {
  '2': 'ء', '3': 'ع', '5': 'خ', '6': 'ط', '7': 'ح', '9': 'ص',
};

const FRANCO_LETTERS: Record<string, string> = {
  a: 'ا', b: 'ب', c: 'ك', d: 'د', e: 'ا', f: 'ف', g: 'ج', h: 'ه',
  i: 'ي', j: 'ج', k: 'ك', l: 'ل', m: 'م', n: 'ن', o: 'و', p: 'ب',
  q: 'ق', r: 'ر', s: 'س', t: 'ت', u: 'و', v: 'ف', w: 'و', x: 'كس',
  y: 'ي', z: 'ز',
};

function transliterateFrancoToken(token: string): string {
  const lower = token.toLowerCase();
  const known = FRANCO_WORDS[lower];
  if (known) return known;
  // رقم صرف (عدد فعلي في السؤال) يبقى كما هو — طبقة الأعداد تقرأه.
  if (/^\d+$/.test(lower)) return lower;
  let s = lower.replace(/['’]/g, '');
  for (const [from, to] of FRANCO_DIGRAPHS) s = s.split(from).join(to);
  let out = '';
  for (const ch of s) {
    if (ch >= '؀' && ch <= 'ۿ') {
      out += ch; // حرف عربي ناتج من زوج حرفي
    } else if (FRANCO_DIGITS[ch]) {
      out += FRANCO_DIGITS[ch];
    } else if (FRANCO_LETTERS[ch]) {
      out += FRANCO_LETTERS[ch];
    } else if (/\d/.test(ch)) {
      out += ch;
    }
  }
  return out;
}

/**
 * نقحرة نص كامل: كل رمز لاتيني/مختلط يتحوّل لعربي، وباقي النص يمر
 * كما هو. بلا أي لاتيني في النص تُرجع القيمة نفسها بلا لمس.
 */
export function transliterateFrancoText(input: string): string {
  if (!/[A-Za-z]/.test(input)) return input;
  // بوابة إشارة: الطبقة لا تعمل على أي نص لاتيني عشوائي (إنجليزية
  // حقيقية/هراء) — لازم إشارة فرانكو واحدة على الأقل: كلمة من
  // القاموس، أو رمز مختلط رقم-حرف (dafa3/7asalt)، أو زوج حرفي
  // فرانكو (sh/kh/gh/th). بلا إشارة يمر النص كما هو.
  const tokens = input.match(/[A-Za-z0-9][A-Za-z0-9'’]*/g) ?? [];
  const hasSignal = tokens.some((tok) => {
    const lower = tok.toLowerCase();
    return (
      lower in FRANCO_WORDS ||
      (/\d/.test(lower) && /[a-z]/.test(lower)) ||
      /(sh|kh|gh|th)/.test(lower)
    );
  });
  if (!hasSignal) return input;
  return input.replace(
    /[A-Za-z0-9][A-Za-z0-9'’]*/g,
    (tok) => transliterateFrancoToken(tok),
  );
}
