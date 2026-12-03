/**
 * Telegram channel adapter (Bot API, long polling). One adapter instance = one bot token.
 * - Token comes from the caller (env), is never logged and is redacted from errors.
 * - Private chats and text only; everything else is ignored.
 * - Optional allow-list of chat ids (deny by default when provided, required for the Mister bot).
 */
import type { Button } from '../core/interactive.ts';

export interface TgUpdate {
  update_id: number;
  message?: { message_id: number; text?: string; chat: { id: number; type: string }; from?: { id: number; is_bot?: boolean } };
  callback_query?: {
    id: string;
    data?: string;
    from: { id: number; is_bot?: boolean };
    message?: { message_id: number; chat: { id: number; type: string } };
  };
}

/** A reply is plain text, or text plus inline-keyboard button rows. */
export interface TgReply { text: string; buttons?: Button[][] }
export type Handler = (chatId: number, text: string) => string | TgReply | Promise<string | TgReply>;
export type CallbackHandler = (chatId: number, data: string) => string | TgReply | Promise<string | TgReply>;

export interface AdapterOptions {
  token: string;
  handler: Handler;
  /** Handles inline-keyboard taps (callback_query). Without it, taps are acknowledged and ignored. */
  onCallback?: CallbackHandler;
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
  return out.flatMap((c) => (c.length > max ? c.match(new RegExp(`.{1,${max}}`, 'gs'))! : [c]));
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

  async sendReply(chatId: number, r: string | TgReply): Promise<void> {
    if (typeof r === 'string') return this.send(chatId, r);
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
      if (!m || typeof m.text !== 'string' || m.chat.type !== 'private' || m.from?.is_bot) return;
      const chatId = m.chat.id;
      const allow = this.o.allowedChatIds;
      if (allow && !allow.includes(chatId)) { await this.send(chatId, this.o.deniedText ?? 'غير مصرح لك باستخدام هذا البوت.'); return; }
      const text = m.text.trim();
      if (!text) return;
      if (/^\/start(@\w+)?(\s|$)/.test(text)) { await this.send(chatId, this.o.startText); return; }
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
