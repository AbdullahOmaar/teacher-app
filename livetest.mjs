import puppeteer from 'puppeteer'
import fs from 'node:fs'

const URL = 'https://mister-demo.pages.dev/'
const FLAG = '/tmp/go.flag'
const OUT = '/tmp/livetest.json'
const result = { steps: [], navCount: 0, docLoads: 0, errors: [] }
try { fs.unlinkSync(FLAG) } catch {}

const b = await puppeteer.launch({ headless: 'new', executablePath: '/usr/bin/google-chrome', args: ['--no-sandbox', '--disable-gpu'] })
const p = await b.newPage()
await p.setViewport({ width: 390, height: 844 })
p.on('framenavigated', (f) => { if (f === p.mainFrame()) { result.navCount++; result.steps.push(`nav -> ${f.url()}`) } })
p.on('request', (r) => { if (r.resourceType() === 'document') { result.docLoads++; result.steps.push('doc-load ' + r.url()) } })
p.on('console', (m) => { if (m.type() === 'error') result.errors.push(m.text().slice(0, 200)) })
p.on('pageerror', (e) => result.errors.push('pageerror: ' + String(e).slice(0, 200)))

await p.goto(URL, { waitUntil: 'networkidle2', timeout: 45000 })
result.buildAtOpen = await p.evaluate(() => (document.querySelector('script[src*="assets/index-"]') || {}).src || '')
result.steps.push('opened ' + result.buildAtOpen)

// دخول تجريبي
const clickedDemo = await p.evaluate(() => {
  const btn = [...document.querySelectorAll('button, a')].find((el) => el.innerText.includes('دخول تجريبي'))
  if (!btn) return false
  btn.click()
  return true
})
result.demoLoginClicked = clickedDemo
await new Promise((r) => setTimeout(r, 6000))
result.afterLoginUrl = p.url()
result.afterLoginText = await p.evaluate(() => document.body.innerText.slice(0, 120))

// انتظار إشارة النشر الجديد
const t0 = Date.now()
while (!fs.existsSync(FLAG) && Date.now() - t0 < 95000) await new Promise((r) => setTimeout(r, 500))
result.waitedForDeployMs = Date.now() - t0
const navBeforeClick = result.navCount
const docsBeforeClick = result.docLoads

// تنقّل داخل التاب القديم عبر رابط شبكة سفلية
const target = await p.evaluate(() => {
  const el = [...document.querySelectorAll('a, button')].find((x) => (x.getAttribute('href') || '').includes('invoices') || x.innerText.trim() === 'الفواتير')
  if (!el) return null
  const href = el.getAttribute('href')
  el.click()
  return href || el.innerText.trim()
})
result.clickedTarget = target
await new Promise((r) => setTimeout(r, 9000))
result.reloadsAfterClick = result.navCount - navBeforeClick
result.documentLoadsAfterClick = result.docLoads - docsBeforeClick
result.staleMarker = await p.evaluate(() => window.sessionStorage.getItem('mister.staleChunk.reloadedFor'))
result.finalScript = await p.evaluate(() => (document.querySelector('script[src*="assets/index-"]') || {}).src || '')
result.finalUrl = p.url()
result.finalTextLen = await p.evaluate(() => document.body.innerText.trim().length)
result.finalTextHead = await p.evaluate(() => document.body.innerText.trim().slice(0, 120))
result.brokenScreen = await p.evaluate(() => /Failed to fetch dynamically imported module|Something went wrong|حدث خطأ/i.test(document.body.innerText))
await b.close()
fs.writeFileSync(OUT, JSON.stringify(result, null, 1))
console.log(JSON.stringify(result, null, 1))
