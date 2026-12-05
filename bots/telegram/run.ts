import { TelegramAdapter } from './adapter.ts';
import { StoreBot, type Session } from '../store/bot.ts';
import { DemoStoreData } from '../store/data.ts';
import { MisterGuide, type GuideSession } from '../mister/guide.ts';
import { DemoMisterData, DEMO_TODAY, type MisterData } from '../mister/data.ts';
import { ImportedMisterData } from '../mister/import.ts';

/** Tokens come from env only: TELEGRAM_STORE_TOKEN, TELEGRAM_MISTER_TOKEN. Start whichever is set. */
export function buildStore(token: string, fetchImpl?: typeof fetch) {
  const bot = new StoreBot(new DemoStoreData());
  const sessions = new Map<number, Session>();
  return new TelegramAdapter({
    token, fetchImpl,
    startText: 'أهلاً بيك! أنا بوت المتجر (نسخة تجريبية ببيانات وهمية). اسألني عن حالة أوردر، الأسعار، أو اطلب منتج.',
    helpText: 'أمثلة: «أوردر 1001 وصل فين؟» · «بكام السماعة؟» · «عايز اطلب 2 كفر» · «الغي اوردر 1002» · «موظف»',
    handler: (chatId, text) => { const s = sessions.get(chatId) ?? {}; sessions.set(chatId, s); return bot.reply(text, s).text; },
  });
}

export function buildMister(token: string, allowedChatIds: number[], data: MisterData, today: string, fetchImpl?: typeof fetch) {
  if (!allowedChatIds.length) throw new Error('Mister bot requires MISTER_ALLOWED_CHAT_IDS (teacher chat ids)');
  // Interactive guide, read-only on Telegram: no writes, no write buttons.
  const guide = new MisterGuide({ data, today });
  const sessions = new Map<number, GuideSession>();
  const session = (chatId: number): GuideSession => {
    let s = sessions.get(chatId);
    if (!s) { s = {}; sessions.set(chatId, s); }
    return s;
  };
  return new TelegramAdapter({
    token, fetchImpl, allowedChatIds,
    startText: 'أهلاً يا مستر! أنا مساعدك للقراءة فقط. ابعت «القائمة» وهتظهرلك أزرار بكل اللي أقدر أعمله، أو اسألني مباشرة.',
    helpText: 'ابعت «القائمة» للأزرار، أو أمثلة: «مين متأخر في الدفع؟» · «حضور أحمد سمير» · «جدول النهارده» · «عدد الطلاب»',
    handler: (chatId, text) => guide.handleText(session(chatId), text),
    onCallback: (chatId, data) => guide.handleCallback(session(chatId), data),
  });
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const e = process.env;
  const runners: TelegramAdapter[] = [];
  if (e.TELEGRAM_STORE_TOKEN) runners.push(buildStore(e.TELEGRAM_STORE_TOKEN));
  if (e.TELEGRAM_MISTER_TOKEN) {
    const ids = (e.MISTER_ALLOWED_CHAT_IDS ?? '').split(',').map((x) => Number(x.trim())).filter((n) => Number.isInteger(n) && n !== 0);
    const data = e.MISTER_CSV_DIR ? ImportedMisterData.fromCsvDir(e.MISTER_CSV_DIR) : e.MISTER_JSON ? ImportedMisterData.fromJsonFile(e.MISTER_JSON) : new DemoMisterData();
    const today = e.MISTER_CSV_DIR || e.MISTER_JSON ? (e.MISTER_TODAY ?? new Date().toISOString().slice(0, 10)) : DEMO_TODAY;
    runners.push(buildMister(e.TELEGRAM_MISTER_TOKEN, ids, data, today));
  }
  if (!runners.length) { console.error('Set TELEGRAM_STORE_TOKEN and/or TELEGRAM_MISTER_TOKEN'); process.exit(1); }
  process.on('SIGINT', () => { runners.forEach((r) => r.stop()); process.exit(0); });
  await Promise.all(runners.map((r) => r.run()));
}
