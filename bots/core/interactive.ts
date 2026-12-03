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

export interface BotReply {
  text: string;
  intent: string;
  /** Rows of buttons, in display order. Omit for a plain text reply. */
  buttons?: Button[][];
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
