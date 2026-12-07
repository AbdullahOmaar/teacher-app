import http from 'node:http';
import { WhatsAppAdapter, parseWebhook } from './adapter.ts';
import { WhatsAppMisterBot } from './bot.ts';
import { WritableDemoMisterData } from '../mister/writes.ts';
import { DEMO_TODAY } from '../mister/data.ts';
import { buildLayeredDirectories } from '../mister/directory-source.ts';
import { buildLearningStore, type LearningStore } from '../mister/learning-store.ts';
import { buildFunnelStore } from '../mister/funnel.ts';

/**
 * WhatsApp entry point — demo dataset, real-capable directory.
 *
 * Wires the phone-identity Mister bot to a webhook server with the fake
 * demo dataset. The identity directories are the SAME layered sources the
 * Telegram channel uses (mister/directory-source.ts): the host-side link
 * file (MISTER_LINK_FILE) and/or the app's own tables over Supabase
 * (MISTER_DIRECTORY_SUPABASE_* — teachers.phone, students.phone,
 * students.guardian_phone) layered over the demo directory. With nothing
 * configured the directories are exactly the fake demo ones, so demo
 * behavior is unchanged. Going live still needs the dataset replaced with
 * scoped per-teacher access and the owner-side Meta setup in
 * docs/WHATSAPP.md (platform number, Meta app, tokens in the vault).
 * Without WHATSAPP_PHONE_NUMBER_ID and WHATSAPP_TOKEN this refuses to
 * start.
 */
export async function buildWhatsAppBot(env: Record<string, string | undefined> = process.env, learningStore?: LearningStore) {
  const data = new WritableDemoMisterData();
  const dirs = await buildLayeredDirectories(env);
  return new WhatsAppMisterBot({
    data,
    writes: data,
    today: env.MISTER_TODAY ?? DEMO_TODAY,
    directory: dirs.teachers,
    persons: dirs.persons,
    learningStore,
    // Funnel measurement (mister/funnel.ts): in-memory unless
    // MISTER_FUNNEL_SUPABASE_* is configured on the host.
    funnel: await buildFunnelStore(env),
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
  const verifyToken: string = e.WHATSAPP_VERIFY_TOKEN;
  const port = Number(e.PORT ?? 3103);
  void (async () => {
    // Durable per-teacher learning (MISTER_LEARNING_SUPABASE_*); unset
    // env = no store = session-scoped learning, exactly as before.
    const learningStore = await buildLearningStore(e);
    buildServer(adapter, await buildWhatsAppBot(e, learningStore), verifyToken)
      .listen(port, '127.0.0.1', () => console.log(`whatsapp mister bot (demo data) on http://127.0.0.1:${port}/webhook`));
  })().catch((err) => { console.error(`whatsapp startup failed: ${(err as Error).message}`); process.exit(1); });
}
