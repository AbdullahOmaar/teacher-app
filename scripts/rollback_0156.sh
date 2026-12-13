#!/usr/bin/env bash
# تراجع عن 0156 — بيمسح السياستين والدالتين اللي أضافتهم بس.
#
# الاستخدام:
#   PGPASSWORD='<باسورد داتابيز المشروع>' \
#   SUPABASE_DB_URL='host=<pooler> port=5432 user=postgres.<ref> dbname=postgres sslmode=require' \
#   ./scripts/rollback_0156.sh
#
# مش بيمس أي صف من teacher_feedback: بيانات الملاحظات نفسها تفضل زي ما هي.
# بعد التراجع الواجهة بترجع تعرض «قريبًا» المصممة في قسم ملاحظات المدرسين،
# وباقي الصفحة شغالة عادي.
set -euo pipefail

: "${SUPABASE_DB_URL:?لازم SUPABASE_DB_URL}"
: "${PGPASSWORD:?لازم PGPASSWORD}"

psql "$SUPABASE_DB_URL" -v ON_ERROR_STOP=1 -q <<'SQL'
begin;
drop policy if exists teacher_feedback_admin_select on public.teacher_feedback;
drop policy if exists teacher_feedback_admin_update on public.teacher_feedback;
drop function if exists public.platform_teacher_feedback(text, text);
drop function if exists public.platform_set_teacher_feedback_status(uuid, text);
commit;
SQL

echo "== التحقق (المتوقع: 0 و 0)"
psql "$SUPABASE_DB_URL" -A -F' | ' -c "
  select 'admin_policies' as what, count(*)::text as value
    from pg_policies
   where tablename = 'teacher_feedback'
     and policyname like 'teacher_feedback_admin_%'
  union all
  select 'rpcs', count(*)::text
    from pg_proc
   where proname in ('platform_teacher_feedback',
                     'platform_set_teacher_feedback_status');
"
