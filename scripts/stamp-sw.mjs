// يختم sw.js بوقت البناء: اسم الكاش يتغير مع كل بناء، فيثبّت المتصفح
// عاملاً جديداً (بايتات sw.js مختلفة) ويحذف كاشات النسخ القديمة.
// من غيره يبقى sw.js متطابقاً بين كل النشرات فلا يتحدث أبداً.
import { readFileSync, writeFileSync } from 'node:fs'

const version = JSON.parse(readFileSync('dist/version.json', 'utf8'))
const stamp = String(version.buildTime).replace(/[^0-9]/g, '')
const path = 'dist/sw.js'
const src = readFileSync(path, 'utf8')
const out = src
  .replace(/teacher-app-shell-v\d+[^']*/g, `teacher-app-shell-${stamp}`)
  .replace(/^\/\*/m, `/* build: ${version.buildTime} */\n/*`)
if (!out.includes(`teacher-app-shell-${stamp}`)) {
  throw new Error('stamp-sw: cache name not stamped')
}
writeFileSync(path, out)
console.log(`sw stamped: teacher-app-shell-${stamp}`)
