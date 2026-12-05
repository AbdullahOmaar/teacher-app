# Architecture

    Channel adapter (web chat now, WhatsApp later)
            |  text + session id
        Bot (store/bot.ts, mister/bot.ts)
            |  uses
        core: normalize -> IntentMatcher -> extractors (ids, names, quantity, yes/no)
            |  reads/writes only through
        Data adapter interface (StoreData, MisterData)  <- swap demo data for real API

## Design rules
1. Business logic never touches HTTP or storage directly: only the data adapter.
2. Writes (create/cancel order) always need an explicit "أيوه" first and are refused when state forbids them.
3. Mister adapter is read-only by construction (no write methods; a test enforces it). Reason: in the real app attendance changes trigger invoice settlement.
4. Fixed clock injected into the Mister bot so tests are deterministic.
5. Every intent has corpus tests; add the real phrases customers/teachers use, then fix failures.

## To reach production (needs owner decisions)
- WhatsApp: Meta WhatsApp Business Cloud API (needs a business number, Meta app review, possible per-conversation cost) or an existing gateway. Adapter = one webhook that calls bot.reply.
- Store: implement StoreData against the real store's orders API; add customer identity (phone) so people only see their own orders.
- Mister: implement MisterData against a read-only DB role or API scoped per teacher; authenticate by teacher phone or app token. Never use production data for tests.
- Optional LLM fallback behind the same interface, read-only tools only, needs a provider key.
- Persistence for sessions (Redis or DB), logging without personal data, rate limiting, deployment (hosting decision belongs to Sanad/owner).
