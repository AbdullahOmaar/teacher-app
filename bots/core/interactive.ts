/**
 * Channel-agnostic interactive replies.
 *
 * A bot returns text plus optional button rows. Each channel adapter renders
 * the buttons in its own way:
 * - Telegram: inline keyboard (callback_data = button.data).
 * - WhatsApp: interactive button message (<= 3 buttons) or list message.
 * - Web/test harnesses: buttons are plain data and can be asserted on.
 *
 * Button `data` is a short namespaced payload, never free text:
 *   menu | cap:<capability> | pick:<flow-step>:<value> | cfm:yes | cfm:no | nav:cancel
 */
export interface Button {
  label: string;
  data: string;
}

/**
 * How a step's choices should be presented, decided by the neutral flow
 * engine (core/engine.ts) from the official channel limits (research
 * 2026-12-03): 'buttons' = up to 3 choices (WhatsApp reply buttons),
 * 'list' = 4–10 choices (WhatsApp list message), 'paged' = more than one
 * list page, 'none' = no choices (free text / plain message). Grid channels
 * (Telegram) may ignore the hint and render the rows as an inline keyboard.
 */
export type Presentation = 'buttons' | 'list' | 'paged' | 'none';

export interface BotReply {
  text: string;
  intent: string;
  /** Rows of buttons, in display order. Omit for a plain text reply. */
  buttons?: Button[][];
  /** Engine presentation hint for choice steps. Adapters may infer it when absent. */
  presentation?: Presentation;
}

export const btn = (label: string, data: string): Button => ({ label, data });

/** Flatten rows into a single list (WhatsApp rendering, tests). */
export function flatButtons(reply: BotReply): Button[] {
  return (reply.buttons ?? []).flat();
}

/** Find a button by its callback data (tests, harnesses). */
export function findButton(reply: BotReply, data: string): Button | undefined {
  return flatButtons(reply).find((b) => b.data === data);
}
