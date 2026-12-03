#!/usr/bin/env bash
# بناء نشر الإنتاج (موجة-0 #1 — STORE-02): App Bundle ‏(AAB) بنكهة
# prod موقّعًا بمفتاح الإنتاج الحقيقي — لا APK ولا مفتاح debug.
# الاستخدام: ./scripts/build-release.sh
# المتطلبات:
#   - mobile/android/key.properties موجود بقيم التوقيع الحقيقية
#     (من الخزنة — انظر android/key.properties.template). غيابه = رفض.
#   - متغيرات البيئة: SUPABASE_URL + SUPABASE_ANON_KEY لقيم البرودكشن
#     (من خط النشر — لا قيم يدوية ولا أسرار في السكربت).
#   - APP_VERSION اختياري (افتراضي: اسم الفرع الحالي) وWEB_ORIGIN
#     اختياري — بنفس نمط بناء CI الدخاني.
set -euo pipefail
cd "$(dirname "$0")/.."

if [ ! -f android/key.properties ]; then
  echo "رفض البناء: android/key.properties غير موجود." >&2
  echo "بناء الإنتاج لازم يتوقّع بمفتاح الإنتاج الحقيقي — ممنوع مفتاح debug." >&2
  echo "أنشئ الـkeystore (خطوة مالك — القيم في الخزنة) ثم انسخ" >&2
  echo "android/key.properties.template إلى android/key.properties واملأه." >&2
  exit 1
fi

: "${SUPABASE_URL:?لازم SUPABASE_URL في البيئة (قيمة البرودكشن من خط النشر)}"
: "${SUPABASE_ANON_KEY:?لازم SUPABASE_ANON_KEY في البيئة (قيمة البرودكشن من خط النشر)}"

APP_VERSION="${APP_VERSION:-$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo prod)}"
APP_BUILT_AT="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

flutter build appbundle --release --flavor prod -t lib/main_prod.dart \
  --obfuscate --split-debug-info=build/debug-info \
  --dart-define=APP_VERSION="$APP_VERSION" \
  --dart-define=APP_BUILT_AT="$APP_BUILT_AT" \
  --dart-define=SUPABASE_URL="$SUPABASE_URL" \
  --dart-define=SUPABASE_ANON_KEY="$SUPABASE_ANON_KEY" \
  ${WEB_ORIGIN:+--dart-define=WEB_ORIGIN="$WEB_ORIGIN"}

echo "build-release: OK -> build/app/outputs/bundle/prodRelease/app-prod-release.aab"
