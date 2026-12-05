import http from 'node:http';
import { readFileSync } from 'node:fs';
import { randomUUID } from 'node:crypto';
import { StoreBot, type Session } from './bot.ts';
import { DemoStoreData } from './data.ts';

const data = new DemoStoreData();
const bot = new StoreBot(data);
const sessions = new Map<string, Session>();
const page = readFileSync(new URL('../web/index.html', import.meta.url), 'utf8').replaceAll('__TITLE__', 'متجر ديمو — شات الطلبات').replace('__GREETING__', 'أهلاً بيك! ده بوت تجريبي ببيانات وهمية. جرّب: «أوردر 1001 وصل فين؟»');

export const server = http.createServer((req, res) => {
  if (req.method === 'GET' && (req.url === '/' || req.url?.startsWith('/#'))) {
    res.writeHead(200, { 'content-type': 'text/html; charset=utf-8' }); res.end(page); return;
  }
  if (req.method === 'POST' && req.url === '/api/chat') {
    let body = '';
    req.on('data', (c) => { body += c; if (body.length > 10_000) req.destroy(); });
    req.on('end', () => {
      try {
        const { message, sessionId } = JSON.parse(body) as { message?: string; sessionId?: string };
        if (typeof message !== 'string' || !message.trim() || message.length > 500) throw new Error('bad');
        const sid = sessionId || randomUUID();
        const s = sessions.get(sid) ?? {}; sessions.set(sid, s);
        const r = bot.reply(message, s);
        res.writeHead(200, { 'content-type': 'application/json; charset=utf-8' });
        res.end(JSON.stringify({ ...r, sessionId: sid }));
      } catch { res.writeHead(400, { 'content-type': 'application/json' }); res.end('{"error":"bad_request"}'); }
    });
    return;
  }
  res.writeHead(404); res.end();
});

if (import.meta.url === `file://${process.argv[1]}`) {
  const port = Number(process.env.PORT ?? 3101);
  server.listen(port, '127.0.0.1', () => console.log(`store bot demo on http://127.0.0.1:${port}`));
}
