import { btn, type Button, type Presentation } from './interactive.ts';

/**
 * Neutral declarative flow engine — one step model for every channel.
 *
 * A flow step is DECLARED, never rendered per channel: a prompt plus either
 * enumerated options (a choice), or nothing (a free-text step — names only,
 * per the owner's rule). The engine classifies the step from the official
 * platform limits (deep research 2026-12-03, docs/INTERACTIVE.md):
 *
 * - choice with <= 3 options  -> 'buttons' (WhatsApp reply buttons: max 3)
 * - choice with 4–10 options  -> 'list'    (WhatsApp list message: max 10 rows)
 * - choice with more options  -> 'paged'   (pages that fit the list limit,
 *                                 with prev/next navigation callbacks)
 * - no options                -> 'none'    (free text or a plain message)
 *
 * Adapters translate the classified step to their channel: WhatsApp sends a
 * button message for 'buttons' and a list message for 'list'/'paged';
 * Telegram renders the same rows as an inline keyboard (no documented cap)
 * and uses a reply keyboard only for the contact-share identity step.
 * Designing to the lowest common denominator (3 / 10) means one flow runs
 * unchanged on both channels.
 */

/** WhatsApp reply-button message: at most 3 buttons (Meta, official). */
export const WA_MAX_BUTTONS = 3;
/** WhatsApp list message: at most 10 rows across all sections (Meta, official). */
export const WA_MAX_LIST_ROWS = 10;

export interface ChoiceOption {
  label: string;
  /** Namespaced callback payload, e.g. `pick:group:g1`. Never free text. */
  data: string;
}

export interface StepDecl {
  prompt: string;
  /** Enumerated choices in display order. Omit/empty for a free-text step. */
  options?: ChoiceOption[];
  /** Grid columns for grid channels (Telegram). Default: 1 for list/paged, one row for buttons. */
  columns?: number;
  /** Extra rows always shown (e.g. cancel). They count toward channel limits. */
  footer?: Button[][];
  /** 0-based page to render when the step is paged. Default 0. */
  page?: number;
  /** Callback factory for page navigation. Required when options exceed one page. */
  pageData?: (page: number) => string;
}

export interface StepView {
  text: string;
  buttons: Button[][];
  presentation: Presentation;
  page: number;
  pageCount: number;
}

/** Presentation for a flat choice count with no paging involved. */
export function presentationForCount(count: number): Presentation {
  if (count <= 0) return 'none';
  return count <= WA_MAX_BUTTONS ? 'buttons' : 'list';
}

function rowsOf(options: ChoiceOption[], columns: number): Button[][] {
  const rows: Button[][] = [];
  for (let i = 0; i < options.length; i += columns) {
    rows.push(options.slice(i, i + columns).map((o) => btn(o.label, o.data)));
  }
  return rows;
}

function flatCount(rows: Button[][]): number {
  return rows.reduce((n, r) => n + r.length, 0);
}

/**
 * Render a declared step into text + button rows + a presentation hint.
 * Guarantees the WhatsApp limits on the FLAT button count: a button step
 * never exceeds 3, a list/paged page never exceeds 10 (footer and page
 * navigation included), so any adapter can send the view as-is.
 */
export function viewStep(decl: StepDecl): StepView {
  const options = decl.options ?? [];
  const footer = decl.footer ?? [];
  if (!options.length) {
    return { text: decl.prompt, buttons: footer, presentation: 'none', page: 0, pageCount: 1 };
  }

  const footerFlat = flatCount(footer);
  const singleBudget = WA_MAX_LIST_ROWS - footerFlat;
  if (options.length <= singleBudget) {
    const presentation = presentationForCount(options.length);
    const columns = decl.columns ?? (presentation === 'buttons' ? options.length : 1);
    return { text: decl.prompt, buttons: [...rowsOf(options, columns), ...footer], presentation, page: 0, pageCount: 1 };
  }

  // Paged: reserve 2 flat slots for prev/next navigation inside the budget.
  const pageSize = Math.max(1, singleBudget - 2);
  const pageCount = Math.ceil(options.length / pageSize);
  const page = Math.min(Math.max(0, decl.page ?? 0), pageCount - 1);
  if (!decl.pageData) throw new Error('viewStep: paged step requires pageData');
  const slice = options.slice(page * pageSize, page * pageSize + pageSize);
  const nav: Button[] = [];
  if (page > 0) nav.push(btn('⬅️ السابق', decl.pageData(page - 1)));
  if (page < pageCount - 1) nav.push(btn('التالي ➡️', decl.pageData(page + 1)));
  return {
    text: `${decl.prompt} (${page + 1}/${pageCount})`,
    buttons: [...rowsOf(slice, 1), ...(nav.length ? [nav] : []), ...footer],
    presentation: 'paged',
    page,
    pageCount,
  };
}
