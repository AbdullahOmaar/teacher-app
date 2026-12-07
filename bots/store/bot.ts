import { IntentMatcher, isYes, isNo, quantity, type IntentSpec } from '../core/intent.ts';
import { normalize, tokens, tokenMatches } from '../core/normalize.ts';
import type { StoreData, Product, Order, OrderStatus } from './data.ts';

/**
 * Store intent registry — declared data for the shared probabilistic
 * classifier (core/intent.ts). Weights carry the disambiguation the old
 * phrase-count order used to hide: a bare «عايز» is weaker evidence than
 * the phrase «عايز اطلب», «عندكم» alone is weaker than «عندكم ايه», and a
 * confident order-status reading suppresses the generic «عايز» reading.
 */
const RULES: IntentSpec[] = [
  { name: 'greet', label: 'التحية', example: 'سلام عليكم', groups: [{ cues: ['سلام عليكم', 'اهلا', 'مرحبا', 'هاي', 'صباح الخير', 'مساء الخير', 'ازيك'] }] },
  { name: 'thanks', label: 'الشكر', example: 'شكرا', groups: [{ cues: ['شكرا', 'تسلم', 'متشكر', 'thanks'] }] },
  { name: 'human', label: 'التحدث لموظف', example: 'عايز أكلم موظف', groups: [{ cues: ['موظف', 'اكلم موظف', 'حد بشري', 'خدمه العملاء', 'اكلم حد', { text: 'مدير', weight: 0.85 }, 'شكوي', 'شكوى'] }] },
  { name: 'cancel', label: 'إلغاء أوردر', example: 'الغي الأوردر', groups: [{ cues: ['الغي', 'الغاء', 'كنسل', 'cancel', 'مش عايز الاوردر'] }] },
  {
    name: 'order_status', label: 'حالة أوردر', example: 'فين الأوردر بتاعي؟',
    groups: [{ cues: [{ text: 'اوردر', weight: 0.85 }, { text: 'طلب', weight: 0.9 }, { text: 'طلبي', weight: 0.85 }, 'شحنه', 'وصل', 'فين', 'حاله', 'رقم الاوردر', 'تتبع', { text: 'لسه', weight: 0.85 }] }],
    boosters: ['اتابع', 'تتبع', 'حاله'],
    veto: ['عايز اطلب', 'اطلب'],
    suppresses: ['new_order'],
  },
  { name: 'new_order', label: 'أوردر جديد', example: 'عايز أطلب', groups: [{ cues: ['عايز اطلب', 'اطلب', 'اشتري', 'عايز اشتري', 'عاوز', { text: 'عايز', weight: 0.8 }, 'احجز', 'اوردر جديد'] }] },
  { name: 'price', label: 'الأسعار', example: 'بكام السماعة؟', groups: [{ cues: ['سعر', 'بكام', 'كام', 'ثمن', 'تمن'] }] },
  { name: 'stock', label: 'التوفر', example: 'السماعة متوفرة؟', groups: [{ cues: ['متوفر', 'موجود', 'متاح', 'فيه', { text: 'عندكم', weight: 0.85 }] }] },
  { name: 'list', label: 'المنتجات', example: 'عندكم ايه؟', groups: [{ cues: ['منتجات', 'عندكم ايه', 'ايه المتاح', 'الكتالوج', 'قائمه'] }] },
];

const STATUS_AR: Record<OrderStatus, string> = {
  pending: 'قيد المراجعة',
  preparing: 'بيتجهز',
  shipped: 'اتشحن وفي الطريق',
  delivered: 'اتسلم',
  cancelled: 'اتلغى',
};

type Pending =
  | { kind: 'create'; productId: string; qty: number }
  | { kind: 'cancel'; orderId: number }
  | { kind: 'ask_order_id'; then: 'status' | 'cancel' }
  | { kind: 'ask_product' };

export interface Session { pending?: Pending; lastOrderId?: number }
export interface Reply { text: string; intent: string }

export class StoreBot {
  private matcher = new IntentMatcher(RULES);
  private data: StoreData;
  private customer: string;
  constructor(data: StoreData, customer = 'demo') { this.data = data; this.customer = customer; }

  private findProduct(text: string): Product | undefined {
    const toks = tokens(text);
    for (const p of this.data.products()) {
      const keys = [p.name, ...p.aliases].map(normalize);
      for (const k of keys) {
        const kw = k.split(' ');
        if (kw.every((w) => toks.some((t) => tokenMatches(t, w)))) return p;
      }
    }
    for (const p of this.data.products()) {
      const first = normalize(p.name).split(' ')[0];
      if (toks.some((t) => tokenMatches(t, first))) return p;
    }
    return undefined;
  }

  /** Order ids look like 4 digits (#1001 or "رقم 1001"). */
  private findOrderId(text: string): number | null {
    const m = normalize(text).match(/\b(\d{4,6})\b/);
    return m ? parseInt(m[1], 10) : null;
  }

  private describe(o: Order): string {
    const items = o.items.map((i) => {
      const p = this.data.products().find((x) => x.id === i.productId);
      return `${i.qty} × ${p?.name ?? '؟'}`;
    }).join('، ');
    return `${items}`;
  }

  private statusReply(id: number, s: Session): Reply {
    const o = this.data.getOrder(id);
    if (!o) return { intent: 'order_status', text: `مش لاقي أوردر برقم ${id}. اتأكد من الرقم وابعتهولي تاني.` };
    s.lastOrderId = id;
    const eta = o.status === 'shipped' && o.eta ? ` ومتوقع يوصل ${o.eta}` : '';
    return { intent: 'order_status', text: `أوردر #${id} (${this.describe(o)}): ${STATUS_AR[o.status]}${eta}.` };
  }

  private cancelAsk(id: number, s: Session): Reply {
    const o = this.data.getOrder(id);
    if (!o) return { intent: 'cancel', text: `مش لاقي أوردر برقم ${id}.` };
    if (o.status === 'cancelled') return { intent: 'cancel', text: `أوردر #${id} متلغي أصلاً.` };
    if (o.status !== 'pending' && o.status !== 'preparing')
      return { intent: 'cancel', text: `أوردر #${id} ${STATUS_AR[o.status]}، مينفعش يتلغي من هنا. تحب أحولك لموظف؟` };
    s.pending = { kind: 'cancel', orderId: id };
    return { intent: 'cancel', text: `تأكيد: ألغي أوردر #${id} (${this.describe(o)})؟ ردّ بـ «أيوه» أو «لا».` };
  }

  reply(text: string, s: Session): Reply {
    const p = s.pending;
    // 1. answer to a pending question
    if (p?.kind === 'create' || p?.kind === 'cancel') {
      if (isYes(text)) {
        s.pending = undefined;
        if (p.kind === 'cancel') {
          try { this.data.cancelOrder(p.orderId); return { intent: 'cancel_confirmed', text: `تم إلغاء أوردر #${p.orderId}.` }; }
          catch { return { intent: 'cancel_failed', text: 'معرفتش ألغي الأوردر، هحولك لموظف.' }; }
        }
        try {
          const o = this.data.createOrder(this.customer, [{ productId: p.productId, qty: p.qty }]);
          s.lastOrderId = o.id;
          return { intent: 'create_confirmed', text: `تم تسجيل أوردرك رقم #${o.id} (${this.describe(o)}). هتلاقيه قيد المراجعة.` };
        } catch { return { intent: 'create_failed', text: 'للأسف المنتج خلص من المخزون دلوقتي.' }; }
      }
      if (isNo(text)) { s.pending = undefined; return { intent: 'declined', text: 'تمام، متعملش حاجة. محتاج حاجة تانية؟' }; }
      s.pending = undefined; // user moved on; fall through
    }
    if (p?.kind === 'ask_order_id') {
      const id = this.findOrderId(text);
      if (id) { s.pending = undefined; return p.then === 'cancel' ? this.cancelAsk(id, s) : this.statusReply(id, s); }
    }
    if (p?.kind === 'ask_product') {
      const prod = this.findProduct(text);
      if (prod) { s.pending = undefined; return this.proposeOrder(prod, quantity(text), s); }
    }

    const id = this.findOrderId(text);
    const intent = this.matcher.match(text)?.name;

    if (intent === 'human') return { intent, text: 'حاضر، هحولك لحد من فريق خدمة العملاء. اكتب مشكلتك باختصار وهيرد عليك.' };
    if (intent === 'cancel') {
      const oid = id ?? s.lastOrderId;
      if (oid) return this.cancelAsk(oid, s);
      s.pending = { kind: 'ask_order_id', then: 'cancel' };
      return { intent, text: 'أي أوردر عايز تلغيه؟ ابعتلي رقمه.' };
    }
    if (id && (intent === 'order_status' || !intent)) return this.statusReply(id, s);
    if (intent === 'order_status') {
      if (s.lastOrderId && /\b(لسه|ده|دا)\b/.test(normalize(text))) return this.statusReply(s.lastOrderId, s);
      s.pending = { kind: 'ask_order_id', then: 'status' };
      return { intent, text: 'تمام، ابعتلي رقم الأوردر (مثلاً 1001) وأقولك حالته.' };
    }
    const prod = this.findProduct(text);
    if (intent === 'new_order' || (prod && !intent)) {
      if (prod) return this.proposeOrder(prod, quantity(text), s);
      s.pending = { kind: 'ask_product' };
      return { intent: 'new_order', text: `عايز تطلب إيه؟ المتاح: ${this.data.products().filter((x) => x.stock > 0).map((x) => x.name).join('، ')}.` };
    }
    if (intent === 'price') {
      if (prod) return { intent, text: `${prod.name} بـ ${prod.price} جنيه.` };
      return { intent, text: 'الأسعار: ' + this.data.products().map((x) => `${x.name} ${x.price} ج`).join('، ') + '.' };
    }
    if (intent === 'stock') {
      if (prod) return { intent, text: prod.stock > 0 ? `${prod.name} متوفر (${prod.stock} قطعة).` : `${prod.name} خلص حالياً.` };
      return { intent: 'list', text: this.listText() };
    }
    if (intent === 'list') return { intent, text: this.listText() };
    if (intent === 'greet') return { intent, text: 'أهلاً بيك! أقدر أتابع أوردر، أسجل أوردر جديد، أو أقولك على الأسعار والمتاح.' };
    if (intent === 'thanks') return { intent, text: 'العفو! في أي خدمة تانية؟' };
    return { intent: 'fallback', text: 'مفهمتش قصدك. اسألني عن حالة أوردر (ابعت رقمه)، أو سعر منتج، أو قول «عايز أطلب …». ولو عايز موظف قول «موظف».' };
  }

  private listText(): string {
    return 'المنتجات: ' + this.data.products().map((x) => `${x.name} (${x.price} ج، ${x.stock > 0 ? 'متوفر' : 'خلص'})`).join('، ') + '.';
  }

  private proposeOrder(prod: Product, qty: number, s: Session): Reply {
    if (prod.stock <= 0) return { intent: 'new_order', text: `للأسف ${prod.name} خلص حالياً.` };
    if (qty > prod.stock) return { intent: 'new_order', text: `المتاح من ${prod.name} ${prod.stock} قطعة بس.` };
    s.pending = { kind: 'create', productId: prod.id, qty };
    return { intent: 'new_order', text: `تأكيد: ${qty} × ${prod.name} = ${qty * prod.price} جنيه. أسجل الأوردر؟ ردّ بـ «أيوه» أو «لا».` };
  }
}
