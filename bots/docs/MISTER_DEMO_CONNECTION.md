# Connecting the Mister bot to the designated demo environment (read-only)

Status: prepared, NOT connected. Nothing has been read from the environment.

## Gates (all required)
1. Boss/Sanad confirm the environment holds test-only data -> only then set MISTER_DATA_CONFIRMED_TEST_ONLY=yes (code refuses otherwise).
2. A READ-ONLY demo teacher token (Supabase access token) delivered through a vault link, never chat. Also the public anon key and project URL.
3. The real table/column names (fixtures/schema.example.json is a guess to edit). Day column must be 0=Sunday..6=Saturday; dates ISO; status present|absent|late; amounts numeric. Mismatches fail loudly at load.
4. MISTER_ALLOWED_HOSTS must contain the URL's host (stops pointing at production by accident). The production Vercel host must never be listed.

## Safety properties (tested)
GET only, no write code, paginated, snapshot in memory (call load() then refresh on a timer, e.g. 5 min, to avoid hammering the shared demo), Telegram access limited to allow-listed teacher chat ids, token never logged.

## First connection checklist
- Read counts only first (students/groups/invoices/attendance row counts) and confirm names look fake.
- Run the bot on the snapshot and compare 3 answers against the app's screens.
- Report to Boss: what was read, row counts, no screenshots of names.

## Env summary
MISTER_SUPABASE_URL, MISTER_SUPABASE_ANON_KEY, MISTER_SUPABASE_TOKEN, MISTER_ALLOWED_HOSTS, MISTER_SCHEMA_JSON, MISTER_DATA_CONFIRMED_TEST_ONLY=yes, then TELEGRAM_MISTER_TOKEN + MISTER_ALLOWED_CHAT_IDS.
