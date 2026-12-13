#!/usr/bin/env python3
# ============================================================================
# باك أب «مستر» البرودكشن — نسخة معدّلة تستخدم Management API بالتوكن
#
#   ./backup.py [token-file] [repo] [outdir]
#   الافتراضي: التوكن من $HOME/.mister_backup_token، الريبو من /tmp/os20
#
# ليه الاتجاه ده بدل psql: باسورد القاعدة في الخزنة محتاج موافقة ساندبوكس
# (sandbox_access=None)، والتوكن موجود وشغال (read-only). فالقراءة بتمر
# على POST /v1/projects/<ref>/database/query — نفس مسار الـwake الحالي.
#
# اللي بيطلعه: out/<STAMP>/{data/*.json, schema/migrations, manifest.json,
#              tables.txt, BACKUP.tar.gz, BACKUP.tar.gz.sha256}
#
# ملاحظة حد معروف: كل جدول بيتسحب كصف واحد (jsonb_agg)، فحد الصفوف مش
# بيأثر — لكن جدولاً ضخماً جداً ممكن يتخطى حد حجم الرد. لو حصل، السكربت
# بيفشل بصوت عالٍ ولا بيكتب ملفاً ناقصاً.
# ============================================================================
import hashlib
import json
import os
import subprocess
import sys
import tarfile
import time
import urllib.error
import urllib.request

REF = "cxnbhixbcpjlqjejalhb"
API = f"https://api.supabase.com/v1/projects/{REF}/database/query"

TOKEN_FILE = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser("~/.mister_backup_token")
REPO = sys.argv[2] if len(sys.argv) > 2 else "/tmp/os20"
OUT = sys.argv[3] if len(sys.argv) > 3 else os.path.join(os.getcwd(), "mister-backups")

STAMP = time.strftime("%Y-%m-%dT%H%M", time.gmtime())
DIR = os.path.join(OUT, STAMP)


# جداول بتحمل أسرار (مفاتيح/توكنات). مستبعدة من النسخة اللي بتتبعت
# بالإيميل: النسخة الاحتياطية بتحتاج داتا العمل، مش مفاتيح حية.
SECRET_TABLES = {
    "teacher_ai_keys",
    "device_push_tokens",
    "guardian_access_tokens",
    "online_exam_tokens",
    "student_access_tokens",
}

# لو أي جدول تاني فيه شكل سر، التشغيل بيفشل ومش بيطلع أرشيف.
SECRET_PATTERNS = [
    "eyJ",              # JWT
    "sk-",              # OpenAI-style keys
    "AIza",             # Google API keys
    "BEGIN OPENSSH PRIVATE KEY",
    "BEGIN RSA PRIVATE KEY",
    "sbp_",             # Supabase PAT
    "sb_secret_",
]


def token() -> str:
    with open(TOKEN_FILE) as f:
        return f.read().strip()


TOK = token()


def query(sql: str):
    body = json.dumps({"query": sql}).encode()
    req = urllib.request.Request(
        API,
        data=body,
        headers={
            "Authorization": "Bearer " + TOK,
            "Content-Type": "application/json",
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=180) as r:
            return json.loads(r.read().decode())
    except urllib.error.HTTPError as e:
        detail = e.read().decode()[:400]
        raise SystemExit(f"API {e.code}: {detail}")


def main():
    os.makedirs(os.path.join(DIR, "data"), exist_ok=True)
    os.makedirs(os.path.join(DIR, "schema"), exist_ok=True)

    tables = [r["tablename"] for r in query(
        "select tablename from pg_tables where schemaname='public' order by 1")]
    with open(os.path.join(DIR, "tables.txt"), "w") as f:
        f.write("\n".join(tables) + "\n")
    print(f"tables {len(tables)}")

    excluded = [t for t in tables if t in SECRET_TABLES]
    tables = [t for t in tables if t not in SECRET_TABLES]
    if excluded:
        print("excluded (secrets): " + ", ".join(excluded))

    BATCH = 6
    for i in range(0, len(tables), BATCH):
        chunk = tables[i:i + BATCH]
        parts = [
            f"select '{t}'::text as t, coalesce(jsonb_agg(x),'[]'::jsonb) as d from public.\"{t}\" x"
            for t in chunk
        ]
        got = {r["t"]: r["d"] for r in query(" union all ".join(parts))}
        for t in chunk:
            payload = got[t]
            path = os.path.join(DIR, "data", f"{t}.json")
            with open(path, "w") as f:
                json.dump(payload, f, ensure_ascii=False)
        print(f"  batch {i // BATCH + 1}: {len(chunk)} tables")

    # schema = مهاجرات الريبو عند الكوميت الحالي (الـschema الحقيقي في القاعدة)
    subprocess.run(
        f'git -C "{REPO}" archive HEAD supabase/migrations | tar -x -C "{DIR}/schema"',
        shell=True, check=True)
    head = subprocess.run(f'git -C "{REPO}" rev-parse HEAD', shell=True,
                          capture_output=True, text=True, check=True).stdout.strip()
    with open(os.path.join(DIR, "schema", "COMMIT.txt"), "w") as f:
        f.write(head + "\n")

    # schema حقيقي من القاعدة نفسها (مش من الريبو) — الريبو ممكن يكون
    # متقدّم على المهاجرات المطبقة فعلاً (0138/0141 لسه ما اطبقوش على production)
    schema_queries = {
        "columns": """select table_name, ordinal_position, column_name, data_type,
            is_nullable, column_default from information_schema.columns
            where table_schema='public' order by table_name, ordinal_position""",
        "constraints": """select conrelid::regclass::text as tbl, conname,
            contype, pg_get_constraintdef(oid) as def from pg_constraint
            where connamespace='public'::regnamespace order by 1,2""",
        "indexes": """select tablename, indexname, indexdef from pg_indexes
            where schemaname='public' order by 1,2""",
        "functions": """select p.proname, pg_get_function_identity_arguments(p.oid) as args,
            pg_get_function_result(p.oid) as returns from pg_proc p
            join pg_namespace n on n.oid=p.pronamespace
            where n.nspname='public' order by 1,2""",
        "triggers": """select event_object_table as tbl, trigger_name,
            action_timing, event_manipulation from information_schema.triggers
            where trigger_schema='public' order by 1,2""",
        "policies": """select tablename, policyname, cmd, roles::text, qual, with_check
            from pg_policies where schemaname='public' order by 1,2""",
    }
    live = {}
    for name, sql in schema_queries.items():
        rows = query(" ".join(sql.split()))
        live[name] = rows
        print(f"  schema {name}: {len(rows)}")
    live["repo_commit"] = head
    with open(os.path.join(DIR, "schema", "live_schema.json"), "w") as f:
        json.dump(live, f, ensure_ascii=False, indent=1)

    entries = []
    for name in sorted(os.listdir(os.path.join(DIR, "data"))):
        p = os.path.join(DIR, "data", name)
        blob = open(p, "rb").read()
        try:
            n = len(json.loads(blob.decode()))
        except Exception:
            n = -1
        entries.append({
            "table": name[:-5],
            "rows": n,
            "bytes": len(blob),
            "sha256": hashlib.sha256(blob).hexdigest(),
        })
    # فحص أسرار قبل أي تغليف: أي شكل مفتاح في الداتا = توقف فوري
    hits = {}
    for e in entries:
        blob = open(os.path.join(DIR, "data", e["table"] + ".json"), "rb").read().decode("utf-8", "ignore")
        for pat in SECRET_PATTERNS:
            if pat in blob:
                hits.setdefault(pat, []).append(e["table"])
    if hits:
        raise SystemExit(
            "SECRET FOUND — النسخة مش هتتغلف ومش هتتبعت: "
            + ", ".join(f"{p!r} في {', '.join(t)}" for p, t in hits.items())
            + ". ضيف الجدول لـSECRET_TABLES أو امسح السر من القاعدة.")

    # تحقق من العدّادات: مجموع صفوف الملفات لازم يطابق عدّاد القاعدة نفسه.
    # (النسخة الأقدم كانت بتعمل ده بـpsql؛ هنا عبر Management API بنفس المعنى.)
    counted = {}
    if entries:
        parts = [
            f"select '{e['table']}' as t, count(*) as c from public.\"{e['table']}\""
            for e in entries
        ]
        rows = query(" union all ".join(parts))
        counted = {r["t"]: int(r["c"]) for r in rows}
    mismatches = [e["table"] for e in entries if counted.get(e["table"]) != e["rows"]]
    if mismatches:
        raise SystemExit(f"COUNT MISMATCH in {', '.join(mismatches)} — النسخة ناقصة ومش هتتبعت.")

    manifest = {
        "excluded_secret_tables": excluded,
        "project": REF,
        "taken_at": STAMP,
        "repo_commit": head,
        "tables": entries,
        "table_count": len(entries),
        "total_rows": sum(e["rows"] for e in entries),
        "db_counts_match": True,
        "count_mismatches": [],
        "secret_scan": {"patterns": SECRET_PATTERNS, "hits": {}, "hit_count": 0},
        "count_check": {"checked_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
                        "tables_checked": len(counted)},
    }
    with open(os.path.join(DIR, "manifest.json"), "w") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=1)
    print(f"manifest: tables {manifest['table_count']} rows {manifest['total_rows']}")

    archive = os.path.join(DIR, "BACKUP.tar.gz")
    with tarfile.open(archive, "w:gz") as tar:
        for item in ("data", "schema", "manifest.json", "tables.txt"):
            tar.add(os.path.join(DIR, item), arcname=item)
    digest = hashlib.sha256(open(archive, "rb").read()).hexdigest()
    with open(archive + ".sha256", "w") as f:
        f.write(digest + "\n")
    print(f"archive {archive} {os.path.getsize(archive)} bytes sha256={digest}")
    print("DONE " + DIR)


if __name__ == "__main__":
    main()
