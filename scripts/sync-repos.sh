#!/usr/bin/env bash
# ============================================================================
# مقارنة نسخ «مستر» التلاتة — عرض الفرق فقط.
#
# ⚠️ القاعدة الحاكمة (المالك، 2026-12-13): «مستر والشركة: مفيش شغل عليهم غير
#    بمعرفتي.» السكربت ده **مبيدفعش** ولا بيعدّل أي حاجة. بيطبع الفرق وSHA كل
#    نسخة، وبيقدر يطبع أوامر الدفع اللي هتتنفّذ **بعد** موافقة المالك.
#
# الاستخدام:
#   scripts/sync-repos.sh                 # نفس --check
#   scripts/sync-repos.sh --check
#   scripts/sync-repos.sh --print-push-commands
# ============================================================================
set -u

MODE="check"
case "${1:-}" in
  --check|"") MODE="check" ;;
  --print-push-commands) MODE="print-push" ;;
  -h|--help) sed -n '2,16p' "$0"; exit 0 ;;
  *) echo "خيار غير معروف: $1" >&2; exit 2 ;;
esac

DEV_REPO="${DEV_REPO:-}"
MISTER_REPO="${MISTER_REPO:-}"
COMPANY_REPO="${COMPANY_REPO:-}"

sha_of() { git -C "$1" rev-parse --short=8 HEAD 2>/dev/null || echo "-"; }
subject_of() { git -C "$1" log -1 --format='%s' 2>/dev/null | cut -c1-60 || echo "-"; }
exists() { [ -n "$1" ] && [ -d "$1/.git" ]; }

echo "== نسخ مستر — $(date -u '+%Y-%m-%d %H:%M UTC') =="
if ! exists "$DEV_REPO"; then
  echo "التطوير: مسار DEV_REPO مش متاح ($DEV_REPO)" >&2
  exit 1
fi
DEV_SHA="$(sha_of "$DEV_REPO")"
echo "التطوير   $DEV_SHA  $DEV_REPO  — $(subject_of "$DEV_REPO")"

compare() {
  label="$1"; path="$2"
  if ! exists "$path"; then
    echo "$label   مش متاح — المسار مش متظبّط أو مش موجود"
    return
  fi
  sha="$(sha_of "$path")"
  echo "$label   $sha  $path  — $(subject_of "$path")"
  if [ "$sha" = "$DEV_SHA" ]; then
    echo "          مطابق للتطوير"
    return
  fi
  git -C "$DEV_REPO" ls-tree -r --name-only "$DEV_SHA" 2>/dev/null | sort > /tmp/_sync_dev_$$.txt
  git -C "$path" ls-tree -r --name-only HEAD 2>/dev/null | sort > /tmp/_sync_other_$$.txt
  only_dev=$(comm -23 /tmp/_sync_dev_$$.txt /tmp/_sync_other_$$.txt | wc -l)
  only_other=$(comm -13 /tmp/_sync_dev_$$.txt /tmp/_sync_other_$$.txt | wc -l)
  echo "          مختلف عن التطوير — في التطوير ومش عندها: $only_dev ملف · عندها ومش في التطوير: $only_other ملف"
  rm -f /tmp/_sync_dev_$$.txt /tmp/_sync_other_$$.txt
}

compare "مستر    " "$MISTER_REPO"
compare "الشركة  " "$COMPANY_REPO"

echo
echo "ملاحظة: الفحص بيقارن نسخ محلية. اعمل git fetch قبل ما تعتمد على الأرقام."

if [ "$MODE" = "print-push" ]; then
  echo
  echo "== أوامر الدفع (تنفيذ **بعد** موافقة المالك صريحةً — السكربت مبينفّذهاش) =="
  cat <<'CMDS'
git -C "$MISTER_REPO" fetch "$DEV_REPO" main
git -C "$MISTER_REPO" checkout FETCH_HEAD -- .     # بيمسحش ملفات مستر الخاصة
git -C "$MISTER_REPO" add -A
git -C "$MISTER_REPO" commit -m "sync: <DEV_SHA>"
git -C "$MISTER_REPO" push origin HEAD:main
git ls-remote "$MISTER_REPO" 2>/dev/null; # أو: git ls-remote origin refs/heads/main
CMDS
fi
