/**
 * Telegram channel adapter (Bot API, long polling). One adapter instance = one bot token.
 * - Token comes from the caller (env), is never logged and is redacted from errors.
 * - Private chats only; text, inline-keyboard taps and shared contact cards
 *   are handled, everything else is ignored.
 * - Optional allow-list of chat ids (deny by default when provided, required for the Mister bot).
 */
import type { Button } from '../core/interactive.ts';

/** A shared contact card, as delivered by Telegram when the user taps a request_contact reply-keyboard button. */
export interface TgContact {
  phone_number: string;
  first_name?: string;
  last_name?: string;
  /** The Telegram user id the card belongs to. OPTIONAL in the API — a card without it, or with an id different from the sender's, proves nothing (see telegram/bot.ts). */
  user_id?: number;
}

export interface TgUpdate {
  update_id: number;
  message?: { message_id: number; text?: string; contact?: TgContact; chat: { id: number; type: string }; from?: { id: number; is_bot?: boolean } };
  callback_query?: {
    id: string;
    data?: string;
    from: { id: number; is_bot?: boolean };
    message?: { message_id: number; chat: { id: number; type: string } };
  };
}

/**
 * A reply is plain text, or text plus inline-keyboard button rows.
 * `keyboard` asks for a reply-keyboard action instead of (or before) the
 * inline keyboard: 'contact' shows the request_contact share button (the
 * only way Telegram hands over a phone number — reply keyboards only,
 * private chats only); 'remove' removes a previously shown reply keyboard,
 * then the inline buttons follow in a second message.
 */
export interface TgReply {
  text: string;
  buttons?: Button[][];
  keyboard?: 'contact' | 'remove';
  /** Label of the contact-share button. Default '📱 مشاركة رقمي'. */
  contactLabel?: string;
  /** Text of the follow-up message carrying the inline buttons after a keyboard removal. */
  followUpText?: string;
}
export type Handler = (chatId: number, text: string) => string | TgReply | Promise<string | TgReply>;
export type CallbackHandler = (chatId: number, data: string) => string | TgReply | Promise<string | TgReply>;
export type ContactHandler = (chatId: number, fromId: number, contact: TgContact) => string | TgReply | Promise<string | TgReply>;

export interface AdapterOptions {
  token: string;
  handler: Handler;
  /** Handles inline-keyboard taps (callback_query). Without it, taps are acknowledged and ignored. */
  onCallback?: CallbackHandler;
  /** Handles shared contact cards (identity step). Without it, contact messages are ignored. */
  onContact?: ContactHandler;
  /**
   * Handles /start instead of the static startText. Bots that keep session
   * state use it to reset per-session state (e.g. the Mister identity gate
   * clears its verification attempts/lock) — without it, a locked session
   * could never recover, because /start never reached the bot.
   */
  onStart?: Handler;
  /** If set, only these chat ids get answers; others get a fixed refusal. */
  allowedChatIds?: number[];
  startText: string;
  helpText: string;
  deniedText?: string;
  fetchImpl?: typeof fetch;
  log?: (line: string) => void;
}

const MAX_LEN = 4000; // Telegram limit is 4096
const MAX_INPUT = 500;

export function chunk(text: string, max = MAX_LEN): string[] {
  if (text.length <= max) return [text];
  const out: string[] = []; let cur = '';
  for (const line of text.split('\n')) {
    if ((cur + '\n' + line).length > max && cur) { out.push(cur); cur = line; } else cur = cur ? cur + '\n' + line : line;
  }
  if (cur) out.push(cur);
  // تقسيم السطور الطويلة بتقطيع نصي بدل RegExp ديناميكي — نفس الناتج
  // (مقاطع بطول max على حدود وحدات UTF-16) بلا سطح ReDoS وبلا إنذار SAST.
  const splitLong = (s: string): string[] => {
    const n = Math.max(1, Math.floor(max));
    const parts: string[] = [];
    for (let i = 0; i < s.length; i += n) parts.push(s.slice(i, i + n));
    return parts;
  };
  return out.flatMap((c) => (c.length > max ? splitLong(c) : [c]));
}

export class TelegramAdapter {
  private o: AdapterOptions;
  private f: typeof fetch;
  private offset = 0;
  private stopped = false;
  constructor(o: AdapterOptions) {
    if (!/^\d+:[\w-]{20,}$/.test(o.token)) throw new Error('invalid Telegram token format');
    this.o = o; this.f = o.fetchImpl ?? fetch;
  }
  private redact(s: string) { return s.split(this.o.token).join('<token>'); }
  private log(s: string) { (this.o.log ?? console.log)(this.redact(s)); }

  private async api<T>(method: string, body: Record<string, unknown>): Promise<T> {
    const res = await this.f(`https://api.telegram.org/bot${this.o.token}/${method}`, {
      method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body),
    });
    const j = (await res.json()) as { ok: boolean; result: T; description?: string };
    if (!res.ok || !j.ok) throw new Error(this.redact(`telegram ${method} failed: ${res.status} ${j.description ?? ''}`));
    return j.result;
  }

  async send(chatId: number, text: string, buttons?: Button[][]): Promise<void> {
    const parts = chunk(text);
    for (let i = 0; i < parts.length; i++) {
      const body: Record<string, unknown> = { chat_id: chatId, text: parts[i] };
      if (buttons?.length && i === parts.length - 1) {
        body.reply_markup = {
          inline_keyboard: buttons.map((row) => row.map((b) => ({ text: b.label, callback_data: b.data }))),
        };
      }
      await this.api('sendMessage', body);
    }
  }

  /** Send a message whose reply keyboard is a single contact-share button (request_contact). */
  async sendContactRequest(chatId: number, text: string, label = '📱 مشاركة رقمي'): Promise<void> {
    const parts = chunk(text);
    for (let i = 0; i < parts.length; i++) {
      const body: Record<string, unknown> = { chat_id: chatId, text: parts[i] };
      if (i === parts.length - 1) {
        body.reply_markup = {
          keyboard: [[{ text: label, request_contact: true }]],
          resize_keyboard: true,
          one_time_keyboard: true,
        };
      }
      await this.api('sendMessage', body);
    }
  }

  async sendReply(chatId: number, r: string | TgReply): Promise<void> {
    if (typeof r === 'string') return this.send(chatId, r);
    if (r.keyboard === 'contact') return this.sendContactRequest(chatId, r.text, r.contactLabel);
    if (r.keyboard === 'remove') {
      // A message cannot carry remove_keyboard and an inline keyboard at
      // once: remove first (with the reply text), then the buttons follow.
      await this.api('sendMessage', { chat_id: chatId, text: r.text, reply_markup: { remove_keyboard: true } });
      if (r.buttons?.length) await this.send(chatId, r.followUpText ?? 'اختار من الأزرار:', r.buttons);
      return;
    }
    return this.send(chatId, r.text, r.buttons);
  }

  private async answerCallback(id: string): Promise<void> {
    try { await this.api('answerCallbackQuery', { callback_query_id: id }); }
    catch (e) { this.log(`answerCallbackQuery failed: ${(e as Error).message}`); }
  }

  /** Handles one update. Never throws: a bad update must not kill the poll loop. */
  async handleUpdate(u: TgUpdate): Promise<void> {
    try {
      const cq = u.callback_query;
      if (cq) {
        await this.answerCallback(cq.id);
        const chat = cq.message?.chat;
        if (!chat || chat.type !== 'private' || cq.from?.is_bot || typeof cq.data !== 'string') return;
        const allow = this.o.allowedChatIds;
        if (allow && !allow.includes(chat.id)) { await this.send(chat.id, this.o.deniedText ?? 'غير مصرح لك باستخدام هذا البوت.'); return; }
        if (this.o.onCallback) await this.sendReply(chat.id, await this.o.onCallback(chat.id, cq.data));
        return;
      }
      const m = u.message;
      if (m?.contact) {
        // Contact shares carry no text; route them before the text path.
        if (m.chat.type !== 'private' || m.from?.is_bot) return;
        const chatId = m.chat.id;
        const allow = this.o.allowedChatIds;
        if (allow && !allow.includes(chatId)) { await this.send(chatId, this.o.deniedText ?? 'غير مصرح لك باستخدام هذا البوت.'); return; }
        if (this.o.onContact) await this.sendReply(chatId, await this.o.onContact(chatId, m.from?.id ?? 0, m.contact));
        return;
      }
      if (!m || typeof m.text !== 'string' || m.chat.type !== 'private' || m.from?.is_bot) return;
      const chatId = m.chat.id;
      const allow = this.o.allowedChatIds;
      if (allow && !allow.includes(chatId)) { await this.send(chatId, this.o.deniedText ?? 'غير مصرح لك باستخدام هذا البوت.'); return; }
      const text = m.text.trim();
      if (!text) return;
      if (/^\/start(@\w+)?(\s|$)/.test(text)) {
        if (this.o.onStart) { await this.sendReply(chatId, await this.o.onStart(chatId, text)); return; }
        await this.send(chatId, this.o.startText); return;
      }
      if (/^\/help(@\w+)?(\s|$)/.test(text)) { await this.send(chatId, this.o.helpText); return; }
      if (text.length > MAX_INPUT) { await this.send(chatId, 'الرسالة طويلة قوي. اكتب سؤالك باختصار.'); return; }
      await this.sendReply(chatId, await this.o.handler(chatId, text));
    } catch (e) {
      this.log(`update ${u.update_id} failed: ${(e as Error).message}`);
    }
  }

  /** One poll round. Returns number of updates handled. */
  async pollOnce(timeoutSec = 30): Promise<number> {
    const updates = await this.api<TgUpdate[]>('getUpdates', { offset: this.offset, timeout: timeoutSec, allowed_updates: ['message', 'callback_query'] });
    for (const u of updates) { this.offset = Math.max(this.offset, u.update_id + 1); await this.handleUpdate(u); }
    return updates.length;
  }

  async run(): Promise<void> {
    let backoff = 1000;
    while (!this.stopped) {
      try { await this.pollOnce(); backoff = 1000; }
      catch (e) { this.log(`poll error: ${(e as Error).message}; retry in ${backoff}ms`); await new Promise((r) => setTimeout(r, backoff)); backoff = Math.min(backoff * 2, 60_000); }
    }
  }
  stop() { this.stopped = true; }
}
