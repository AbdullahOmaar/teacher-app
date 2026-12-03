export type OrderStatus = 'pending' | 'preparing' | 'shipped' | 'delivered' | 'cancelled';
export interface Product { id: string; name: string; aliases: string[]; price: number; stock: number }
export interface OrderItem { productId: string; qty: number }
export interface Order { id: number; customer: string; items: OrderItem[]; status: OrderStatus; eta?: string }

/** Data adapter. Swap the in-memory demo for a real store API without touching the bot. */
export interface StoreData {
  products(): Product[];
  getOrder(id: number): Order | undefined;
  createOrder(customer: string, items: OrderItem[]): Order;
  cancelOrder(id: number): Order;
}

/** FAKE demo data only. */
export class DemoStoreData implements StoreData {
  private _products: Product[] = [
    { id: 'p1', name: 'سماعة بلوتوث', aliases: ['سماعه', 'سماعات', 'هيدفون'], price: 450, stock: 12 },
    { id: 'p2', name: 'شاحن سريع', aliases: ['شاحن', 'شواحن', 'تشارجر'], price: 220, stock: 0 },
    { id: 'p3', name: 'كفر موبايل', aliases: ['كفر', 'جراب', 'كفرات'], price: 90, stock: 40 },
  ];
  private orders = new Map<number, Order>([
    [1001, { id: 1001, customer: 'demo', items: [{ productId: 'p1', qty: 1 }], status: 'shipped', eta: 'بكرة' }],
    [1002, { id: 1002, customer: 'demo', items: [{ productId: 'p3', qty: 2 }], status: 'pending' }],
    [1003, { id: 1003, customer: 'demo', items: [{ productId: 'p2', qty: 1 }], status: 'delivered' }],
  ]);
  private next = 1004;
  products() { return this._products; }
  getOrder(id: number) { return this.orders.get(id); }
  createOrder(customer: string, items: OrderItem[]) {
    for (const it of items) {
      const p = this._products.find((x) => x.id === it.productId);
      if (!p || p.stock < it.qty) throw new Error('out_of_stock');
      p.stock -= it.qty;
    }
    const o: Order = { id: this.next++, customer, items, status: 'pending' };
    this.orders.set(o.id, o);
    return o;
  }
  cancelOrder(id: number) {
    const o = this.orders.get(id);
    if (!o) throw new Error('not_found');
    if (o.status !== 'pending' && o.status !== 'preparing') throw new Error('not_cancellable');
    o.status = 'cancelled';
    for (const it of o.items) { const p = this._products.find((x) => x.id === it.productId); if (p) p.stock += it.qty; }
    return o;
  }
}
