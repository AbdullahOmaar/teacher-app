# 3A bots: store order bot and Mister teachers bot

Rule-based Arabic (Egyptian) chat bots. Demo data only. Not AI: keywords, fuzzy matching and small state machines, so answers are predictable and testable.

## Run
Needs Node 22.18+ (runs TypeScript directly). No installs.

    npm test            # 72 tests
    npm run store       # http://127.0.0.1:3101
    npm run mister      # http://127.0.0.1:3102
    node tools/record.mjs URL OUTDIR tools/script-store.json   # screen recording frames (needs google-chrome)

## What works
Store bot: order status by number (remembers the last order), price/stock/list, new order with explicit confirmation and stock update, cancel with confirmation (not when shipped), human handoff, typo tolerance.
Mister bot (read-only): late payers with totals, one student's balance, attendance summary, who is absent today, today's/all schedule, student counts per group, free seats. Any write request ("سجل", "امسح"...) is refused.

## Limits (honest)
- Keyword rules: unusual phrasing falls back to a help message.
- Data is fake and in memory. Nothing is saved between restarts.
- Web chat and Telegram (Telegram not yet run against the real API). No WhatsApp, no rate limiting.
- Mister bot has no real teacher authentication and no connection to the real app.

See ARCHITECTURE.md for the path to production.
