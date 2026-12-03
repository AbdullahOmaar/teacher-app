# 3A bots: store order bot and Mister teachers bot

Rule-based Arabic (Egyptian) chat bots. Demo data only. Not AI: keywords, fuzzy matching and small state machines, so answers are predictable and testable.

## Run
Needs Node 22.18+ (runs TypeScript directly). No installs.

    npm test            # 107 tests
    npm run store       # http://127.0.0.1:3101
    npm run mister      # http://127.0.0.1:3102
    node telegram/run.ts    # Telegram bots (needs tokens in env)
    node whatsapp/run.ts    # WhatsApp Mister bot, demo data (needs WhatsApp env)
    node tools/record.mjs URL OUTDIR tools/script-store.json   # screen recording frames (needs google-chrome)

## What works
Store bot: order status by number (remembers the last order), price/stock/list, new order with explicit confirmation and stock update, cancel with confirmation (not when shipped), human handoff, typo tolerance.
Mister bot: late payers with totals, one student's balance, attendance summary, who is absent today, today's/all schedule, student counts per group, free seats.
Mister bot is **fully interactive** on Telegram and WhatsApp (docs/INTERACTIVE.md): every capability is a button, and guided flows follow one rule — free text only for names; groups/days/times/capacities are taps.
On **WhatsApp and Telegram alike** the teacher is identified by phone number (docs/WHATSAPP.md, docs/TELEGRAM.md): an unmatched number gets nothing, and a verified teacher can also ADD students and groups from chat, every write behind a confirmation tap. Telegram verifies by a shared contact card whose user_id must match the sender (a typed number is never proof there). The web demo and the legacy Telegram mode stay read-only.
The bots serve **all roles**, not just the teacher (docs/ROLES.md): the same number identity binds a person who may also be a **student** (own groups/schedule, attendance, grades, dues, homework) or a **guardian** (their own children's data only, picked by button) — each role sees strictly its own data, and a multi-role person picks and switches roles by button.

## Limits (honest)
- Keyword rules: unusual phrasing falls back to the button menu.
- Data is fake and in memory. Nothing is saved between restarts.
- Telegram/WhatsApp adapters are test-driven against mocks, not yet run against the live APIs; going live needs the owner steps in docs/WHATSAPP.md (platform number, Meta setup, vault tokens).
- No rate limiting yet; sessions are in-memory per process.

See ARCHITECTURE.md for the path to production.
