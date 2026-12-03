import { flatButtons, type BotReply } from '../core/interactive.ts';
import { presentationForCount, WA_MAX_BUTTONS, WA_MAX_LIST_ROWS } from '../core/engine.ts';

/**
 * WhatsApp Cloud API adapter (Meta) — transport layer only.
 *
 * - Parses webhook payloads into channel-agnostic incoming messages
 *   (text, button taps, list picks — a tap arrives as its button id, which is
 *   the same callback `data` the Telegram adapter uses).
 * - Sends text / interactive-button (<= 3 buttons) / interactive-list
 *   messages through an injectable transport, so tests never touch Meta.
 * - The access token comes from the caller (env), is never logged and is
 *   redacted from errors.
 *
 * Going live needs a registered platform number + Meta app + webhook hosting
 * — owner steps, documented in docs/WHATSAPP.md. Nothing here runs without
 * explicit configuration.
 */

export interface WaIncoming {
  /** Sender phone, as delivered by Meta (digits, country code first). */
  from: string;
  /** Text body for text messages; the tapped button/list id for interactive ones. */
  text?: string;
  /** Callback data when the message is a button tap or list pick. */
  callbackData?: string;
  messageId?: string;
}

interface WaWebhookPayload {
  entry?: {
    changes?: {
      value?: {
        messages?: {
          from: string;
          id?: string;
          type: string;
          text?: { body?: string };
          interactive?: {
            type?: string;
            button_reply?: { id?: string; title?: string };
            list_reply?: { id?: string; title?: string };
          };
          button?: { payload?: string; text?: string };
        }[];
      };
    }[];
  }[];
}

/** Extract incoming messages from a Cloud API webhook payload. Statuses and non-message events are ignored. */
export function parseWebhook(payload: unknown): WaIncoming[] {
  if (!payload || typeof payload !== 'object') return [];
  const p = payload as WaWebhookPayload;
  const out: WaIncoming[] = [];
  for (const entry of p.entry ?? []) {
    for (const change of entry.changes ?? []) {
      for (const m of change.value?.messages ?? []) {
        if (m.type === 'text' && typeof m.text?.body === 'string') {
          out.push({ from: m.from, text: m.text.body, messageId: m.id });
        } else if (m.type === 'interactive') {
          const reply = m.interactive?.button_reply ?? m.interactive?.list_reply;
          if (reply?.id) out.push({ from: m.from, callbackData: reply.id, messageId: m.id });
        } else if (m.type === 'button' && m.button?.payload) {
          out.push({ from: m.from, callbackData: m.button.payload, messageId: m.id });
        }
      }
    }
  }
  return out;
}

export interface WaTransport {
  send(payload: Record<string, unknown>): Promise<void>;
}

export interface WaAdapterOptions {
  phoneNumberId: string;
  accessToken: string;
  fetchImpl?: typeof fetch;
  apiBase?: string;
  log?: (line: string) => void;
}

/** Real transport: POSTs to the Meta Graph API. Token redacted from every error/log line. */
export class WhatsAppAdapter implements WaTransport {
  private o: WaAdapterOptions;
  private f: typeof fetch;
  constructor(o: WaAdapterOptions) {
    if (!o.phoneNumberId || !o.accessToken) throw new Error('WhatsApp adapter needs phoneNumberId and accessToken');
    this.o = o;
    this.f = o.fetchImpl ?? fetch;
  }

  private redact(s: string) { return s.split(this.o.accessToken).join('<token>'); }

  async send(payload: Record<string, unknown>): Promise<void> {
    const base = this.o.apiBase ?? 'https://graph.facebook.com/v21.0';
    const res = await this.f(`${base}/${this.o.phoneNumberId}/messages`, {
      method: 'POST',
      headers: { 'content-type': 'application/json', authorization: `Bearer ${this.o.accessToken}` },
      body: JSON.stringify({ messaging_product: 'whatsapp', ...payload }),
    });
    if (!res.ok) {
      const body = await res.text().catch(() => '');
      throw new Error(this.redact(`whatsapp send failed: ${res.status} ${body.slice(0, 200)}`));
    }
  }

  /**
   * Send a BotReply: plain text, a button message, or a list message.
   * The engine's presentation hint decides (buttons <= 3 / list 4–10 /
   * paged); without a hint it is inferred from the count. The official Meta
   * limits are hard-enforced here as a last line of defense: a button
   * message never carries more than 3 buttons, a list never more than 10
   * rows (button titles <= 20 chars, row titles <= 24).
   */
  async sendReply(to: string, reply: BotReply): Promise<void> {
    const buttons = flatButtons(reply);
    if (!buttons.length) {
      await this.send({ to, type: 'text', text: { body: reply.text } });
      return;
    }
    const presentation = reply.presentation ?? presentationForCount(buttons.length);
    if (presentation === 'buttons') {
      await this.send({
        to,
        type: 'interactive',
        interactive: {
          type: 'button',
          body: { text: reply.text },
          action: { buttons: buttons.slice(0, WA_MAX_BUTTONS).map((b) => ({ type: 'reply', reply: { id: b.data, title: b.label.slice(0, 20) } })) },
        },
      });
      return;
    }
    await this.send({
      to,
      type: 'interactive',
      interactive: {
        type: 'list',
        body: { text: reply.text },
        action: {
          button: 'اختار',
          sections: [{ title: 'الاختيارات', rows: buttons.slice(0, WA_MAX_LIST_ROWS).map((b) => ({ id: b.data, title: b.label.slice(0, 24) })) }],
        },
      },
    });
  }
}
