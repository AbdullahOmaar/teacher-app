// Records a scripted chat against a running demo server using headless Chrome (CDP). Usage: node tools/record.mjs URL OUTDIR script.json
import { spawn } from 'node:child_process';
import { writeFileSync, mkdirSync } from 'node:fs';
const [url, out, scriptFile] = process.argv.slice(2);
import { readFileSync } from 'node:fs';
const script = JSON.parse(readFileSync(scriptFile, 'utf8'));
mkdirSync(out, { recursive: true });
const port = 9333;
const chrome = spawn('google-chrome', ['--headless=new', '--no-sandbox', '--disable-gpu', `--remote-debugging-port=${port}`, '--window-size=480,900', 'about:blank'], { stdio: 'ignore' });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let targets;
// nosemgrep: typescript.react.security.react-insecure-request.react-insecure-request — نقطة نهاية CDP على loopback (127.0.0.1:9333) لكروم headless يشغّله نفس السكربت محليًا؛ بلا أي تعرض شبكي، وHTTPS مستحيل لنقطة DevTools المحلية.
for (let i = 0; i < 50; i++) { try { targets = await (await fetch(`http://127.0.0.1:${port}/json`)).json(); if (targets.find(t=>t.type==='page')) break; } catch {} await sleep(200); }
const ws = new WebSocket(targets.find((t) => t.type === 'page').webSocketDebuggerUrl);
await new Promise((r) => (ws.onopen = r));
let id = 0; const pend = new Map();
ws.onmessage = (e) => { const m = JSON.parse(e.data); if (m.id && pend.has(m.id)) { pend.get(m.id)(m); pend.delete(m.id); } };
const cmd = (method, params = {}) => new Promise((r) => { const i = ++id; pend.set(i, r); ws.send(JSON.stringify({ id: i, method, params })); });
await cmd('Emulation.setDeviceMetricsOverride', { width: 480, height: 900, deviceScaleFactor: 2, mobile: false });
await cmd('Page.navigate', { url }); await sleep(1200);
let n = 0;
const shot = async () => { const r = await cmd('Page.captureScreenshot', { format: 'png' }); writeFileSync(`${out}/f${String(n++).padStart(3, '0')}.png`, Buffer.from(r.result.data, 'base64')); };
const ev = (expression) => cmd('Runtime.evaluate', { expression, awaitPromise: true });
await shot();
for (const msg of script) {
  // type into the input char by char for a few frames, then send
  const parts = [Math.ceil(msg.length / 3), Math.ceil((2 * msg.length) / 3), msg.length];
  for (const k of parts) { await ev(`document.getElementById('i').value=${JSON.stringify([...msg].slice(0, k).join(''))}`); await shot(); }
  await ev(`document.getElementById('i').value='';window.__send(${JSON.stringify(msg)})`);
  await sleep(500); await shot();
}
ws.close(); chrome.kill();
console.log('frames', n);
