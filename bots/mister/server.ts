import http from 'node:http';
import { readFileSync } from 'node:fs';
import { MisterBot } from './bot.ts';
import { DemoMisterData, DEMO_TODAY, type MisterData } from './data.ts';
import { ImportedMisterData } from './import.ts';

function pickData(): { data: MisterData; today: string } {
  if (process.env.MISTER_CSV_DIR) return { data: ImportedMisterData.fromCsvDir(process.env.MISTER_CSV_DIR), today: process.env.MISTER_TODAY ?? new Date().toISOString().slice(0, 10) };
  if (process.env.MISTER_JSON) return { data: ImportedMisterData.fromJsonFile(process.env.MISTER_JSON), today: process.env.MISTER_TODAY ?? new Date().toISOString().slice(0, 10) };
  return { data: new DemoMisterData(), today: DEMO_TODAY };
}
const bot = new MisterBot(pickData());
const page = readFileSync(new URL('../web/index.html', import.meta.url), 'utf8').replaceAll('__TITLE__', 'مساعد مستر').replace('__GREETING__', 'أهلاً يا مستر! ده ديمو ببيانات وهمية. جرّب: «مين متأخر في الدفع؟»');

export const server = http.createServer((req, res) => {
  if (req.method === 'GET' && req.url === '/') { res.writeHead(200, { 'content-type': 'text/html; charset=utf-8' }); res.end(page); return; }
  if (req.method === 'POST' && req.url === '/api/chat') {
    let body = '';
    req.on('data', (c) => { body += c; if (body.length > 10_000) req.destroy(); });
    req.on('end', () => {
      try {
        const { message } = JSON.parse(body) as { message?: string };
        if (typeof message !== 'string' || !message.trim() || message.length > 500) throw new Error('bad');
        res.writeHead(200, { 'content-type': 'application/json; charset=utf-8' });
        res.end(JSON.stringify(bot.reply(message)));
      } catch { res.writeHead(400, { 'content-type': 'application/json' }); res.end('{"error":"bad_request"}'); }
    });
    return;
  }
  res.writeHead(404); res.end();
});
if (import.meta.url === `file://${process.argv[1]}`) {
  const port = Number(process.env.PORT ?? 3102);
  server.listen(port, '127.0.0.1', () => console.log(`mister bot demo on http://127.0.0.1:${port}`));
}
