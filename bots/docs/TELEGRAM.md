# Telegram setup
1. Create each bot with @BotFather (free). Token goes into env only, never into chat, git or logs.
2. Run (long polling, no public URL needed):

       TELEGRAM_STORE_TOKEN=... npm run telegram
       TELEGRAM_MISTER_TOKEN=... MISTER_ALLOWED_CHAT_IDS=123,456 npm run telegram
   Both tokens in one process also works. Mister data: demo by default, or MISTER_CSV_DIR / MISTER_JSON.
3. Rules built in: private chats and text only; Mister answers only chat ids on the allow-list (refuses to start without one); input capped at 500 chars; replies chunked under Telegram's limit; errors never include the token; poll loop retries with backoff.
4. Not verified against the real Telegram API yet (no token). Tests use a mocked Bot API.
