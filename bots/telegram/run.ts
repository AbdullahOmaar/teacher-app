import { TelegramAdapter } from './adapter.ts';
import { TelegramMisterBot } from './bot.ts';
import { StoreBot, type Session } from '../store/bot.ts';
import { DemoStoreData } from '../store/data.ts';
import { MisterGuide, type GuideSession } from '../mister/guide.ts';
import { DemoMisterData, DEMO_TODAY, type MisterData } from '../mister/data.ts';
import { WritableDemoMisterData, type MisterWrites } from '../mister/writes.ts';
import type { TeacherDirectory } from '../whatsapp/identity.ts';
import type { PersonDirectory } from '../mister/roles.ts';
import { buildLayeredDirectories } from '../mister/directory-source.ts';
import { buildLearningStore, type LearningStore } from '../mister/learning-store.ts';
import { buildFunnelStore, type FunnelStore } from '../mister/funnel.ts';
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

export interface MisterBotOptions {
  /** Write adapter over the same dataset the guide reads (parity mode). */
  writes?: MisterWrites;
  /**
   * Teacher directory for phone identity (parity mode). Providing it turns
   * the Mister bot into the full-parity build: any chat may start, but it
   * gets nothing until its shared contact card verifies against the
   * directory — then reads AND writes unlock, exactly like WhatsApp.
   * Without it the legacy allow-list read-only build is produced.
   */
  directory?: TeacherDirectory;
  /** Multi-role person directory (parity mode). Without it only teachers resolve. */
  persons?: PersonDirectory;
  /** Durable per-teacher learning store (parity mode). Without it learning is session-scoped. */
  learningStore?: LearningStore;
  /** Booking-funnel store (parity mode). Without it flows run unmeasured. */
  funnel?: FunnelStore;
}

export function buildMister(token: string, allowedChatIds: number[], data: MisterData, today: string, fetchImpl?: typeof fetch, opts?: MisterBotOptions) {
  if (opts?.directory) {
    if (!opts.writes) throw new Error('Mister parity mode requires a writes adapter (opts.writes)');
    const bot = new TelegramMisterBot({ data, writes: opts.writes, today, directory: opts.directory, persons: opts.persons, learningStore: opts.learningStore, funnel: opts.funnel });
    return new TelegramAdapter({
      token, fetchImpl,
      ...(allowedChatIds.length ? { allowedChatIds } : {}),
      startText: 'أهلاً بيك في مساعد مستر. ابعت أي رسالة وهنبدأ التحقق برقم تليفونك — هتشاركه بزرار «مشاركة رقمي» اللي هيظهرلك.',
      helpText: 'بعد التحقق برقمك: ابعت «القائمة» للأزرار، أو أمثلة: «مين متأخر في الدفع؟» · «حضور أحمد سمير» · «جدول النهارده» · «أضف طالب»',
      handler: (chatId, text) => bot.handleText(chatId, text),
      onCallback: (chatId, data) => bot.handleCallback(chatId, data),
      onContact: (chatId, fromId, contact) => bot.handleContact(chatId, fromId, contact),
      // /start resets the identity gate's attempts/lock (bot.handleStart);
      // without this hook the adapter's static startText left a locked
      // session locked forever.
      onStart: (chatId) => bot.handleStart(chatId),
    });
  }
  if (!allowedChatIds.length) throw new Error('Mister bot requires MISTER_ALLOWED_CHAT_IDS (teacher chat ids)');
  // Legacy mode: interactive guide, read-only on Telegram: no writes, no
  // write buttons; the chat allow-list is the only access control.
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
    if (e.MISTER_TELEGRAM_IDENTITY === '1') {
      // Parity mode (demo data only in this form): phone identity via
      // contact share + full read/write guide, like WhatsApp. The allow-list
      // becomes optional defense-in-depth; the identity gate is the control.
      // Directories are layered (mister/directory-source.ts): host-side link
      // file (MISTER_LINK_FILE) and/or the app teachers table
      // (MISTER_DIRECTORY_SUPABASE_*) over the demo directory, so a number
      // registered in the app resolves instead of «مش مسجل عندنا».
      const data = new WritableDemoMisterData();
      const dirs = await buildLayeredDirectories(e);
      // Durable per-teacher learning (MISTER_LEARNING_SUPABASE_*); unset
      // env = no store = session-scoped learning, exactly as before.
      const learningStore = await buildLearningStore(e);
      // Funnel measurement (mister/funnel.ts): in-memory unless
      // MISTER_FUNNEL_SUPABASE_* is configured on the host.
      const funnel = await buildFunnelStore(e);
      runners.push(buildMister(e.TELEGRAM_MISTER_TOKEN, ids, data, e.MISTER_TODAY ?? DEMO_TODAY, undefined, { writes: data, directory: dirs.teachers, persons: dirs.persons, learningStore, funnel }));
    } else {
      const data = e.MISTER_CSV_DIR ? ImportedMisterData.fromCsvDir(e.MISTER_CSV_DIR) : e.MISTER_JSON ? ImportedMisterData.fromJsonFile(e.MISTER_JSON) : new DemoMisterData();
      const today = e.MISTER_CSV_DIR || e.MISTER_JSON ? (e.MISTER_TODAY ?? new Date().toISOString().slice(0, 10)) : DEMO_TODAY;
      runners.push(buildMister(e.TELEGRAM_MISTER_TOKEN, ids, data, today));
    }
  }
  if (!runners.length) { console.error('Set TELEGRAM_STORE_TOKEN and/or TELEGRAM_MISTER_TOKEN'); process.exit(1); }
  process.on('SIGINT', () => { runners.forEach((r) => r.stop()); process.exit(0); });
  await Promise.all(runners.map((r) => r.run()));
}
