import http from 'node:http';
import { WhatsAppAdapter, parseWebhook } from './adapter.ts';
import { WhatsAppMisterBot } from './bot.ts';
import { WritableDemoMisterData } from '../mister/writes.ts';
import { DEMO_TODAY } from '../mister/data.ts';
import { buildLearningStore, type LearningStore } from '../mister/learning-store.ts';
import { DemoTeacherDirectory } from './identity.ts';
import { DemoPersonDirectory } from '../mister/roles.ts';

/**
 * WhatsApp entry point — DEMO ONLY in this form.
 *
 * Wires the phone-identity Mister bot to a webhook server with the fake demo
 * dataset and demo teacher directory. Going live replaces the directory with
 * the app's teacher table and the dataset with scoped per-teacher access —
 * and needs the owner-side Meta setup in docs/WHATSAPP.md (platform number,
 * Meta app, tokens in the vault). Without WHATSAPP_PHONE_NUMBER_ID and
 * WHATSAPP_TOKEN this refuses to start.
 */
export function buildWhatsAppBot(learningStore?: LearningStore) {
  const data = new WritableDemoMisterData();
  return new WhatsAppMisterBot({
    data,
    writes: data,
    today: process.env.MISTER_TODAY ?? DEMO_TODAY,
    directory: new DemoTeacherDirectory(),
    persons: new DemoPersonDirectory(),
    learningStore,
  });
}

export function buildServer(adapter: WhatsAppAdapter, bot: WhatsAppMisterBot, verifyToken: string) {
  return http.createServer((req, res) => {
    const url = new URL(req.url ?? '/', 'http://localhost');
    // Meta webhook verification handshake.
    if (req.method === 'GET' && url.pathname === '/webhook') {
      const ok = url.searchParams.get('hub.mode') === 'subscribe' && url.searchParams.get('hub.verify_token') === verifyToken;
      res.writeHead(ok ? 200 : 403, { 'content-type': 'text/plain' });
      res.end(ok ? (url.searchParams.get('hub.challenge') ?? '') : 'forbidden');
      return;
    }
    if (req.method === 'POST' && url.pathname === '/webhook') {
      let body = '';
      req.on('data', (c) => { body += c; if (body.length > 100_000) req.destroy(); });
      req.on('end', () => {
        res.writeHead(200, { 'content-type': 'application/json' });
        res.end('{"status":"ok"}');
        void (async () => {
          try {
            for (const msg of parseWebhook(JSON.parse(body))) {
              await adapter.sendReply(msg.from, await bot.handle(msg));
            }
          } catch (e) {
            // Logged without payload contents (may carry phone numbers).
            console.error(`webhook handling failed: ${(e as Error).message}`);
          }
        })();
      });
      return;
    }
    res.writeHead(404); res.end();
  });
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const e = process.env;
  if (!e.WHATSAPP_PHONE_NUMBER_ID || !e.WHATSAPP_TOKEN || !e.WHATSAPP_VERIFY_TOKEN) {
    console.error('Set WHATSAPP_PHONE_NUMBER_ID, WHATSAPP_TOKEN and WHATSAPP_VERIFY_TOKEN (vault values; see docs/WHATSAPP.md)');
    process.exit(1);
  }
  const adapter = new WhatsAppAdapter({ phoneNumberId: e.WHATSAPP_PHONE_NUMBER_ID, accessToken: e.WHATSAPP_TOKEN });
  const port = Number(e.PORT ?? 3103);
  // Durable per-teacher learning (MISTER_LEARNING_SUPABASE_*); unset
  // env = no store = session-scoped learning, exactly as before.
  const learningStore = await buildLearningStore(e);
  buildServer(adapter, buildWhatsAppBot(learningStore), e.WHATSAPP_VERIFY_TOKEN)
    .listen(port, '127.0.0.1', () => console.log(`whatsapp mister bot (demo data) on http://127.0.0.1:${port}/webhook`));
}
