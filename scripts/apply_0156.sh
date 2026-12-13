#!/usr/bin/env bash
# تطبيق 0156 (ملاحظات المدرسين في لوحة الأدمن) — أمر واحد.
#
# الاستخدام:
#   PGPASSWORD='<باسورد داتابيز المشروع>' \
#   SUPABASE_DB_URL='host=<pooler> port=5432 user=postgres.<ref> dbname=postgres sslmode=require' \
#   ./scripts/apply_0156.sh
#
# البرودكشن (Mister Production):
#   ref = cxnbhixbcpjlqjejalhb
#   host = aws-0-eu-west-1.pooler.supabase.com
#
# الديمو:
#   ref = qkwdyqocazwhojpyifbv  (اتأكد من الـhost من لوحة المشروع)
#
# السكربت آمن للتشغيل أكتر من مرة: المهاجرة نفسها بتعمل
# `drop policy if exists` قبل الإنشاء.
set -euo pipefail

: "${SUPABASE_DB_URL:?لازم SUPABASE_DB_URL}"
: "${PGPASSWORD:?لازم PGPASSWORD}"

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MIGRATION="$DIR/supabase/migrations/0156_teacher_feedback_admin.sql"

echo "== تطبيق $MIGRATION"
psql "$SUPABASE_DB_URL" -v ON_ERROR_STOP=1 -q -f "$MIGRATION"

echo "== التحقق"
psql "$SUPABASE_DB_URL" -A -F' | ' -c "
  select 'policies' as what, count(*)::text as value
    from pg_policies
   where tablename = 'teacher_feedback'
     and policyname like 'teacher_feedback_admin_%'
  union all
  select 'rpcs', count(*)::text
    from pg_proc
   where proname in ('platform_teacher_feedback',
                     'platform_set_teacher_feedback_status')
  union all
  select 'feedback_rows', count(*)::text from public.teacher_feedback;
"

echo "== المتوقع: policies = 2 · rpcs = 2 · feedback_rows = العدد الحالي (مفيش صف اتغير)"
