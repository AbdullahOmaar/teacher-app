#!/usr/bin/env python3
"""
اختبارات تفويض آلية دائمة (3A-299 — معيار Engineering & Security Standards §6/§7):
تتحقق حياً من عزل المستأجرين وحرّاس الـ RPC بأربعة أدوار:
مالك (حساب الديمو العام) / مساعد بصلاحية حضور فقط / معلّم آخر / مجهول (anon).

- تعمل على مشروع Supabase الحقيقي لكن ببيانات اختبار مؤقتة فقط (مستخدم
  «معلّم آخر» + مستخدم «مساعد» يُنشآن ويُحذفان في نفس التشغيل)، وتتحقق في
  النهاية أن عدّادات الأساس رجعت كما كانت.
- تتخطى نفسها بنعومة (exit 0 + رسالة SKIP) عندما لا تتوفر بيئة الموصل
  المحلية أو .env.local — حتى يبقى `npm run check` أخضر في CI.
- كلمات مرور حسابات الاختبار تُولّد عشوائياً لكل تشغيل ولا تُطبع أبداً.

التشغيل: npm run test:authz
"""
import base64
import hashlib
import hmac
import json
import os
import re
import secrets
import struct
import subprocess
import sys
import tempfile
import time
import uuid

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HELPER = os.path.expanduser(
    "~/workspace/custom-connectors/custom.supabase/bin/supabase_api.py"
)
DEMO_EMAIL = "demo@teacher-app.com"
DEMO_PASSWORD = "Demo123456"  # حساب ديمو عام بقرار المالك — ليس سراً

FAILURES = []
CHECKS = 0


def check(name, cond, detail=""):
    global CHECKS
    CHECKS += 1
    if cond:
        print(f"  PASS {name}")
    else:
        print(f"  FAIL {name} {detail}")
        FAILURES.append(name)


def skip(reason):
    print(f"SKIP authz tests: {reason}")
    sys.exit(0)


def load_env():
    path = os.path.join(REPO, ".env.local")
    if not os.path.exists(path):
        skip(".env.local غير موجود (بيئة CI) — الاختبارات الحية تحتاج بيئة المطوّر المحلية")
    env = {}
    for line in open(path, encoding="utf8"):
        line = line.strip()
        if line and not line.startswith("#") and "=" in line:
            k, v = line.split("=", 1)
            env[k.strip()] = v.strip()
    url = env.get("VITE_SUPABASE_URL", "")
    anon = env.get("VITE_SUPABASE_ANON_KEY", "")
    if not url or not anon:
        skip("VITE_SUPABASE_URL / VITE_SUPABASE_ANON_KEY ناقصة في .env.local")
    ref = url.split("//", 1)[-1].split(".", 1)[0]
    return url, anon, ref


def sql(ref, query):
    """SQL عبر Management API بواسطة أداة الموصل (بيانات اعتماد بديلة آمنة)."""
    out = subprocess.run(
        [sys.executable, HELPER, "query-inline", ref, query],
        capture_output=True, text=True, timeout=120,
    )
    if out.returncode != 0:
        # ذيل الخطأ لا رأسه: تتبّع أداة الموصل يضع رسالة PostgreSQL
        # الحقيقية (HTTP 400 + نص الخطأ) في آخر سطر، والاقتطاع من
        # الرأس كان يدفنها — تشغيلة 2026-11-28 00:40 انهارت من غير
        # ما يظهر سببها في السجل.
        raise RuntimeError(f"SQL failed: {out.stderr.strip()[-800:]}")
    return json.loads(out.stdout) if out.stdout.strip() else []


def rest(url, anon, method, path, jwt=None, body=None, expect_json=True):
    """REST عبر curl — urllib ينهار أحياناً مع بروكسي الخروج (RemoteDisconnected)."""
    args = [
        "curl", "-sS", "--retry", "3", "--retry-all-errors", "--max-time", "60",
        "-X", method,
        "-H", f"apikey: {anon}",
        "-H", f"Authorization: Bearer {jwt or anon}",
        "-w", "\n%{http_code}",
    ]
    if body is not None:
        args += ["-H", "Content-Type: application/json",
                 "-H", "Prefer: return=representation",
                 "-d", json.dumps(body)]
    args.append(url + path)
    out = subprocess.run(args, capture_output=True, text=True, timeout=120)
    if out.returncode != 0:
        raise RuntimeError(f"curl failed: {out.stderr.strip()[:200]}")
    raw, _, code = out.stdout.rpartition("\n")
    status = int(code)
    if not raw:
        return status, {}
    if not expect_json:
        return status, raw
    try:
        return status, json.loads(raw)
    except json.JSONDecodeError:
        return status, {"raw": raw[:200]}


def storage_upload(url, anon, path, content_type, data):
    """رفع Storage خام عبر curl (لبايتات غير JSON) — يرجع (status, body)."""
    fd, tmp = tempfile.mkstemp()
    try:
        with os.fdopen(fd, "wb") as f:
            f.write(data)
        args = [
            "curl", "-sS", "--retry", "3", "--retry-all-errors", "--max-time", "60",
            "-X", "POST",
            "-H", f"apikey: {anon}",
            "-H", f"Authorization: Bearer {anon}",
            "-H", f"Content-Type: {content_type}",
            "--data-binary", f"@{tmp}",
            "-w", "\n%{http_code}",
            f"{url}/storage/v1/object/payment-proofs/{path}",
        ]
        out = subprocess.run(args, capture_output=True, text=True, timeout=120)
        if out.returncode != 0:
            raise RuntimeError(f"curl failed: {out.stderr.strip()[:200]}")
        raw, _, code = out.stdout.rpartition("\n")
        return int(code), raw[:300]
    finally:
        os.unlink(tmp)


def storage_delete(url, anon, jwt, path):
    """حذف كائن Storage عبر API (الحذف المباشر من storage.objects محظور
    بخادم Supabase نفسه — storage.protect_delete)."""
    args = [
        "curl", "-sS", "--retry", "3", "--retry-all-errors", "--max-time", "60",
        "-X", "DELETE",
        "-H", f"apikey: {anon}",
        "-H", f"Authorization: Bearer {jwt}",
        "-H", "Content-Type: application/json",
        "-d", json.dumps({"prefixes": [path]}),
        "-w", "\n%{http_code}",
        f"{url}/storage/v1/object/payment-proofs",
    ]
    out = subprocess.run(args, capture_output=True, text=True, timeout=120)
    if out.returncode != 0:
        raise RuntimeError(f"curl failed: {out.stderr.strip()[:200]}")
    _, _, code = out.stdout.rpartition("\n")
    return int(code)


def sign_in(url, anon, email, password):
    status, body = rest(
        url, anon, "POST", "/auth/v1/token?grant_type=password",
        body={"email": email, "password": password},
    )
    if status != 200 or "access_token" not in body:
        raise RuntimeError(f"sign-in failed for fixture user: HTTP {status}")
    return body["access_token"], body["user"]["id"]


def create_user_sql(ref, email, password):
    pw = password.replace("'", "''")
    em = email.replace("'", "''")
    rows = sql(
        ref,
        "insert into auth.users (instance_id, id, aud, role, email, "
        "encrypted_password, email_confirmed_at, raw_app_meta_data, "
        "raw_user_meta_data, created_at, updated_at, confirmation_token, "
        "email_change, email_change_token_new, recovery_token) values "
        "('00000000-0000-0000-0000-000000000000', gen_random_uuid(), "
        f"'authenticated', 'authenticated', '{em}', "
        f"crypt('{pw}', gen_salt('bf')), now(), "
        '\'{"provider":"email","providers":["email"]}\', \'{}\', now(), now(), '
        "'', '', '', '') returning id",
    )
    uid = rows[0]["id"]
    sql(
        ref,
        "insert into auth.identities (id, user_id, provider_id, identity_data, "
        "provider, last_sign_in_at, created_at, updated_at) values "
        f"(gen_random_uuid(), '{uid}', '{uid}', "
        f"jsonb_build_object('sub', '{uid}', 'email', '{em}'), 'email', "
        "now(), now(), now())",
    )
    return uid


def totp_code(secret_b32, digits=6, when=None):
    """TOTP خالص بايثون (RFC 6238 فوق RFC 4226: HMAC-SHA1، خطوة 30
    ثانية، اقتطاع ديناميكي، آخر `digits` رقماً). مُحقَّق من متجهات
    RFC 6238 Appendix B (SHA-1، السر ASCII '12345678901234567890'):
    T=59 → 287082، T=1111111109 → 081804، T=1111111111 → 050471،
    T=1234567890 → 005924، T=2000000000 → 279037، T=20000000000 →
    353130 (6 أرقام) — والتحقق المستقل بـ openssl أعطى نفس النواتج."""
    key = base64.b32decode(secret_b32.upper())
    counter = int((time.time() if when is None else when) // 30)
    digest = hmac.new(key, struct.pack(">Q", counter), hashlib.sha1).digest()
    offset = digest[-1] & 0x0F
    value = struct.unpack(">I", digest[offset:offset + 4])[0] & 0x7FFFFFFF
    return str(value % (10 ** digits)).zfill(digits)


def purge_fixture_users(ref):
    """تنظيف وقائي قبل الأساس وقبل أي تجهيزات: حذف بقايا مستخدمي
    التجهيزات (authz-*@teacher-app.test) من تشغيلة سابقة ماتت قبل
    بلوغ تنظيفها — موت العملية أو استبدال الجهاز لا يمرّ بالـ
    finally، والتنظيف الختامي يحذف بمعرّفات متغيرات لا توجد إلا
    إن نجح الإنشاء. من دون هذا التنظيف يصطدم أول إنشاء في
    التشغيلة التالية ببريد مكرر (users_email_partial_key)
    وتنهار التشغيلة كلها عند أول تجهيزة — وهو بالضبط ما حدث
    في تشغيلة 2026-11-28 00:40 (بقايا تشغيلة 2026-11-27 19:20Z)."""
    rows = sql(ref, "select id from auth.users "
                    "where email like 'authz-%@teacher-app.test'")
    ids = [r["id"] for r in rows]
    if not ids:
        return
    in_list = ",".join(f"'{u}'" for u in ids)
    sql(ref, f"delete from teacher_members where user_id in ({in_list})")
    sql(ref, f"delete from teachers where owner_user_id in ({in_list})")
    sql(ref, f"delete from auth.users where id in ({in_list})")
    print(f"  purged {len(ids)} leftover fixture user(s) from a previous run")


def purge_stale_fixtures(ref):
    """تنظيف وقائي قبل الأساس: حذف بقايا تجهيزات المجموعات والطلاب
    («authz %» على مدرّس الديمو) من تشغيلة سابقة ماتت قبل بلوغ
    تنظيفها — نفس فئة بقايا المستخدمين في purge_fixture_users،
    لكن للمجموعات والطلاب. قرار #266 (ج): تشغيلة 2026-11-30
    تركت مجموعتي 0088 (d0835db5 / c2b548f5) لأن معرّفيهما لم
    يُلتقطا (بج list-vs-dict) فتخطّاهما الحذف بالمُعرّف في
    finally. الحذف هنا — قبل الأساس — ضروري: فحص الأساس صارم
    (base1 == base0) فحذف صفوف سابقة أثناء التشغيلة كان سيُسقِطه.
    النطاق: اسم التجهيزة «authz %» على مدرّس الديمو فقط — السويت
    هو المنشئ الوحيد لمثل هذه الصفوف؛ بيانات الديمو الحقيقية لا
    تحمل هذه البادئة أبداً. التسجيلات أولاً (FK) ثم الطلاب ثم
    المجموعات."""
    demo = sql(ref, "select t.id from teachers t "
                    "join auth.users u on u.id = t.owner_user_id "
                    f"where u.email = '{DEMO_EMAIL}'")
    if not demo:
        return
    teacher_id = demo[0]["id"]
    n = sql(ref, "select (select count(*) from groups "
                 f"where teacher_id = '{teacher_id}' "
                 "and name like 'authz %') + (select count(*) from students "
                 f"where teacher_id = '{teacher_id}' "
                 "and name like 'authz %') as n")
    if not n or int(n[0].get("n", 0)) == 0:
        return
    sql(ref, "delete from enrollments where group_id in "
             f"(select id from groups where teacher_id = '{teacher_id}' "
             "and name like 'authz %')")
    sql(ref, "delete from enrollments where student_id in "
             f"(select id from students where teacher_id = '{teacher_id}' "
             "and name like 'authz %')")
    sql(ref, "delete from students "
             f"where teacher_id = '{teacher_id}' and name like 'authz %'")
    sql(ref, "delete from groups "
             f"where teacher_id = '{teacher_id}' and name like 'authz %'")
    print(f"  purged {n[0]['n']} leftover fixture group(s)/student(s) "
          "from a previous run")


def baseline(ref):
    rows = sql(
        ref,
        "select (select count(*) from teachers) as teachers, "
        "(select count(*) from students) as students, "
        "(select count(*) from groups) as groups_, "
        "(select count(*) from invoices) as invoices, "
        "(select count(*) from teacher_members) as members, "
        "(select count(*) from auth.users) as users",
    )
    return rows[0]


def main():
    if not os.path.exists(HELPER):
        skip("أداة موصل Supabase غير موجودة في هذه البيئة")
    url, anon, ref = load_env()
    purge_fixture_users(ref)
    purge_stale_fixtures(ref)
    base0 = baseline(ref)
    print(f"authz tests against {ref} — baseline: {base0}")

    pw_other = secrets.token_urlsafe(18)
    pw_asst = secrets.token_urlsafe(18)
    other_uid = asst_uid = self_uid = None
    try:
        # ---------- fixtures ----------
        demo_jwt, demo_uid = sign_in(url, anon, DEMO_EMAIL, DEMO_PASSWORD)
        demo_teacher = sql(
            ref, f"select id from teachers where owner_user_id = '{demo_uid}'"
        )[0]["id"]
        demo_student = sql(
            ref,
            f"select id from students where teacher_id = '{demo_teacher}' limit 1",
        )[0]["id"]

        other_uid = create_user_sql(ref, "authz-other@teacher-app.test", pw_other)
        sql(
            ref,
            "insert into teachers (owner_user_id, display_name) values "
            f"('{other_uid}', 'authz fixture')",
        )
        other_jwt, _ = sign_in(url, anon, "authz-other@teacher-app.test", pw_other)

        asst_uid = create_user_sql(ref, "authz-asst@teacher-app.test", pw_asst)
        sql(
            ref,
            "insert into teacher_members (teacher_id, user_id, role, "
            "permissions, status) values "
            f"('{demo_teacher}', '{asst_uid}', 'assistant', "
            '\'{"can_take_attendance": true}\', \'active\')',
        )
        asst_jwt, _ = sign_in(url, anon, "authz-asst@teacher-app.test", pw_asst)

        # ---------- ANON ----------
        print("ANON:")
        s, b = rest(url, anon, "GET", "/rest/v1/students?select=id")
        check("anon reads no students", s == 200 and b == [], f"got {s} {str(b)[:80]}")
        s, b = rest(url, anon, "GET", "/rest/v1/invoices?select=id")
        check("anon reads no invoices", s == 200 and b == [], f"got {s}")
        s, b = rest(
            url, anon, "POST", "/rest/v1/students",
            body={"teacher_id": demo_teacher, "name": "authz intruder"},
        )
        check("anon cannot insert a student", s in (401, 403), f"got {s}")
        s, b = rest(
            url, anon, "POST", "/rest/v1/rpc/generate_teacher_sessions",
            body={"p_teacher_id": demo_teacher, "p_months": []},
        )
        check("anon cannot call generate_teacher_sessions", s in (401, 403, 404), f"got {s}")
        s, b = rest(
            url, anon, "POST", "/rest/v1/rpc/portal_student_overview",
            body={"p_token": "bogus-token"},
        )
        check("portal overview rejects a bogus token", s >= 400 or not b, f"got {s} {str(b)[:80]}")

        # ---------- OTHER TEACHER ----------
        print("OTHER TEACHER:")
        s, b = rest(url, anon, "GET",
                    f"/rest/v1/students?select=id&teacher_id=eq.{demo_teacher}",
                    jwt=other_jwt)
        check("other teacher reads none of demo's students", s == 200 and b == [], f"got {s} {str(b)[:80]}")
        s, b = rest(url, anon, "GET", "/rest/v1/invoices?select=id", jwt=other_jwt)
        check("other teacher reads no invoices at all", s == 200 and b == [], f"got {s}")
        s, b = rest(url, anon, "GET",
                    f"/rest/v1/teacher_settings?select=teacher_id&teacher_id=eq.{demo_teacher}",
                    jwt=other_jwt)
        check("other teacher reads none of demo's settings", s == 200 and b == [], f"got {s}")
        before = sql(ref, f"select name from students where id = '{demo_student}'")[0]["name"]
        s, b = rest(url, anon, "PATCH",
                    f"/rest/v1/students?id=eq.{demo_student}",
                    jwt=other_jwt, body={"name": "authz tampered"})
        after = sql(ref, f"select name from students where id = '{demo_student}'")[0]["name"]
        check("other teacher cannot update a demo student", after == before,
              f"name changed {before!r} -> {after!r}")
        s, b = rest(url, anon, "POST", "/rest/v1/rpc/generate_teacher_sessions",
                    jwt=other_jwt,
                    body={"p_teacher_id": demo_teacher, "p_months": []})
        msg = json.dumps(b).lower()
        check("bulk sessions RPC guard rejects non-owner",
              s >= 400 and ("authoriz" in msg or "permission" in msg or "denied" in msg),
              f"got {s} {str(b)[:120]}")
        s, b = rest(url, anon, "POST", "/rest/v1/rpc/claim_teacher_invites",
                    jwt=other_jwt, body={})
        claimed = b.get("claimed") if isinstance(b, dict) else b
        check("claim_teacher_invites claims nothing for a stranger",
              s == 200 and (claimed == 0 or claimed == "0" or b == [] or b is None),
              f"got {s} {b}")

        # ---------- ASSISTANT (attendance only) ----------
        print("ASSISTANT:")
        s, b = rest(url, anon, "GET", "/rest/v1/invoices?select=id", jwt=asst_jwt)
        check("assistant reads no invoices (finance is owner-only)",
              s == 200 and b == [], f"got {s} {str(b)[:80]}")
        s, b = rest(url, anon, "GET", "/rest/v1/payments?select=id", jwt=asst_jwt)
        check("assistant reads no payments", s == 200 and b == [], f"got {s}")
        s, b = rest(url, anon, "GET",
                    f"/rest/v1/students?select=id&teacher_id=eq.{demo_teacher}",
                    jwt=asst_jwt)
        other_teacher_id = sql(
            ref, f"select id from teachers where owner_user_id = '{other_uid}'"
        )[0]["id"]
        s2, b2 = rest(url, anon, "GET",
                      f"/rest/v1/students?select=id&teacher_id=eq.{other_teacher_id}",
                      jwt=asst_jwt)
        check("assistant sees nothing of a third tenant", s2 == 200 and b2 == [],
              f"got {s2}")
        before = sql(
            ref, f"select brand_name from teacher_settings where teacher_id = '{demo_teacher}'"
        )
        s, b = rest(url, anon, "PATCH",
                    f"/rest/v1/teacher_settings?teacher_id=eq.{demo_teacher}",
                    jwt=asst_jwt, body={"brand_name": "authz tampered"})
        after = sql(
            ref, f"select brand_name from teacher_settings where teacher_id = '{demo_teacher}'"
        )
        check("assistant cannot modify teacher settings", before == after,
              "settings changed")
        # بالتصميم (0020/0022): المالك أو عضو نشط — التوليد idempotent
        # والدالة الداخلية تعيد فحص التفويض. الحد الحقيقي: العضو الموقوف.
        s, b = rest(url, anon, "POST", "/rest/v1/rpc/generate_teacher_sessions",
                    jwt=asst_jwt,
                    body={"p_teacher_id": demo_teacher, "p_months": []})
        check("active member may call the idempotent generation RPC",
              s == 200, f"got {s} {str(b)[:120]}")
        sql(ref, "update teacher_members set status = 'suspended' "
                 f"where user_id = '{asst_uid}'")
        try:
            s, b = rest(url, anon, "POST",
                        "/rest/v1/rpc/generate_teacher_sessions",
                        jwt=asst_jwt,
                        body={"p_teacher_id": demo_teacher, "p_months": []})
            check("suspended member is rejected by the RPC guard",
                  s >= 400, f"got {s} {str(b)[:120]}")
        finally:
            sql(ref, "update teacher_members set status = 'active' "
                     f"where user_id = '{asst_uid}'")

        # ---------- OWNER ----------
        print("OWNER:")
        admin_students = sql(
            ref, f"select count(*) as c from students where teacher_id = '{demo_teacher}'"
        )[0]["c"]
        s, b = rest(url, anon, "GET",
                    f"/rest/v1/students?select=id&teacher_id=eq.{demo_teacher}",
                    jwt=demo_jwt)
        check("owner reads exactly his own students",
              s == 200 and len(b) == admin_students,
              f"got {s} len={len(b) if isinstance(b, list) else '?'} admin={admin_students}")
        admin_invoices = sql(
            ref, f"select count(*) as c from invoices where teacher_id = '{demo_teacher}'"
        )[0]["c"]
        s, b = rest(url, anon, "GET",
                    f"/rest/v1/invoices?select=id&teacher_id=eq.{demo_teacher}",
                    jwt=demo_jwt)
        check("owner reads exactly his own invoices",
              s == 200 and len(b) == admin_invoices,
              f"got {s} admin={admin_invoices}")

        # ---------- SEC-L10 (0033 — teachers_self_insert) ----------
        print("SEC-L10 (teachers_self_insert):")
        # (1) الاستيلاء مرفوض: id = uid مستخدم آخر موجود (المساعد) مع
        # owner = نفسي — السياسة ترفض لأن الـ id مستخدم قائم وليس لي.
        s, b = rest(url, anon, "POST", "/rest/v1/teachers",
                    jwt=other_jwt,
                    body={"id": asst_uid, "owner_user_id": other_uid,
                          "display_name": "authz squat"})
        check("squatted teacher id (another user's uid) is rejected",
              s == 403, f"got {s} {str(b)[:120]}")
        # (2) الإدراج الذاتي يعمل: مستخدم ثالث يُدرج صفه بـ id = uid نفسه.
        pw_self = secrets.token_urlsafe(18)
        self_uid = create_user_sql(ref, "authz-self@teacher-app.test", pw_self)
        self_jwt, _ = sign_in(url, anon, "authz-self@teacher-app.test", pw_self)
        s, b = rest(url, anon, "POST", "/rest/v1/teachers",
                    jwt=self_jwt,
                    body={"id": self_uid, "owner_user_id": self_uid,
                          "display_name": "authz self"})
        check("self-id insert still works", s in (200, 201),
              f"got {s} {str(b)[:120]}")
        self_rows = sql(
            ref, f"select count(*) as c from teachers where owner_user_id = '{self_uid}'")
        check("self row is actually stored",
              self_rows and int(self_rows[0]["c"]) == 1, f"got {self_rows}")
        # (3) شكل createCentre يعمل: إدراج بلا id يولّد uuid عشوائياً
        # (لو كانت السياسة id = auth.uid() حرفياً لرفضت هذا).
        s, b = rest(url, anon, "POST", "/rest/v1/teachers",
                    jwt=self_jwt,
                    body={"owner_user_id": self_uid,
                          "display_name": "authz centre"})
        check("centre insert without id still works", s in (200, 201),
              f"got {s} {str(b)[:120]}")
        centre_rows = sql(
            ref, f"select count(*) as c from teachers where owner_user_id = '{self_uid}'")
        check("centre row is actually stored",
              centre_rows and int(centre_rows[0]["c"]) == 2, f"got {centre_rows}")
        # تنظيف الصف الإضافي فوراً؛ صف الذات نفسه يزيله التنظيف النهائي.
        sql(ref, "delete from teachers where owner_user_id = "
                 f"'{self_uid}' and id <> '{self_uid}'")

        # ---------- WHATSAPP CONFIG (0026 — النموذج الاختياري per-teacher) ----------
        # 0081 (MR-D11): بطل القسم صار other — الديمو مقفول خادمياً
        # على التكاملات (مشغّل + حارس RPC)، فكتابات القسم تجري
        # على other، والديمو صار هو الغريب العابر.
        print("WHATSAPP CONFIG:")
        # توكن اختبار وهمي يُولّد لكل تشغيل ولا يُطبع أبداً — الغرض إثبات
        # أنه لا يظهر في أي رد عميل وأنه يعيش في Vault فقط.
        dummy_token = "authtest-" + secrets.token_urlsafe(24)
        try:
            s, b = rest(url, anon, "POST", "/rest/v1/teacher_whatsapp_config",
                        jwt=other_jwt,
                        body={"teacher_id": other_teacher_id, "enabled": True,
                              "phone_number_id": "555000111",
                              "waba_id": "555222",
                              "template_name": "otp_code",
                              "template_language": "ar"})
            check("owner creates his whatsapp config row", s in (200, 201),
                  f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/set_teacher_whatsapp_token",
                        jwt=other_jwt,
                        body={"p_teacher_id": other_teacher_id, "p_token": dummy_token})
            check("owner stores his token via the write-only RPC",
                  s in (200, 204),  # دالة void ترجع 204 من PostgREST
                  f"got {s} {str(b)[:120]}")
            vault_rows = sql(
                ref,
                "select count(*) as c from vault.decrypted_secrets "
                f"where name = 'wa_token_{other_teacher_id}'",
            )
            check("token landed in Vault under the teacher key",
                  vault_rows and int(vault_rows[0]["c"]) == 1,
                  f"got {vault_rows}")
            s, b = rest(url, anon, "GET",
                        "/rest/v1/teacher_whatsapp_config?select=*"
                        f"&teacher_id=eq.{other_teacher_id}",
                        jwt=other_jwt)
            check("owner reads his own config row",
                  s == 200 and isinstance(b, list) and len(b) == 1,
                  f"got {s} {str(b)[:120]}")
            check("the token value never appears in any client response",
                  dummy_token not in json.dumps(b), "token leaked in config GET")
            s, b = rest(url, anon, "GET",
                        "/rest/v1/teacher_whatsapp_config?select=*"
                        f"&teacher_id=eq.{other_teacher_id}",
                        jwt=demo_jwt)
            check("demo teacher reads none of other's whatsapp config",
                  s == 200 and b == [], f"got {s} {str(b)[:80]}")
            s, b = rest(url, anon, "PATCH",
                        f"/rest/v1/teacher_whatsapp_config?teacher_id=eq.{other_teacher_id}",
                        jwt=demo_jwt, body={"enabled": False})
            still = sql(
                ref,
                "select enabled from teacher_whatsapp_config "
                f"where teacher_id = '{other_teacher_id}'",
            )
            check("demo teacher cannot modify other's whatsapp config",
                  still and still[0]["enabled"] is True, f"got {still}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/set_teacher_whatsapp_token",
                        jwt=demo_jwt,
                        body={"p_teacher_id": other_teacher_id,
                              "p_token": "intruder-token"})
            check("demo teacher cannot set other's token (RPC guard)",
                  s >= 400, f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "GET",
                        "/rest/v1/teacher_whatsapp_config?select=*"
                        f"&teacher_id=eq.{other_teacher_id}",
                        jwt=asst_jwt)
            check("assistant reads no whatsapp config (owner-only)",
                  s == 200 and b == [], f"got {s}")
            s, b = rest(url, anon, "GET",
                        "/rest/v1/teacher_whatsapp_config?select=*")
            check("anon reads no whatsapp config", s == 200 and b == [],
                  f"got {s}")
            s, b = rest(url, anon, "POST",
                        "/rest/v1/rpc/resolve_whatsapp_channel_internal",
                        body={"p_user_id": other_uid})
            check("anon cannot execute the internal channel resolver",
                  s in (401, 403, 404) and dummy_token not in json.dumps(b),
                  f"got {s}")
            s, b = rest(url, anon, "POST",
                        "/rest/v1/rpc/get_teacher_whatsapp_token_internal",
                        jwt=other_jwt, body={"p_teacher_id": other_teacher_id})
            check("even the owner cannot execute the token reader RPC",
                  s in (401, 403, 404) and dummy_token not in json.dumps(b),
                  f"got {s}")
        finally:
            # تنظيف القسم نفسه: حذف التوكن من Vault عبر RPC المالك ثم الصف
            try:
                rest(url, anon, "POST", "/rest/v1/rpc/set_teacher_whatsapp_token",
                     jwt=other_jwt,
                     body={"p_teacher_id": other_teacher_id, "p_token": ""})
            except Exception:
                pass
            sql(ref, "delete from teacher_whatsapp_config "
                     f"where teacher_id = '{other_teacher_id}'")

        # ---------- WHATSAPP MESSAGING (0045 — قوالب Utility + سجل الرسائل) ----------
        print("WHATSAPP MESSAGING (0045):")
        try:
            s, b = rest(url, anon, "POST", "/rest/v1/teacher_whatsapp_templates",
                        jwt=demo_jwt,
                        body={"teacher_id": demo_teacher, "kind": "arrival_notice",
                              "template_name": "arrival_notice", "language": "ar",
                              "status": "ready"})
            check("owner creates his whatsapp template row", s in (200, 201),
                  f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "GET",
                        "/rest/v1/teacher_whatsapp_templates?select=*"
                        f"&teacher_id=eq.{demo_teacher}",
                        jwt=demo_jwt)
            check("owner reads his template rows",
                  s == 200 and isinstance(b, list) and len(b) == 1,
                  f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "GET",
                        "/rest/v1/teacher_whatsapp_templates?select=*"
                        f"&teacher_id=eq.{demo_teacher}",
                        jwt=other_jwt)
            check("other teacher reads none of demo's templates",
                  s == 200 and b == [], f"got {s} {str(b)[:80]}")
            s, b = rest(url, anon, "POST", "/rest/v1/teacher_whatsapp_templates",
                        jwt=other_jwt,
                        body={"teacher_id": demo_teacher, "kind": "absence_notice",
                              "template_name": "absence_notice", "language": "ar",
                              "status": "ready"})
            check("other teacher cannot create a template row for demo",
                  s >= 400, f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "GET",
                        "/rest/v1/teacher_whatsapp_templates?select=*"
                        f"&teacher_id=eq.{demo_teacher}",
                        jwt=asst_jwt)
            check("assistant reads no whatsapp templates (owner-only)",
                  s == 200 and b == [], f"got {s}")
            s, b = rest(url, anon, "GET",
                        "/rest/v1/teacher_whatsapp_templates?select=*")
            check("anon reads no whatsapp templates", s == 200 and b == [],
                  f"got {s}")
            # سجل الرسائل: الكتابة service-role فقط — حتى المالك لا يُدخل
            s, b = rest(url, anon, "POST", "/rest/v1/whatsapp_message_log",
                        jwt=demo_jwt,
                        body={"teacher_id": demo_teacher, "kind": "arrival_notice",
                              "template_name": "arrival_notice",
                              "recipient_phone": "201012345678", "status": "sent"})
            check("even the owner cannot insert a message log row (service-role writes only)",
                  s >= 400, f"got {s} {str(b)[:120]}")
            sql(ref, "insert into whatsapp_message_log "
                     "(teacher_id, kind, template_name, recipient_phone, status, meta_message_id) "
                     f"values ('{demo_teacher}', 'arrival_notice', 'arrival_notice', "
                     "'201012345678', 'sent', 'wamid.authz')")
            s, b = rest(url, anon, "GET",
                        "/rest/v1/whatsapp_message_log?select=*"
                        f"&teacher_id=eq.{demo_teacher}",
                        jwt=demo_jwt)
            check("owner reads his message log rows",
                  s == 200 and isinstance(b, list) and len(b) == 1,
                  f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "GET",
                        "/rest/v1/whatsapp_message_log?select=*"
                        f"&teacher_id=eq.{demo_teacher}",
                        jwt=other_jwt)
            check("other teacher reads none of demo's message log",
                  s == 200 and b == [], f"got {s} {str(b)[:80]}")
            s, b = rest(url, anon, "GET",
                        "/rest/v1/whatsapp_message_log?select=*"
                        f"&teacher_id=eq.{demo_teacher}",
                        jwt=asst_jwt)
            check("assistant reads no message log (owner-only)",
                  s == 200 and b == [], f"got {s}")
            s, b = rest(url, anon, "GET",
                        "/rest/v1/whatsapp_message_log?select=*")
            check("anon reads no message log", s == 200 and b == [],
                  f"got {s}")
            rest(url, anon, "PATCH",
                 f"/rest/v1/whatsapp_message_log?teacher_id=eq.{demo_teacher}",
                 jwt=demo_jwt, body={"status": "read"})
            still = sql(ref, "select status from whatsapp_message_log "
                             f"where teacher_id = '{demo_teacher}'")
            check("owner cannot update message log rows (webhook-only writes)",
                  still and still[0]["status"] == "sent", f"got {still}")
        finally:
            sql(ref, "delete from teacher_whatsapp_templates "
                     f"where teacher_id = '{demo_teacher}'")
            sql(ref, "delete from whatsapp_message_log "
                     f"where teacher_id = '{demo_teacher}'")

        # ---------- ASSISTANT RUNS (0048 — سجل المساعد + آلة التأكيد) ----------
        print("ASSISTANT RUNS (0048):")
        try:
            # معرّفات صفوف القسم نفسه (تصليب تشغيلة 6): الفحوص
            # والتنظيف بقوا بنطاق الصفوف دي بس — مدرس الديمو بقى
            # عنده صفوف استخدام حي حقيقية، والعدّ المطلق أسقط
            # فحصين في تشغيلة 6 والمسح الشامل كان بيمسح الحي منها.
            read_run_id = None
            run_id = None
            run2 = None
            hash_a = "a" * 64
            s, b = rest(url, anon, "GET", "/rest/v1/assistant_runs?select=id")
            check("anon cannot read assistant_runs (no grant)",
                  s in (401, 403), f"got {s}")
            s, b = rest(url, anon, "GET", "/rest/v1/assistant_runs?select=id",
                        jwt=other_jwt)
            check("other teacher reads no assistant_runs",
                  s == 200 and b == [], f"got {s} {str(b)[:80]}")
            s, b = rest(url, anon, "POST", "/rest/v1/assistant_runs",
                        jwt=demo_jwt,
                        body={"teacher_id": demo_teacher, "actor_user_id": demo_uid,
                              "actor_role": "owner", "kind": "read",
                              "tool": "unpaid_students", "status": "answered"})
            check("even the owner cannot insert an assistant run directly (RPC only)",
                  s >= 400, f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "PATCH",
                        f"/rest/v1/assistant_runs?teacher_id=eq.{demo_teacher}",
                        jwt=demo_jwt, body={"status": "executed"})
            check("owner cannot update assistant runs directly (RPC only)",
                  s >= 400, f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/assistant_begin_read",
                        jwt=other_jwt,
                        body={"p_teacher_id": demo_teacher, "p_tool": "unpaid_students",
                              "p_request": "unpaid", "p_result": {}})
            check("begin_read RPC rejects a non-member actor",
                  s >= 400, f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/assistant_begin_read",
                        body={"p_teacher_id": demo_teacher, "p_tool": "unpaid_students",
                              "p_request": "unpaid", "p_result": {}})
            check("anon cannot call assistant_begin_read",
                  s in (401, 403, 404), f"got {s}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/assistant_begin_read",
                        jwt=demo_jwt,
                        body={"p_teacher_id": demo_teacher, "p_tool": "unpaid_students",
                              "p_request": "unpaid", "p_result": {"total_balance": 0}})
            check("owner logs a read run via RPC",
                  s == 200 and isinstance(b, str) and len(b) == 36,
                  f"got {s} {str(b)[:120]}")
            read_run_id = b if isinstance(b, str) and len(b) == 36 else None
            s, b = rest(url, anon, "GET",
                        "/rest/v1/assistant_runs?select=id,status"
                        f"&teacher_id=eq.{demo_teacher}", jwt=demo_jwt)
            check("owner reads his assistant runs",
                  s == 200 and isinstance(b, list)
                  and any(r.get("id") == read_run_id
                          and r.get("status") == "answered" for r in b),
                  f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "GET",
                        "/rest/v1/assistant_runs?select=id"
                        f"&teacher_id=eq.{demo_teacher}", jwt=asst_jwt)
            check("assistant member reads no assistant runs (owner-only)",
                  s == 200 and b == [], f"got {s}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/assistant_create_proposal",
                        jwt=demo_jwt,
                        body={"p_teacher_id": demo_teacher, "p_tool": "add_student",
                              "p_request": "add-student",
                              "p_payload": {"name": "authz", "group_id": demo_student},
                              "p_payload_hash": hash_a})
            run_id = b.get("id") if isinstance(b, dict) else None
            check("owner creates a proposal via RPC",
                  s == 200 and bool(run_id), f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/assistant_confirm_proposal",
                        jwt=demo_jwt,
                        body={"p_run_id": run_id, "p_payload_hash": "b" * 64})
            check("confirm with a wrong hash is rejected",
                  s >= 400, f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/assistant_confirm_proposal",
                        jwt=asst_jwt,
                        body={"p_run_id": run_id, "p_payload_hash": hash_a})
            check("confirm by a non-proposer is rejected",
                  s >= 400, f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/assistant_confirm_proposal",
                        jwt=demo_jwt,
                        body={"p_run_id": run_id, "p_payload_hash": hash_a})
            check("confirm with the stored hash returns the stored payload",
                  s == 200 and isinstance(b, dict) and b.get("tool") == "add_student",
                  f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/assistant_complete_run",
                        jwt=demo_jwt,
                        body={"p_run_id": run_id, "p_success": True,
                              "p_result": {"student_id": "x"}, "p_error": None})
            check("confirmed run completes as executed",
                  s == 200, f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/assistant_create_proposal",
                        jwt=demo_jwt,
                        body={"p_teacher_id": demo_teacher, "p_tool": "add_student",
                              "p_request": "add-student",
                              "p_payload": {"name": "authz2", "group_id": demo_student},
                              "p_payload_hash": hash_a})
            run2 = b.get("id") if isinstance(b, dict) else None
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/assistant_cancel_run",
                        jwt=demo_jwt,
                        body={"p_run_id": run2, "p_reason": "stopped"})
            check("pending proposal can be stopped by its proposer",
                  s == 200, f"got {s} {str(b)[:120]}")
            own48 = [x for x in (read_run_id, run_id, run2) if x]
            rows = sql(ref, "select status from assistant_runs "
                            "where id in ("
                            + ", ".join(f"'{x}'" for x in own48)
                            + ") order by created_at") if own48 else []
            check("run states persisted (answered/executed/stopped)",
                  [r["status"] for r in rows] == ["answered", "executed", "stopped"],
                  f"got {rows}")
        finally:
            # تنظيف بمعرّفات صفوف القسم نفسه فقط — لا مسح شامل:
            # صفوف الاستخدام الحي لمدرس الديمو مش بتاعة القسم.
            own48 = [x for x in (read_run_id, run_id, run2) if x]
            if own48:
                sql(ref, "delete from assistant_runs where id in ("
                         + ", ".join(f"'{x}'" for x in own48) + ")")

        # ---------- PROVIDER KEYS (0049 — مفتاح المزوّد BYOK) ----------
        # 0081 (MR-D11): بطل القسم صار other — الديمو مقفول خادمياً
        # على التكاملات؛ وعضوية asst تحت other مؤقتة حول فحص
        # قراءة النص المشفّر فقط (تُحذف فوراً بعده).
        print("PROVIDER KEYS (0049):")
        fake_ct = "ZmFrZS1jaXBoZXJ0ZXh0LWZvci1hdXRoei10ZXN0cy0wMDE="
        fake_iv = "aXYtZm9yLWF1dGh6LXRlc3QtMDAx"
        try:
            s, b = rest(url, anon, "GET", "/rest/v1/teacher_ai_keys?select=teacher_id")
            check("anon cannot read teacher_ai_keys (no grant at all)",
                  s in (401, 403), f"got {s}")
            s, b = rest(url, anon, "GET", "/rest/v1/teacher_ai_keys?select=teacher_id",
                        jwt=other_jwt)
            check("even the owner cannot read teacher_ai_keys directly (RPC only)",
                  s in (401, 403), f"got {s}")
            s, b = rest(url, anon, "GET", "/rest/v1/teacher_ai_keys?select=teacher_id",
                        jwt=asst_jwt)
            check("member cannot read teacher_ai_keys directly either",
                  s in (401, 403), f"got {s}")
            s, b = rest(url, anon, "POST", "/rest/v1/teacher_ai_keys",
                        jwt=other_jwt,
                        body={"teacher_id": other_teacher_id, "provider": "gemini",
                              "key_ciphertext": fake_ct, "key_iv": fake_iv})
            check("owner cannot insert a key row directly",
                  s >= 400, f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/assistant_save_provider_key",
                        jwt=asst_jwt,
                        body={"p_teacher_id": other_teacher_id, "p_provider": "gemini",
                              "p_model": None, "p_base_url": None,
                              "p_ciphertext": fake_ct, "p_iv": fake_iv})
            check("member cannot save a provider key (owner-only)",
                  s >= 400, f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/assistant_save_provider_key",
                        jwt=demo_jwt,
                        body={"p_teacher_id": other_teacher_id, "p_provider": "gemini",
                              "p_model": None, "p_base_url": None,
                              "p_ciphertext": fake_ct, "p_iv": fake_iv})
            check("a stranger cannot save a key for someone else's centre",
                  s >= 400, f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/assistant_save_provider_key",
                        jwt=other_jwt,
                        body={"p_teacher_id": other_teacher_id, "p_provider": "gemini",
                              "p_model": None, "p_base_url": None,
                              "p_ciphertext": fake_ct, "p_iv": fake_iv})
            check("owner saves a provider key via RPC (ciphertext only)",
                  s == 200 and isinstance(b, dict) and b.get("is_set") is True
                  and "key_ciphertext" not in str(b) and fake_ct not in str(b),
                  f"got {s} {str(b)[:160]}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/assistant_provider_key_status",
                        jwt=asst_jwt, body={"p_teacher_id": other_teacher_id})
            check("member cannot read key status (owner-only)",
                  s >= 400, f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/assistant_provider_key_status",
                        jwt=other_jwt, body={"p_teacher_id": other_teacher_id})
            check("owner key status is metadata only — never the ciphertext",
                  s == 200 and isinstance(b, dict) and b.get("is_set") is True
                  and b.get("provider") == "gemini" and fake_ct not in str(b),
                  f"got {s} {str(b)[:160]}")
            # عضوية مؤقتة تحت other لفحص قراءة النص المشفّر فقط — asst عضو
            # في الديمو أصلاً لا في other؛ تُحذف فوراً بعد الفحص حتى لا
            # تلوّث أقساماً لاحقة تعتبر asst غريباً عن other.
            sql(ref, "insert into teacher_members (teacher_id, user_id, role, "
                     "permissions, status) values "
                     f"('{other_teacher_id}', '{asst_uid}', 'assistant', "
                     "'{}'::jsonb, 'active') "
                     "on conflict (teacher_id, user_id) do nothing")
            try:
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/assistant_read_provider_key",
                            jwt=asst_jwt, body={"p_teacher_id": other_teacher_id})
                check("member CAN read the ciphertext row (Edge function path — "
                      "useless without the platform encryption key)",
                      s == 200 and isinstance(b, dict)
                      and b.get("key_ciphertext") == fake_ct,
                      f"got {s} {str(b)[:160]}")
            finally:
                sql(ref, "delete from teacher_members "
                         f"where teacher_id = '{other_teacher_id}' "
                         f"and user_id = '{asst_uid}'")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/assistant_read_provider_key",
                        jwt=demo_jwt, body={"p_teacher_id": other_teacher_id})
            check("a stranger cannot read the ciphertext row",
                  s >= 400, f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/assistant_delete_provider_key",
                        jwt=asst_jwt, body={"p_teacher_id": other_teacher_id})
            check("member cannot delete the provider key",
                  s >= 400, f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/assistant_delete_provider_key",
                        jwt=other_jwt, body={"p_teacher_id": other_teacher_id})
            check("owner deletes the provider key",
                  s == 200, f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/assistant_provider_key_status",
                        jwt=other_jwt, body={"p_teacher_id": other_teacher_id})
            check("status after delete reports no key",
                  s == 200 and isinstance(b, dict) and b.get("is_set") is False,
                  f"got {s} {str(b)[:120]}")
        finally:
            sql(ref, "delete from teacher_ai_keys "
                     f"where teacher_id = '{other_teacher_id}'")

        # ---------- DEMO INTEGRATION LOCK (0081 — MR-D11) ----------
        # حساب الديمو المشترك (باسورد عامة): كتابات التكاملات مقفولة خادمياً
        # (مشغّل على teacher_whatsapp_config / teacher_ai_keys + حارس صريح
        # في set_teacher_whatsapp_token وassistant_save/delete_provider_key).
        # القسم يتخطى نفسه بنعومة على أي قاعدة لم تُطبَّق عليها 0081 بعد.
        print("DEMO INTEGRATION LOCK (0081):")
        has_0081 = sql(ref, "select to_regproc('public.is_demo_teacher') as f")
        if not has_0081 or not has_0081[0]["f"]:
            print("  (0081 not applied on this DB — section skipped)")
        else:
            lock_ct = "bG9jay1jaXBoZXJ0ZXh0LWZvci1hdXRoei10ZXN0cy0wMDgw"
            lock_iv = "aXYtZm9yLWF1dGh6LXRlc3QtMDA4MA=="
            lock_token = "wa-lock-probe-" + secrets.token_urlsafe(12)
            before_cfg = sql(
                ref, "select count(*) as c from teacher_whatsapp_config "
                     f"where teacher_id = '{demo_teacher}'")
            try:
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/is_demo_teacher",
                            jwt=demo_jwt, body={"p_teacher_id": demo_teacher})
                check("is_demo_teacher is true for the demo teacher",
                      s == 200 and b is True, f"got {s} {str(b)[:80]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/is_demo_teacher",
                            jwt=other_jwt, body={"p_teacher_id": other_teacher_id})
                check("is_demo_teacher is false for another teacher",
                      s == 200 and b is False, f"got {s} {str(b)[:80]}")
                s, b = rest(url, anon, "POST", "/rest/v1/teacher_whatsapp_config",
                            jwt=demo_jwt,
                            body={"teacher_id": demo_teacher, "enabled": True,
                                  "phone_number_id": "555000111",
                                  "waba_id": "555222",
                                  "template_name": "otp_code",
                                  "template_language": "ar"})
                check("demo cannot upsert a whatsapp config row (0081 trigger)",
                      s >= 400, f"got {s} {str(b)[:120]}")
                after_cfg = sql(
                    ref, "select count(*) as c from teacher_whatsapp_config "
                         f"where teacher_id = '{demo_teacher}'")
                check("no whatsapp config row was created for demo",
                      before_cfg and after_cfg
                      and int(after_cfg[0]["c"]) == int(before_cfg[0]["c"]),
                      f"got before={before_cfg} after={after_cfg}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/set_teacher_whatsapp_token",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher, "p_token": lock_token})
                check("demo cannot set a whatsapp token (0081 RPC guard)",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/assistant_save_provider_key",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher, "p_provider": "gemini",
                                  "p_model": None, "p_base_url": None,
                                  "p_ciphertext": lock_ct, "p_iv": lock_iv})
                check("demo cannot save a provider key (0081 RPC guard)",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/assistant_delete_provider_key",
                            jwt=demo_jwt, body={"p_teacher_id": demo_teacher})
                check("demo cannot delete a provider key (0081 RPC guard)",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "GET",
                            "/rest/v1/teacher_whatsapp_config?select=*"
                            f"&teacher_id=eq.{demo_teacher}",
                            jwt=demo_jwt)
                check("demo still reads whatsapp config (read untouched by 0081)",
                      s == 200 and isinstance(b, list), f"got {s} {str(b)[:80]}")
                s, b = rest(url, anon, "POST", "/rest/v1/teacher_whatsapp_config",
                            jwt=other_jwt,
                            body={"teacher_id": other_teacher_id, "enabled": True,
                                  "phone_number_id": "555000111",
                                  "waba_id": "555222",
                                  "template_name": "otp_code",
                                  "template_language": "ar"})
                check("another teacher can still upsert a whatsapp config row (control)",
                      s in (200, 201), f"got {s} {str(b)[:120]}")
            finally:
                sql(ref, "delete from teacher_whatsapp_config "
                         f"where teacher_id = '{other_teacher_id}'")
                sql(ref, "delete from teacher_ai_keys "
                         f"where teacher_id = '{other_teacher_id}'")
            left_cfg = sql(ref, "select count(*) as c from teacher_whatsapp_config "
                                 f"where teacher_id = '{other_teacher_id}'")
            left_keys = sql(ref, "select count(*) as c from teacher_ai_keys "
                                  f"where teacher_id = '{other_teacher_id}'")
            check("0081 fixtures cleaned",
                  left_cfg and int(left_cfg[0]["c"]) == 0
                  and left_keys and int(left_keys[0]["c"]) == 0,
                  f"got cfg={left_cfg} keys={left_keys}")

        # ---------- PORTAL ACCOUNTS (3A-385 — هجرات 0040/0041/0042) ----------
        print("PORTAL ACCOUNTS (3A-385):")
        pw_guardian = secrets.token_urlsafe(12)
        pw_student = secrets.token_urlsafe(12)
        pw_claimed = secrets.token_urlsafe(12)
        link_raw = "authz-link-" + secrets.token_urlsafe(24)
        link_hash = hashlib.sha256(link_raw.encode()).hexdigest()
        try:
            link_row = sql(
                ref,
                "select gs.guardian_id, gs.student_id, g.phone from "
                "guardian_students gs join guardians g on g.id = gs.guardian_id "
                f"where gs.teacher_id = '{demo_teacher}' limit 1",
            )[0]
            guardian_id = link_row["guardian_id"]
            linked_student = link_row["student_id"]
            guardian_phone = link_row["phone"]
            expected_username = re.sub(r"\D", "", guardian_phone)
            if expected_username.startswith("0020"):
                expected_username = "0" + expected_username[4:]
            elif expected_username.startswith("20") and len(expected_username) == 12:
                expected_username = "0" + expected_username[2:]
            unlinked_student = sql(
                ref,
                f"select id from students where teacher_id = '{demo_teacher}' "
                f"and id not in (select student_id from guardian_students "
                f"where guardian_id = '{guardian_id}') limit 1",
            )[0]["id"]
            student_code = sql(
                ref, f"select public_code from students where id = '{linked_student}'"
            )[0]["public_code"]

            # عزل الجدولين: لا قراءة إلا للمالك عبر RLS
            s, b = rest(url, anon, "GET", "/rest/v1/portal_accounts?select=id")
            check("anon reads no portal accounts", s == 200 and b == [], f"got {s}")
            s, b = rest(url, anon, "GET", "/rest/v1/portal_sessions?select=id")
            check("anon reads no portal sessions", s == 200 and b == [], f"got {s}")
            s, b = rest(url, anon, "GET", "/rest/v1/portal_accounts?select=id",
                        jwt=other_jwt)
            check("other teacher reads no portal accounts", s == 200 and b == [],
                  f"got {s}")
            s, b = rest(url, anon, "GET", "/rest/v1/portal_accounts?select=id",
                        jwt=asst_jwt)
            check("assistant reads no portal accounts (owner-only)",
                  s == 200 and b == [], f"got {s}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_account_upsert",
                        body={"p_teacher_id": demo_teacher, "p_role": "student",
                              "p_target_id": linked_student, "p_password": "x" * 8})
            check("anon cannot execute portal_account_upsert",
                  s in (401, 403, 404), f"got {s}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_norm_phone",
                        body={"p_phone": "01000000000"})
            check("anon cannot execute the internal phone normalizer",
                  s in (401, 403, 404), f"got {s}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_account_upsert",
                        jwt=other_jwt,
                        body={"p_teacher_id": demo_teacher, "p_role": "student",
                              "p_target_id": linked_student, "p_password": "x" * 8})
            check("other teacher cannot upsert an account for demo (RPC guard)",
                  s >= 400 and "authoriz" in json.dumps(b).lower(), f"got {s}")

            # إنشاء الحسابين بيد المالك — اسم الدخول يُشتق خادمياً
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_account_upsert",
                        jwt=demo_jwt,
                        body={"p_teacher_id": demo_teacher, "p_role": "guardian",
                              "p_target_id": guardian_id, "p_password": pw_guardian})
            guardian_account = b.get("account_id") if isinstance(b, dict) else None
            check("owner upserts a guardian account with server-derived username",
                  s == 200 and isinstance(b, dict)
                  and b.get("username") == expected_username,
                  f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_account_upsert",
                        jwt=demo_jwt,
                        body={"p_teacher_id": demo_teacher, "p_role": "student",
                              "p_target_id": linked_student, "p_password": pw_student})
            check("owner upserts a student account (username = public code)",
                  s == 200 and isinstance(b, dict)
                  and b.get("username") == student_code.upper(),
                  f"got {s} {str(b)[:120]}")

            # الدخول: خطأ عام للفشل، وجلسة عاملة للنجاح
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_login",
                        body={"p_username": guardian_phone,
                              "p_password": "definitely-wrong"})
            # فشل الاعتماد يعود داخل النطاق {error} (0043) حتى يصمد
            # تحديث عدّاد المحاولات — لا جلسة ولا كشف إضافي.
            check("login with a wrong password is rejected generically",
                  s == 200 and isinstance(b, dict)
                  and b.get("error") == "invalid credentials"
                  and not b.get("session_token"),
                  f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_login",
                        body={"p_username": guardian_phone, "p_password": pw_guardian})
            g_session = b.get("session_token") if isinstance(b, dict) else None
            check("guardian login returns a session for his linked students",
                  s == 200 and bool(g_session) and isinstance(b, dict)
                  and any(st.get("id") == linked_student
                          for st in b.get("students", [])),
                  f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_overview_by_token",
                        body={"p_token": g_session, "p_student_id": linked_student})
            check("guardian session opens the overview (unified validator)",
                  s == 200 and isinstance(b, dict) and "sections" in b,
                  f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_overview_by_token",
                        body={"p_token": g_session, "p_student_id": unlinked_student})
            check("guardian session is rejected for an unlinked student",
                  s >= 400 and "authoriz" in json.dumps(b).lower(), f"got {s}")

            # التوافق الخلفي: رابط قديم يعمل، والـ claim يبني كلمة سر فوقه
            sql(
                ref,
                "insert into guardian_access_tokens (teacher_id, guardian_id, "
                "student_id, token_hash, expires_at) values "
                f"('{demo_teacher}', '{guardian_id}', '{linked_student}', "
                f"'{link_hash}', now() + interval '30 days')",
            )
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_overview_by_token",
                        body={"p_token": link_raw, "p_student_id": linked_student})
            check("a pre-existing link token still works (backward compat)",
                  s == 200 and isinstance(b, dict) and "student" in b, f"got {s}")
            s, b = rest(url, anon, "POST",
                        "/rest/v1/rpc/portal_account_claim_guardian",
                        body={"p_token": link_raw, "p_student_id": linked_student,
                              "p_password": pw_claimed})
            check("guardian claims a password from inside the portal via his link",
                  s == 200 and isinstance(b, dict)
                  and b.get("username") == expected_username,
                  f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_login",
                        body={"p_username": guardian_phone, "p_password": pw_claimed})
            g_session2 = b.get("session_token") if isinstance(b, dict) else None
            check("login works with the claimed password",
                  s == 200 and bool(g_session2), f"got {s}")

            # إخفاء قسم المال: الرصيد لا يصل أصلاً (0038). الاعتماد هنا
            # هو الجلسة لا الرابط: منذ 0056 الـ claim يستهلك الرابط،
            # والجلسة صالحة قبلها وبعدها (المدقق الموحد 0042).
            rest(url, anon, "PATCH",
                 f"/rest/v1/teacher_settings?teacher_id=eq.{demo_teacher}",
                 jwt=demo_jwt, body={"portal_guardian_show_money": False})
            try:
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/portal_overview_by_token",
                            body={"p_token": g_session2,
                                  "p_student_id": linked_student})
                check("hidden money section: balance never leaves the server",
                      s == 200 and isinstance(b, dict)
                      and b.get("balance") is None
                      and b.get("sections", {}).get("money") is False,
                      f"got {s} {str(b)[:160]}")
            finally:
                rest(url, anon, "PATCH",
                     f"/rest/v1/teacher_settings?teacher_id=eq.{demo_teacher}",
                     jwt=demo_jwt, body={"portal_guardian_show_money": True})

            # دخول الطالب بكوده (أحرف صغيرة تُطبَّع) وجلسة تعمل ثم تُبطَل بالخروج
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_login",
                        body={"p_username": student_code.lower(),
                              "p_password": pw_student})
            s_session = b.get("session_token") if isinstance(b, dict) else None
            check("student login by public code (case-insensitive) works",
                  s == 200 and bool(s_session), f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "POST",
                        "/rest/v1/rpc/student_portal_overview_by_token",
                        body={"p_token": s_session})
            check("student session opens the student overview",
                  s == 200 and isinstance(b, dict) and "sections" in b, f"got {s}")
            rest(url, anon, "POST", "/rest/v1/rpc/portal_logout",
                 body={"p_session_token": s_session})
            s, b = rest(url, anon, "POST",
                        "/rest/v1/rpc/student_portal_overview_by_token",
                        body={"p_token": s_session})
            check("logout revokes the session immediately",
                  s >= 400, f"got {s}")

            # القفل بعد 8 محاولات فاشلة على حساب طالب آخر
            rest(url, anon, "POST", "/rest/v1/rpc/portal_account_upsert",
                 jwt=demo_jwt,
                 body={"p_teacher_id": demo_teacher, "p_role": "student",
                       "p_target_id": unlinked_student, "p_password": pw_student})
            unlinked_code = sql(
                ref, f"select public_code from students where id = '{unlinked_student}'"
            )[0]["public_code"]
            for _ in range(8):
                rest(url, anon, "POST", "/rest/v1/rpc/portal_login",
                     body={"p_username": unlinked_code, "p_password": "nope-nope"})
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_login",
                        body={"p_username": unlinked_code, "p_password": pw_student})
            check("account locks after 8 failed attempts (correct pw still rejected)",
                  s == 200 and isinstance(b, dict)
                  and b.get("error") == "invalid credentials"
                  and not b.get("session_token"),
                  f"got {s} {str(b)[:120]}")

            # تعطيل الحساب يوقف الدخول والجلسات الحية فوراً
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_account_set_active",
                        jwt=demo_jwt,
                        body={"p_account_id": guardian_account, "p_active": False})
            check("owner can disable a portal account", s == 200, f"got {s}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_login",
                        body={"p_username": guardian_phone, "p_password": pw_claimed})
            check("disabled account cannot log in",
                  s == 200 and isinstance(b, dict)
                  and b.get("error") == "invalid credentials"
                  and not b.get("session_token"),
                  f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_overview_by_token",
                        body={"p_token": g_session2, "p_student_id": linked_student})
            check("disabling kills the account's live sessions",
                  s >= 400, f"got {s}")
        finally:
            sql(ref, "delete from portal_accounts "
                     f"where teacher_id = '{demo_teacher}'")
            sql(ref, "delete from guardian_access_tokens "
                     f"where token_hash = '{link_hash}'")
            rest(url, anon, "PATCH",
                 f"/rest/v1/teacher_settings?teacher_id=eq.{demo_teacher}",
                 jwt=demo_jwt, body={"portal_guardian_show_money": True})
            left = sql(ref, "select count(*) as c from portal_accounts "
                            f"where teacher_id = '{demo_teacher}'")
            check("portal account fixtures cleaned",
                  left and int(left[0]["c"]) == 0, f"got {left}")

        # ---------- PORTAL ACCOUNTS COMPLETION (0056 — المهمة 20 / 3A-895) ----------
        # ⚠️ المهاجرة 0056 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود دالة فتح الجلسة
        # الجديدة أولاً: إن غابت يطبع تخطياً موثقاً (لا فشل — الغياب هو
        # الحالة المتوقعة حتى البوابة)، وبعد التطبيق يشتغل كاملاً
        # تلقائياً في نفس التشغيلة.
        print("PORTAL ACCOUNTS COMPLETION (0056):")
        probe56 = sql(ref, "select count(*) as c from pg_proc "
                           "where proname = 'portal_issue_session'")
        if not probe56 or int(probe56[0]["c"]) == 0:
            print("  SKIP 0056 live section — migration 0056 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate)")
        else:
            pw56_student = secrets.token_urlsafe(12)
            pw56_claim = secrets.token_urlsafe(12)
            g56_raw = "authz56-g-" + secrets.token_urlsafe(24)
            g56_hash = hashlib.sha256(g56_raw.encode()).hexdigest()
            s56_raw = "authz56-s-" + secrets.token_urlsafe(24)
            s56_hash = hashlib.sha256(s56_raw.encode()).hexdigest()
            test_phone56 = "0100" + "".join(
                secrets.choice("0123456789") for _ in range(7))
            stu56 = None
            orig_phone56 = None
            try:
                link56 = sql(
                    ref,
                    "select gs.guardian_id, gs.student_id, g.phone from "
                    "guardian_students gs join guardians g on g.id = gs.guardian_id "
                    f"where gs.teacher_id = '{demo_teacher}' limit 1",
                )[0]
                g56 = link56["guardian_id"]
                stu56 = link56["student_id"]
                g56_phone = link56["phone"]
                orig_phone56 = sql(
                    ref, f"select phone from students where id = '{stu56}'"
                )[0]["phone"]
                sql(ref, f"update students set phone = '{test_phone56}' "
                         f"where id = '{stu56}'")

                # حساب طالب بيد المالك، ثم الدخول برقم الموبايل المسجل
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_account_upsert",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher, "p_role": "student",
                                  "p_target_id": stu56, "p_password": pw56_student})
                check("0056: owner upserts the student account",
                      s == 200 and isinstance(b, dict) and bool(b.get("account_id")),
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_login",
                            body={"p_username": "+20" + test_phone56[1:],
                                  "p_password": "definitely-wrong"})
                check("0056: phone login rejects a wrong password generically",
                      s == 200 and isinstance(b, dict)
                      and b.get("error") == "invalid credentials"
                      and not b.get("session_token"),
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_login",
                            body={"p_username": "+20" + test_phone56[1:],
                                  "p_password": pw56_student})
                s56_session = b.get("session_token") if isinstance(b, dict) else None
                check("0056: student logs in by his registered mobile number",
                      s == 200 and bool(s56_session) and isinstance(b, dict)
                      and b.get("student_id") == stu56,
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/student_portal_overview_by_token",
                            body={"p_token": s56_session})
                check("0056: the phone-login session opens the student overview",
                      s == 200 and isinstance(b, dict) and "sections" in b,
                      f"got {s}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_login",
                            body={"p_username": "01009999999",
                                  "p_password": pw56_student})
                check("0056: an unregistered phone gets the same generic error",
                      s == 200 and isinstance(b, dict)
                      and b.get("error") == "invalid credentials"
                      and not b.get("session_token"),
                      f"got {s} {str(b)[:120]}")

                # claim ولي الأمر: يستهلك الرابط ويفتح جلسة فوراً
                sql(ref, "insert into guardian_access_tokens (teacher_id, "
                         "guardian_id, student_id, token_hash, expires_at) values "
                         f"('{demo_teacher}', '{g56}', '{stu56}', '{g56_hash}', "
                         "now() + interval '30 days')")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/portal_account_claim_guardian",
                            body={"p_token": g56_raw, "p_student_id": stu56,
                                  "p_password": pw56_claim})
                g56_session = b.get("session_token") if isinstance(b, dict) else None
                check("0056: guardian claim returns an open account session",
                      s == 200 and bool(g56_session) and isinstance(b, dict)
                      and bool(b.get("account_id")),
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_overview_by_token",
                            body={"p_token": g56_session, "p_student_id": stu56})
                check("0056: the claim session opens the guardian overview",
                      s == 200 and isinstance(b, dict) and "sections" in b,
                      f"got {s}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_overview_by_token",
                            body={"p_token": g56_raw, "p_student_id": stu56})
                check("0056: the claimed guardian link is dead (first entry only)",
                      s >= 400, f"got {s}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_login",
                            body={"p_username": g56_phone, "p_password": pw56_claim})
                check("0056: guardian logs in with the claimed password",
                      s == 200 and isinstance(b, dict)
                      and bool(b.get("session_token")),
                      f"got {s}")

                # claim الطالب: يستهلك رابطه هو الآخر
                sql(ref, "insert into student_access_tokens (teacher_id, "
                         "student_id, token_hash, expires_at) values "
                         f"('{demo_teacher}', '{stu56}', '{s56_hash}', "
                         "now() + interval '30 days')")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/portal_account_claim_student",
                            body={"p_token": s56_raw, "p_password": pw56_claim})
                sc56_session = b.get("session_token") if isinstance(b, dict) else None
                check("0056: student claim returns an open account session",
                      s == 200 and bool(sc56_session),
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/student_portal_overview_by_token",
                            body={"p_token": s56_raw})
                check("0056: the claimed student link is dead (first entry only)",
                      s >= 400, f"got {s}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/student_portal_overview_by_token",
                            body={"p_token": sc56_session})
                check("0056: the student claim session opens the overview",
                      s == 200 and isinstance(b, dict) and "sections" in b,
                      f"got {s}")
            finally:
                sql(ref, "delete from portal_accounts "
                         f"where teacher_id = '{demo_teacher}'")
                sql(ref, "delete from guardian_access_tokens "
                         f"where token_hash = '{g56_hash}'")
                sql(ref, "delete from student_access_tokens "
                         f"where token_hash = '{s56_hash}'")
                if stu56 is not None:
                    if orig_phone56 is None:
                        sql(ref, f"update students set phone = null "
                                 f"where id = '{stu56}'")
                    else:
                        sql(ref, f"update students set phone = '{orig_phone56}' "
                                 f"where id = '{stu56}'")
                left = sql(ref, "select count(*) as c from portal_accounts "
                                f"where teacher_id = '{demo_teacher}'")
                check("0056 fixtures cleaned",
                      left and int(left[0]["c"]) == 0, f"got {left}")

        # ---------- PORTAL CENTRE PICKER (0099 — 3A-957) ----------
        # ⚠️ المهاجرة 0099 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة**
        # بعد بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود دالة إكمال
        # الاختيار أولاً: إن غابت يطبع تخطياً موثقاً (لا فشل — الغياب
        # هو الحالة المتوقعة حتى البوابة)، وبعد التطبيق يشتغل كاملاً
        # تلقائياً في نفس التشغيلة: طالب واحد بحسابَي بوابة عند
        # مدرسَين بنفس اسم الدخول وكلمة السر — الدخول يعرض السنترين
        # بلا جلسة، والاختيار يفتح جلسة السنتر المختار وحده.
        print("PORTAL CENTRE PICKER (0099):")
        probe98 = sql(ref, "select count(*) as c from pg_proc "
                           "where proname = 'portal_login_choose'")
        if not probe98 or int(probe98[0]["c"]) == 0:
            print("  SKIP 0099 live section — migration 0099 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate)")
        else:
            pw98 = secrets.token_urlsafe(12)
            pw98_owner = secrets.token_urlsafe(18)
            uid98 = None
            t98 = None
            stu98_b = None
            try:
                demo_name98 = sql(
                    ref, f"select display_name from teachers "
                         f"where id = '{demo_teacher}'")[0]["display_name"]

                # حساب الطالب عند مدرس الديمو أولاً: مطابقة واحدة
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_account_upsert",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher, "p_role": "student",
                                  "p_target_id": demo_student, "p_password": pw98})
                acc98_a = b.get("account_id") if isinstance(b, dict) else None
                check("0099: owner upserts the first-centre account",
                      s == 200 and bool(acc98_a), f"got {s} {str(b)[:120]}")
                uname98 = sql(
                    ref, f"select username from portal_accounts "
                         f"where id = '{acc98_a}'")[0]["username"]
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_login",
                            body={"p_username": uname98, "p_password": pw98})
                check("0099: a single match still logs in directly (no picker)",
                      s == 200 and isinstance(b, dict)
                      and bool(b.get("session_token"))
                      and b.get("teacher_id") == demo_teacher
                      and not b.get("needs_choice"),
                      f"got {s} {str(b)[:120]}")

                # السنتر الثاني: مدرس وطالب وحساب بوابة بنفس الاعتماد
                uid98 = create_user_sql(ref, "authz-957@teacher-app.test",
                                        pw98_owner)
                sql(ref, "insert into teachers (owner_user_id, display_name) "
                         f"values ('{uid98}', 'Authz957 Centre')")
                t98 = sql(ref, f"select id from teachers "
                               f"where owner_user_id = '{uid98}'")[0]["id"]
                jwt98, _ = sign_in(url, anon, "authz-957@teacher-app.test",
                                   pw98_owner)
                stu98_b = sql(ref, "insert into students (teacher_id, name) "
                                   f"values ('{t98}', 'طالب السنترين') "
                                   "returning id")[0]["id"]
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_account_upsert",
                            jwt=jwt98,
                            body={"p_teacher_id": t98, "p_role": "student",
                                  "p_target_id": stu98_b, "p_password": pw98})
                acc98_b = b.get("account_id") if isinstance(b, dict) else None
                check("0099: second-centre owner upserts the twin account",
                      s == 200 and bool(acc98_b), f"got {s} {str(b)[:120]}")
                # نفس اسم الدخول حرفياً عند السنترين (هوية الطالب الواحد
                # عند مدرسَين — توحيد الاختيار لا توحيد البيانات)
                sql(ref, f"update portal_accounts set username = '{uname98}' "
                         f"where id = '{acc98_b}'")

                s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_login",
                            body={"p_username": uname98, "p_password": pw98})
                choices98 = b.get("choices") if isinstance(b, dict) else None
                names98 = sorted(c.get("teacher_name") for c in choices98) \
                    if isinstance(choices98, list) else []
                check("0099: two matches return the centre picker, no session",
                      s == 200 and isinstance(b, dict)
                      and b.get("needs_choice") is True
                      and isinstance(choices98, list) and len(choices98) == 2
                      and names98 == sorted([demo_name98, "Authz957 Centre"])
                      and not b.get("session_token"),
                      f"got {s} {str(b)[:200]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_login_choose",
                            body={"p_username": uname98, "p_password": pw98,
                                  "p_account_id": "00000000-0000-0000-0000-"
                                                  "000000000000"})
                check("0099: choosing an account outside the matches is generic",
                      s == 200 and isinstance(b, dict)
                      and b.get("error") == "invalid credentials"
                      and not b.get("session_token"),
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_login_choose",
                            body={"p_username": uname98,
                                  "p_password": "definitely-wrong",
                                  "p_account_id": acc98_b})
                check("0099: choose re-verifies the password",
                      s == 200 and isinstance(b, dict)
                      and b.get("error") == "invalid credentials"
                      and not b.get("session_token"),
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_login_choose",
                            body={"p_username": uname98, "p_password": pw98,
                                  "p_account_id": acc98_b})
                sess98 = b.get("session_token") if isinstance(b, dict) else None
                check("0099: choosing the second centre opens ITS session",
                      s == 200 and bool(sess98) and isinstance(b, dict)
                      and b.get("teacher_id") == t98
                      and b.get("student_id") == stu98_b,
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/student_portal_overview_by_token",
                            body={"p_token": sess98})
                check("0099: the chosen session opens the student overview",
                      s == 200 and isinstance(b, dict) and "sections" in b,
                      f"got {s}")
            finally:
                sql(ref, "delete from portal_accounts "
                         f"where teacher_id = '{demo_teacher}'")
                if t98 is not None:
                    sql(ref, "delete from portal_accounts "
                             f"where teacher_id = '{t98}'")
                    sql(ref, f"delete from students where teacher_id = '{t98}'")
                    sql(ref, f"delete from teachers where id = '{t98}'")
                if uid98 is not None:
                    sql(ref, f"delete from auth.users where id = '{uid98}'")
                left = sql(ref, "select count(*) as c from portal_accounts "
                                f"where teacher_id = '{demo_teacher}'")
                check("0099 fixtures cleaned",
                      left and int(left[0]["c"]) == 0, f"got {left}")

        # ---------- GUARDIAN NOTIFICATIONS LADDER (0050 — 3A-713) ----------
        # قناة داخل البوابة (غياب + فاتورة) + سلم البدائل بسجل تسليم لكل
        # محاولة + عزل الأولياء: وليّ لا يرى إشعارات طالب غير مرتبط به.
        print("GUARDIAN NOTIFICATIONS LADDER (0050):")
        raw_a = "authz0050-a-" + secrets.token_urlsafe(24)
        raw_b = "authz0050-b-" + secrets.token_urlsafe(24)
        hash_a50 = hashlib.sha256(raw_a.encode()).hexdigest()
        hash_b50 = hashlib.sha256(raw_b.encode()).hexdigest()
        pre50 = sql(
            ref,
            "select (select count(*) from guardian_notifications) as gn, "
            "(select count(*) from guardian_notification_deliveries) as dl, "
            "(select count(*) from push_subscriptions) as ps, "
            "(select count(*) from push_delivery_log) as pl",
        )[0]
        sess_ids50 = []
        sub_id50 = None
        inv_id50 = None
        try:
            link50 = sql(
                ref,
                "select gs.guardian_id, gs.student_id from guardian_students gs "
                f"where gs.teacher_id = '{demo_teacher}' limit 1",
            )[0]
            g50 = link50["guardian_id"]
            stu50 = link50["student_id"]
            other_link50 = sql(
                ref,
                "select gs.guardian_id, gs.student_id from guardian_students gs "
                f"where gs.teacher_id = '{demo_teacher}' "
                f"and gs.guardian_id <> '{g50}' and gs.student_id <> '{stu50}' "
                "limit 1",
            )[0]
            unlinked50 = sql(
                ref,
                f"select id from students where teacher_id = '{demo_teacher}' "
                f"and id not in (select student_id from guardian_students "
                f"where guardian_id = '{g50}') limit 1",
            )[0]["id"]
            grp50 = sql(
                ref,
                f"select id from groups where teacher_id = '{demo_teacher}' "
                "limit 1",
            )[0]["id"]
            tok_a50 = sql(
                ref,
                "insert into guardian_access_tokens (teacher_id, guardian_id, "
                "student_id, token_hash, expires_at) values "
                f"('{demo_teacher}', '{g50}', '{stu50}', '{hash_a50}', "
                "now() + interval '30 days') returning id",
            )[0]["id"]
            sql(
                ref,
                "insert into guardian_access_tokens (teacher_id, guardian_id, "
                "student_id, token_hash, expires_at) values "
                f"('{demo_teacher}', '{other_link50['guardian_id']}', "
                f"'{other_link50['student_id']}', '{hash_b50}', "
                "now() + interval '30 days')",
            )

            def mk_session50(day):
                sid = sql(
                    ref,
                    "insert into sessions (teacher_id, group_id, session_date, "
                    "start_time, duration_minutes, kind, status) values "
                    f"('{demo_teacher}', '{grp50}', '{day}', '10:00', 60, "
                    "'regular', 'scheduled') returning id",
                )[0]["id"]
                sess_ids50.append(sid)
                return sid

            def mark_absent50(sid):
                sql(
                    ref,
                    "insert into attendance (teacher_id, session_id, "
                    "student_id, status, homework_done, starred) values "
                    f"('{demo_teacher}', '{sid}', '{stu50}', 'a', false, false)",
                )

            def notif50(kind, extra):
                return sql(
                    ref,
                    "select id from guardian_notifications where "
                    f"student_id = '{stu50}' and kind = '{kind}' {extra}",
                )

            def ladder50(nid):
                return sql(
                    ref,
                    "select channel, status from "
                    "guardian_notification_deliveries where "
                    f"notification_id = '{nid}'",
                )

            # غياب: إشعار واحد + ٣ صفوف سلم (بوابة مُسلّمة، Push متخطّى بلا
            # اشتراك، واتساب متخطّى — قناة المدرس غير مفعّلة في الديمو)
            s1 = mk_session50("2099-01-05")
            mark_absent50(s1)
            n_abs = notif50("absence", f"and session_id = '{s1}'")
            check("absence generates exactly one portal notification",
                  len(n_abs) == 1, f"got {n_abs}")
            lad = {r["channel"]: r["status"] for r in ladder50(n_abs[0]["id"])}
            check("ladder rows recorded for the absence notification",
                  lad.get("in_portal") == "delivered"
                  and lad.get("web_push") == "skipped"
                  and lad.get("whatsapp") == "skipped",
                  f"got {lad}")
            sql(ref, "update attendance set status = 'p' where "
                     f"session_id = '{s1}' and student_id = '{stu50}'")
            sql(ref, "update attendance set status = 'a' where "
                     f"session_id = '{s1}' and student_id = '{stu50}'")
            n_abs2 = notif50("absence", f"and session_id = '{s1}'")
            check("re-saving absence does not duplicate the notification",
                  len(n_abs2) == 1, f"got {n_abs2}")

            # فاتورة: إشعار واحد بنوع invoice_issued + سلم كامل
            inv_id50 = sql(
                ref,
                "insert into invoices (teacher_id, student_id, group_id, "
                "period_month) values "
                f"('{demo_teacher}', '{stu50}', '{grp50}', '2099-01-01') "
                "returning id",
            )[0]["id"]
            n_inv = notif50("invoice_issued", f"and invoice_id = '{inv_id50}'")
            check("invoice issue generates exactly one portal notification",
                  len(n_inv) == 1, f"got {n_inv}")
            lad_inv = ladder50(n_inv[0]["id"])
            check("ladder rows recorded for the invoice notification",
                  len(lad_inv) == 3, f"got {lad_inv}")

            # Push: باشتراك فعّال تصبح محاولة البوابة «attempted»
            sub_id50 = sql(
                ref,
                "insert into push_subscriptions (teacher_id, subscriber_kind, "
                "portal_token_id, guardian_id, student_id, endpoint, p256dh, "
                "auth) values "
                f"('{demo_teacher}', 'guardian', '{tok_a50}', '{g50}', "
                f"'{stu50}', 'https://push.example.test/authz-0050', "
                "'authz-fake-p256dh', 'authz-fake-auth') returning id",
            )[0]["id"]
            s2 = mk_session50("2099-01-06")
            mark_absent50(s2)
            n_abs3 = notif50("absence", f"and session_id = '{s2}'")
            lad3 = {r["channel"]: r["status"]
                    for r in ladder50(n_abs3[0]["id"])}
            check("with an active subscription the push rung is attempted",
                  lad3.get("web_push") == "attempted", f"got {lad3}")

            # RLS سجل التسليم: مالك فقط، ولا كتابة مباشرة لأحد
            s, b = rest(url, anon, "GET",
                        "/rest/v1/guardian_notification_deliveries?select=id")
            check("anon reads no delivery log rows (RLS owner-only)",
                  s == 200 and b == [], f"got {s} {str(b)[:80]}")
            s, b = rest(url, anon, "GET",
                        "/rest/v1/guardian_notification_deliveries?select=id"
                        f"&teacher_id=eq.{demo_teacher}", jwt=other_jwt)
            check("other teacher reads none of demo's delivery log",
                  s == 200 and b == [], f"got {s} {str(b)[:80]}")
            s, b = rest(url, anon, "GET",
                        "/rest/v1/guardian_notification_deliveries?select=id"
                        f"&teacher_id=eq.{demo_teacher}", jwt=asst_jwt)
            check("assistant member reads no delivery log (owner-only)",
                  s == 200 and b == [], f"got {s}")
            s, b = rest(url, anon, "GET",
                        "/rest/v1/guardian_notification_deliveries?select=id"
                        f"&teacher_id=eq.{demo_teacher}", jwt=demo_jwt)
            check("owner reads his delivery log",
                  s == 200 and isinstance(b, list) and len(b) >= 9,
                  f"got {s} {str(b)[:80]}")
            s, b = rest(url, anon, "POST",
                        "/rest/v1/guardian_notification_deliveries",
                        jwt=demo_jwt,
                        body={"notification_id": n_abs[0]["id"],
                              "teacher_id": demo_teacher,
                              "channel": "in_portal", "status": "delivered"})
            check("even the owner cannot insert delivery rows directly",
                  s >= 400, f"got {s} {str(b)[:120]}")

            # عزل البوابة: التوكن يرى طالبَه فقط
            s, b = rest(url, anon, "POST",
                        "/rest/v1/rpc/portal_list_guardian_notifications",
                        body={"p_token": raw_a, "p_student_id": stu50})
            ids_seen = [n["id"] for n in b.get("notifications", [])] \
                if isinstance(b, dict) else []
            inv_row = next((n for n in b.get("notifications", [])
                            if n.get("id") == n_inv[0]["id"]), {}) \
                if isinstance(b, dict) else {}
            check("guardian token lists his student's new notifications",
                  s == 200 and n_abs[0]["id"] in ids_seen
                  and n_inv[0]["id"] in ids_seen
                  and inv_row.get("invoice_period") == "2099-01",
                  f"got {s} {str(b)[:160]}")
            s, b = rest(url, anon, "POST",
                        "/rest/v1/rpc/portal_list_guardian_notifications",
                        body={"p_token": raw_a, "p_student_id": unlinked50})
            check("guardian token is rejected for an unlinked student",
                  s >= 400, f"got {s}")
            s, b = rest(url, anon, "POST",
                        "/rest/v1/rpc/portal_list_guardian_notifications",
                        body={"p_token": raw_b, "p_student_id": stu50})
            check("another guardian's token cannot list this student",
                  s >= 400, f"got {s}")
            s, b = rest(url, anon, "POST",
                        "/rest/v1/rpc/portal_list_guardian_notifications",
                        body={"p_token": "bogus-0050", "p_student_id": stu50})
            check("a bogus token lists nothing", s >= 400, f"got {s}")
            s, b = rest(url, anon, "POST",
                        "/rest/v1/rpc/portal_mark_notifications_read",
                        body={"p_token": raw_b, "p_student_id": stu50,
                              "p_ids": [n_abs[0]["id"]]})
            check("another guardian cannot mark this student's rows read",
                  s >= 400, f"got {s}")
            s, b = rest(url, anon, "POST",
                        "/rest/v1/rpc/portal_mark_notifications_read",
                        body={"p_token": raw_a, "p_student_id": stu50,
                              "p_ids": [n_abs[0]["id"]]})
            check("the guardian marks his own notification read",
                  s == 200, f"got {s} {str(b)[:120]}")
            after = sql(ref, "select read_at from guardian_notifications "
                             f"where id = '{n_abs[0]['id']}'")
            check("read state persisted on the notification row",
                  after and after[0]["read_at"] is not None, f"got {after}")
        finally:
            # مهلة قصيرة لاستقرار أي إرسال Push غير متزامن قبل التنظيف
            time.sleep(3)
            if sub_id50:
                sql(ref, "delete from push_delivery_log where "
                         f"subscription_id = '{sub_id50}'")
                sql(ref, "delete from push_subscriptions where "
                         f"id = '{sub_id50}'")
            if sess_ids50:
                sql(ref, "delete from guardian_notifications where "
                        "session_id in "
                        f"({','.join(repr(x) for x in sess_ids50)})")
            if inv_id50:
                sql(ref, "delete from guardian_notifications where "
                         f"invoice_id = '{inv_id50}'")
                sql(ref, f"delete from invoices where id = '{inv_id50}'")
            for sid in sess_ids50:
                sql(ref, "delete from attendance where "
                         f"session_id = '{sid}'")
                sql(ref, f"delete from sessions where id = '{sid}'")
            sql(ref, "delete from guardian_access_tokens where "
                    f"token_hash in ('{hash_a50}', '{hash_b50}')")
            post50 = sql(
                ref,
                "select (select count(*) from guardian_notifications) as gn, "
                "(select count(*) from guardian_notification_deliveries) as dl, "
                "(select count(*) from push_subscriptions) as ps, "
                "(select count(*) from push_delivery_log) as pl",
            )[0]
            check("0050 fixtures cleaned (counts restored)",
                  post50 == pre50, f"{pre50} -> {post50}")
        # ---------- CENTRE LEDGER (0051 — دفتر مشتريات/مبيعات السنتر) ----------
        # ⚠️ المهاجرة 0051 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود الجداول أولاً: إن
        # غابت يطبع تخطياً موثقاً (لا فشل — الغياب هو الحالة المتوقعة حتى
        # البوابة)، وبعد التطبيق يشتغل كاملاً تلقائياً في نفس التشغيلة.
        print("CENTRE LEDGER (0051):")
        ledger_probe = sql(ref, "select to_regclass('public.suppliers') as t")
        if not ledger_probe or not ledger_probe[0].get("t"):
            print("  SKIP 0051 live section — migration 0051 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate — docs/PHASE2-T10-FINANCE.md)")
        else:
            ledger_supplier = None
            ledger_purchase = None
            ledger_sale = None
            try:
                s, b = rest(url, anon, "GET", "/rest/v1/suppliers?select=id")
                check("anon reads no suppliers (no grant)",
                      s in (401, 403) or (s == 200 and b == []), f"got {s}")
                s, b = rest(url, anon, "GET", "/rest/v1/suppliers?select=id",
                            jwt=asst_jwt)
                check("assistant reads no suppliers (finance is owner-only)",
                      s == 200 and b == [], f"got {s} {str(b)[:80]}")
                s, b = rest(url, anon, "GET", "/rest/v1/purchases?select=id",
                            jwt=asst_jwt)
                check("assistant reads no purchases (finance is owner-only)",
                      s == 200 and b == [], f"got {s}")
                s, b = rest(url, anon, "GET", "/rest/v1/sales?select=id",
                            jwt=asst_jwt)
                check("assistant reads no sales (finance is owner-only)",
                      s == 200 and b == [], f"got {s}")
                s, b = rest(url, anon, "POST", "/rest/v1/suppliers",
                            jwt=demo_jwt,
                            body={"teacher_id": demo_teacher,
                                  "name": "authz supplier"})
                rows = b if isinstance(b, list) else []
                check("owner creates a supplier",
                      s in (200, 201) and len(rows) == 1, f"got {s} {str(b)[:120]}")
                ledger_supplier = rows[0]["id"] if rows else None
                s, b = rest(url, anon, "GET",
                            f"/rest/v1/suppliers?select=id&teacher_id=eq.{demo_teacher}",
                            jwt=other_jwt)
                check("other teacher reads none of demo's suppliers",
                      s == 200 and b == [], f"got {s}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/create_purchase",
                            jwt=asst_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_supplier_id": ledger_supplier,
                                  "p_purchase_date": "2026-11-01",
                                  "p_note": "authz",
                                  "p_lines": [{"description": "authz paper",
                                               "quantity": 10,
                                               "unit_price": 25}]})
                check("assistant cannot create a purchase (owner-only RPC)",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/create_purchase",
                            jwt=other_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_supplier_id": ledger_supplier,
                                  "p_purchase_date": "2026-11-01",
                                  "p_note": "authz",
                                  "p_lines": [{"description": "authz paper",
                                               "quantity": 10,
                                               "unit_price": 25}]})
                check("a stranger cannot create a purchase for demo's centre",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/create_purchase",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_supplier_id": ledger_supplier,
                                  "p_purchase_date": "2026-11-01",
                                  "p_note": "authz",
                                  "p_lines": [{"description": "authz paper",
                                               "quantity": 10,
                                               "unit_price": 25}]})
                check("owner creates a purchase via RPC (total computed server-side)",
                      s == 200 and isinstance(b, dict) and b.get("id")
                      and float(b.get("total") or 0) == 250.0,
                      f"got {s} {str(b)[:160]}")
                ledger_purchase = b.get("id") if isinstance(b, dict) else None
                s, b = rest(url, anon, "POST", "/rest/v1/purchase_payments",
                            jwt=demo_jwt,
                            body={"teacher_id": demo_teacher,
                                  "purchase_id": ledger_purchase,
                                  "amount": 100, "method": "cash",
                                  "paid_on": "2026-11-02"})
                prow = b if isinstance(b, list) else []
                check("owner records a purchase payment (ledger insert)",
                      s in (200, 201) and len(prow) == 1, f"got {s} {str(b)[:120]}")
                ledger_payment = prow[0]["id"] if prow else None
                if ledger_payment:
                    s, b = rest(url, anon, "PATCH",
                                f"/rest/v1/purchase_payments?id=eq.{ledger_payment}",
                            jwt=demo_jwt,
                                body={"amount": 999})
                    amt = sql(ref, "select amount from purchase_payments "
                                   f"where id = '{ledger_payment}'")
                    check("purchase_payments are immutable — no update path (RLS)",
                          amt and float(amt[0]["amount"]) == 100.0,
                          f"got {amt}")
                    s, b = rest(url, anon, "DELETE",
                                f"/rest/v1/purchase_payments?id=eq.{ledger_payment}",
                            jwt=demo_jwt)
                    left = sql(ref, "select count(*) as c from purchase_payments "
                                    f"where id = '{ledger_payment}'")
                    check("purchase_payments cannot be deleted (ledger — corrections "
                          "are negative entries only)",
                          left and int(left[0]["c"]) == 1, f"got {left}")
                s, b = rest(url, anon, "GET",
                            "/rest/v1/purchase_balances?select=purchase_id,remaining"
                            f"&purchase_id=eq.{ledger_purchase}",
                            jwt=demo_jwt)
                check("owner reads purchase_balances (paid 100 of 250 → 150)",
                      s == 200 and isinstance(b, list) and len(b) == 1
                      and float(b[0]["remaining"]) == 150.0,
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/create_sale",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_student_id": demo_student,
                                  "p_buyer_name": None,
                                  "p_sale_date": "2026-11-03",
                                  "p_amount_paid": 40,
                                  "p_note": "authz",
                                  "p_lines": [{"description": "authz book",
                                               "quantity": 2,
                                               "unit_price": 30}]})
                check("owner creates a sale via RPC (paid ≤ total enforced)",
                      s == 200 and isinstance(b, dict) and b.get("id")
                      and float(b.get("remaining") or 0) == 20.0,
                      f"got {s} {str(b)[:160]}")
                ledger_sale = b.get("id") if isinstance(b, dict) else None
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/create_sale",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_student_id": demo_student,
                                  "p_buyer_name": None,
                                  "p_sale_date": "2026-11-03",
                                  "p_amount_paid": 999,
                                  "p_note": "authz overpay",
                                  "p_lines": [{"description": "authz book",
                                               "quantity": 1,
                                               "unit_price": 30}]})
                check("sale with amount_paid above the total is rejected",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "GET",
                            "/rest/v1/supplier_payables?select=supplier_id,remaining"
                            f"&supplier_id=eq.{ledger_supplier}",
                            jwt=demo_jwt)
                check("owner reads supplier_payables (remaining 150)",
                      s == 200 and isinstance(b, list) and len(b) == 1
                      and float(b[0]["remaining"]) == 150.0,
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "GET",
                            "/rest/v1/monthly_centre_finance?select=month"
                            f"&teacher_id=eq.{demo_teacher}",
                            jwt=other_jwt)
                check("other teacher reads none of demo's monthly centre finance",
                      s == 200 and b == [], f"got {s}")
            finally:
                sql(ref, "delete from sale_lines "
                         f"where teacher_id = '{demo_teacher}'")
                sql(ref, "delete from sales "
                         f"where teacher_id = '{demo_teacher}'")
                sql(ref, "delete from purchase_payments "
                         f"where teacher_id = '{demo_teacher}'")
                sql(ref, "delete from purchase_lines "
                         f"where teacher_id = '{demo_teacher}'")
                sql(ref, "delete from purchases "
                         f"where teacher_id = '{demo_teacher}'")
                sql(ref, "delete from suppliers "
                         f"where teacher_id = '{demo_teacher}'")
                left = sql(ref, "select "
                                "(select count(*) from suppliers "
                                f"where teacher_id = '{demo_teacher}') as s, "
                                "(select count(*) from purchases "
                                f"where teacher_id = '{demo_teacher}') as p, "
                                "(select count(*) from sales "
                                f"where teacher_id = '{demo_teacher}') as sl")
                check("0051 fixtures cleaned",
                      left and int(left[0]["s"]) == 0 and int(left[0]["p"]) == 0
                      and int(left[0]["sl"]) == 0, f"got {left}")

        # ---------- TEACHER FEEDBACK (0052 — قناة ملاحظات المدرس) ----------
        # ⚠️ المهاجرة 0052 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود الجدول أولاً: إن
        # غاب يطبع تخطياً موثقاً (لا فشل — الغياب هو الحالة المتوقعة حتى
        # البوابة)، وبعد التطبيق يشتغل كاملاً تلقائياً في نفس التشغيلة.
        print("TEACHER FEEDBACK (0052):")
        fb_probe = sql(ref, "select to_regclass('public.teacher_feedback') as t")
        if not fb_probe or not fb_probe[0].get("t"):
            print("  SKIP 0052 live section — migration 0052 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate — docs/PHASE2-T11-FIRST-RUN.md)")
        else:
            try:
                s, b = rest(url, anon, "GET", "/rest/v1/teacher_feedback?select=id")
                check("anon reads no teacher feedback (no grant)",
                      s in (401, 403) or (s == 200 and b == []), f"got {s}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/submit_teacher_feedback",
                            jwt=asst_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_kind": "suggestion",
                                  "p_body": "authz feedback from assistant"})
                check("active assistant member submits feedback via RPC",
                      s == 200 and isinstance(b, dict) and b.get("id"),
                      f"got {s} {str(b)[:120]}")
                fb_id = b.get("id") if isinstance(b, dict) else None
                s, b = rest(url, anon, "GET", "/rest/v1/teacher_feedback?select=id",
                            jwt=asst_jwt)
                check("assistant reads no feedback list (owner-only RLS)",
                      s == 200 and b == [], f"got {s} {str(b)[:80]}")
                s, b = rest(url, anon, "GET",
                            "/rest/v1/teacher_feedback?select=id,status",
                            jwt=demo_jwt)
                rows = b if isinstance(b, list) else []
                check("owner reads his centre's feedback",
                      s == 200 and len(rows) == 1 and rows[0].get("status") == "new",
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "GET", "/rest/v1/teacher_feedback?select=id",
                            jwt=other_jwt)
                check("other teacher reads none of demo's feedback",
                      s == 200 and b == [], f"got {s}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/submit_teacher_feedback",
                            jwt=other_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_kind": "problem",
                                  "p_body": "authz stranger feedback"})
                check("a stranger cannot submit feedback for demo's centre",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/submit_teacher_feedback",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_kind": "bogus",
                                  "p_body": "authz invalid kind"})
                check("invalid feedback kind is rejected by the RPC",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/teacher_feedback",
                            jwt=demo_jwt,
                            body={"teacher_id": demo_teacher,
                                  "author_user_id": demo_uid,
                                  "kind": "praise",
                                  "body": "authz direct insert attempt"})
                check("even the owner cannot insert feedback directly (RPC only)",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "PATCH",
                            f"/rest/v1/teacher_feedback?id=eq.{fb_id}",
                            jwt=demo_jwt, body={"status": "read"})
                st = sql(ref, "select status from teacher_feedback "
                              f"where id = '{fb_id}'")
                check("owner marks feedback read (status persisted)",
                      s in (200, 204) and st and st[0]["status"] == "read",
                      f"got {s} {st}")
                s, b = rest(url, anon, "GET",
                            "/rest/v1/teacher_feedback?select=id&status=eq.new",
                            jwt=demo_jwt)
                check("unread count query returns zero after marking read",
                      s == 200 and b == [], f"got {s} {str(b)[:80]}")
            finally:
                sql(ref, "delete from teacher_feedback "
                         f"where teacher_id = '{demo_teacher}'")
                left = sql(ref, "select count(*) as c from teacher_feedback "
                                f"where teacher_id = '{demo_teacher}'")
                check("0052 fixtures cleaned",
                      left and int(left[0]["c"]) == 0, f"got {left}")

        # ---------- ERROR REPORTS (0053 — سجل أخطاء الإنتاج الداخلي) ----------
        # ⚠️ المهاجرة 0053 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود الجدول أولاً: إن
        # غاب يطبع تخطياً موثقاً (لا فشل)، وبعد التطبيق يشتغل كاملاً.
        print("ERROR REPORTS (0053):")
        er_probe = sql(ref, "select to_regclass('public.error_reports') as t")
        if not er_probe or not er_probe[0].get("t"):
            print("  SKIP 0053 live section — migration 0053 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate — docs/PHASE2-T11-FIRST-RUN.md)")
        else:
            try:
                # الأساس قبل أي فعل (قرار #266 (ب)): تقارير سابقة الوجود
                # لمدرّس الديمو تُعدّ ولا تُحذف — الفحص على الدلتا لا على
                # العدّ المطلق.
                er_base = sql(ref, "select count(*) as n from error_reports "
                                   f"where teacher_id = '{demo_teacher}'")
                er_base_n = int(er_base[0]["n"]) if er_base else 0
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/report_client_error",
                            body={"p_teacher_id": None,
                                  "p_kind": "unhandled",
                                  "p_message": "authz anon pre-login error",
                                  "p_stack": None, "p_route": "/login",
                                  "p_app_version": "1.0.0"})
                check("anonymous pre-login error intake works (no context)",
                      s == 200 and isinstance(b, dict) and b.get("id"),
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/report_client_error",
                            body={"p_teacher_id": demo_teacher,
                                  "p_kind": "unhandled",
                                  "p_message": "authz anon with foreign context",
                                  "p_stack": None, "p_route": "/login",
                                  "p_app_version": "1.0.0"})
                check("anonymous report cannot claim a teacher context",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/report_client_error",
                            jwt=other_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_kind": "render",
                                  "p_message": "authz stranger context error",
                                  "p_stack": None, "p_route": "/",
                                  "p_app_version": "1.0.0"})
                check("a stranger cannot report under demo's teacher context",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/report_client_error",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_kind": "bogus",
                                  "p_message": "authz invalid kind",
                                  "p_stack": None, "p_route": "/",
                                  "p_app_version": "1.0.0"})
                check("invalid error kind is rejected by the intake RPC",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/report_client_error",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_kind": "render",
                                  "p_message": "authz owner error " + "x" * 3000,
                                  "p_stack": "authz stack", "p_route": "/money",
                                  "p_app_version": "1.0.0"})
                check("owner reports an error under his own context",
                      s == 200 and isinstance(b, dict) and b.get("id"),
                      f"got {s} {str(b)[:120]}")
                er_len = sql(ref, "select char_length(message) as n "
                                  "from error_reports "
                                  "where message like 'authz owner error%'")
                check("server truncates stored message to 2000 chars",
                      er_len and int(er_len[0]["n"]) == 2000, f"got {er_len}")
                s, b = rest(url, anon, "GET", "/rest/v1/error_reports?select=id",
                            jwt=demo_jwt)
                rows = b if isinstance(b, list) else []
                check("owner reads exactly his own context's reports",
                      s == 200 and len(rows) == er_base_n + 1,
                      f"got {s} {str(b)[:120]} (baseline {er_base_n})")
                s, b = rest(url, anon, "GET", "/rest/v1/error_reports?select=id",
                            jwt=asst_jwt)
                check("assistant reads no error reports (owner-only RLS)",
                      s == 200 and b == [], f"got {s} {str(b)[:80]}")
                s, b = rest(url, anon, "GET", "/rest/v1/error_reports?select=id")
                check("anon reads no error reports (no grant)",
                      s in (401, 403) or (s == 200 and b == []), f"got {s}")
                s, b = rest(url, anon, "POST", "/rest/v1/error_reports",
                            jwt=demo_jwt,
                            body={"teacher_id": demo_teacher,
                                  "kind": "render",
                                  "message": "authz direct insert attempt"})
                check("even the owner cannot insert error rows directly (RPC only)",
                      s >= 400, f"got {s} {str(b)[:120]}")
            finally:
                sql(ref, "delete from error_reports "
                         "where message like 'authz %'")
                left = sql(ref, "select count(*) as c from error_reports "
                                "where message like 'authz %'")
                check("0053 fixtures cleaned",
                      left and int(left[0]["c"]) == 0, f"got {left}")

        # ---------- PLATFORM ADMIN (0055 — أساس أدمن المنصة، T17) ----------
        # ⚠️ المهاجرة 0055 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود الجدول أولاً: إن
        # غاب يطبع تخطياً موثقاً (لا فشل — الغياب هو الحالة المتوقعة حتى
        # البوابة)، وبعد التطبيق يشتغل كاملاً تلقائياً في نفس التشغيلة.
        # الغرض: فصل نوعي المستخدمين في الاتجاهين — الأدمن يرى تجميعات
        # المنصة فقط ولا يلمس صفوف مدرس تشغيلية، والمدرس لا يلمس أي سطح
        # منصة (فحص/نظرة عامة/سجل تدقيق/قائمة أدمن).
        print("PLATFORM ADMIN (0055):")
        pa_probe = sql(ref, "select to_regclass('public.platform_admins') as t")
        if not pa_probe or not pa_probe[0].get("t"):
            print("  SKIP 0055 live section — migration 0055 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate — docs/PLATFORM-ADMIN-FOUNDATION.md)")
        else:
            pw_admin = secrets.token_urlsafe(18)
            admin_uid = create_user_sql(
                ref, "authz-admin@teacher-app.test", pw_admin)
            try:
                admin_jwt, _ = sign_in(
                    url, anon, "authz-admin@teacher-app.test", pw_admin)
                sql(ref, "insert into platform_admins (user_id, note) values "
                         f"('{admin_uid}', 'authz fixture')")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/my_platform_admin",
                            jwt=admin_jwt, body={})
                check("platform admin passes my_platform_admin",
                      s == 200 and b is True, f"got {s} {str(b)[:80]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/my_platform_admin",
                            jwt=demo_jwt, body={})
                check("a teacher is NOT a platform admin",
                      s == 200 and b is False, f"got {s} {str(b)[:80]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/my_platform_admin",
                            body={})
                check("anon cannot call my_platform_admin (no grant)",
                      s in (401, 403, 404), f"got {s}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/platform_overview",
                            jwt=demo_jwt, body={})
                check("a teacher cannot call platform_overview",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/platform_overview",
                            jwt=admin_jwt, body={})
                totals = sql(ref, "select count(*) as c from teachers")
                check("admin overview returns aggregate counts only",
                      s == 200 and isinstance(b, dict)
                      and int(b.get("teachers_total", -1))
                      == int(totals[0]["c"]),
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "GET", "/rest/v1/students?select=id",
                            jwt=admin_jwt)
                check("admin reads NO teacher operational rows (students)",
                      s == 200 and b == [], f"got {s} {str(b)[:80]}")
                s, b = rest(url, anon, "GET", "/rest/v1/teachers?select=id",
                            jwt=admin_jwt)
                check("admin reads NO teacher rows via normal policies",
                      s == 200 and b == [], f"got {s} {str(b)[:80]}")
                s, b = rest(url, anon, "GET", "/rest/v1/platform_admins?select=user_id",
                            jwt=demo_jwt)
                check("a teacher cannot read the platform_admins list",
                      s in (401, 403, 404) or (s == 200 and b == []),
                      f"got {s} {str(b)[:80]}")
                s, b = rest(url, anon, "POST", "/rest/v1/platform_audit_log",
                            jwt=admin_jwt,
                            body={"admin_user_id": admin_uid,
                                  "action": "authz_probe",
                                  "details": {}})
                check("admin writes an audit row under his own id",
                      s in (201, 204), f"got {s} {str(b)[:120]}")
                # عزل التجهيزة (قرار #266 (ب)): قراءة سجل التدقيق تُصفّى
                # بأدمن المقطع نفسه — صفوف سابقة الوجود (تجاوزات /
                # إلغاءات) لا تُحذف ولا تُعدّ على المقطع.
                s, b = rest(url, anon, "GET",
                            "/rest/v1/platform_audit_log?select=id,action"
                            f"&admin_user_id=eq.{admin_uid}",
                            jwt=admin_jwt)
                rows = b if isinstance(b, list) else []
                check("admin reads the platform audit log",
                      s == 200 and len(rows) == 1
                      and rows[0].get("action") == "authz_probe",
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "GET",
                            "/rest/v1/platform_audit_log?select=id",
                            jwt=demo_jwt)
                check("a teacher reads no platform audit rows",
                      s == 200 and b == [], f"got {s} {str(b)[:80]}")
                s, b = rest(url, anon, "POST", "/rest/v1/platform_audit_log",
                            jwt=demo_jwt,
                            body={"admin_user_id": admin_uid,
                                  "action": "authz_spoof",
                                  "details": {}})
                check("a teacher cannot spoof an audit row as the admin",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "PATCH",
                            "/rest/v1/platform_audit_log?action=eq.authz_probe",
                            jwt=admin_jwt, body={"action": "authz_tampered"})
                after = sql(ref, "select action from platform_audit_log "
                                 f"where admin_user_id = '{admin_uid}'")
                check("audit log is append-only (admin PATCH changes nothing)",
                      len(after) == 1 and after[0]["action"] == "authz_probe",
                      f"got {s} {after}")
            finally:
                sql(ref, "delete from platform_audit_log "
                         f"where admin_user_id = '{admin_uid}'")
                sql(ref, "delete from auth.users "
                         f"where id = '{admin_uid}'")
                left = sql(ref, "select "
                                "(select count(*) from platform_admins "
                                f"where user_id = '{admin_uid}') as pa, "
                                "(select count(*) from platform_audit_log "
                                f"where admin_user_id = '{admin_uid}') as al")
                check("0055 fixtures cleaned",
                      left and int(left[0]["pa"]) == 0
                      and int(left[0]["al"]) == 0, f"got {left}")

        # ---------- REGISTRATION LOCK + ALLOWLIST (0057 — T17 الخطوة 2) ----------
        # ⚠️ المهاجرة 0057 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود الجدول أولاً: إن
        # غاب يطبع تخطياً موثقاً (لا فشل — الغياب هو الحالة المتوقعة حتى
        # البوابة)، وبعد التطبيق يشتغل كاملاً تلقائياً في نفس التشغيلة.
        # الغرض: البوابة قبل التسجيل (can_self_register — بلا جلسة) +
        # نقطة الإنفاذ الحقيقية (create_teacher_profile_for_self ببريد
        # JWT نفسه) — المرفوض لا يتحول لملف مدرس، والمسموح يولد غير
        # مفعّل حتى يفعّله الأدمن. ملحوظة: القفل يُختبر هنا بإغلاقه
        # مؤقتاً ثم إرجاعه مفتوحاً في الـ finally — أي فشل وسط القسم
        # يترك التسجيل مقفولاً، لذلك الإرجاع في finally لا في نهاية
        # المسار العادي.
        print("REGISTRATION LOCK + ALLOWLIST (0057):")
        al_probe = sql(ref, "select to_regclass('public.teacher_allowlist') as t")
        if not al_probe or not al_probe[0].get("t"):
            print("  SKIP 0057 live section — migration 0057 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate — docs/PLATFORM-ADMIN-ALLOWLIST.md)")
        else:
            pw_allowed = secrets.token_urlsafe(18)
            pw_blocked = secrets.token_urlsafe(18)
            allowed_uid = create_user_sql(
                ref, "authz-allowed@teacher-app.test", pw_allowed)
            blocked_uid = create_user_sql(
                ref, "authz-blocked@teacher-app.test", pw_blocked)
            try:
                sql(ref, "insert into teacher_allowlist (email, note) values "
                         "('authz-allowed@teacher-app.test', 'authz fixture')")
                sql(ref, "update platform_settings set value = 'false'::jsonb "
                         "where key = 'registration_open'")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/can_self_register",
                            body={"p_email": "authz-allowed@teacher-app.test",
                                  "p_phone": None})
                check("allowlisted email passes the gate while locked",
                      s == 200 and b is True, f"got {s} {str(b)[:80]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/can_self_register",
                            body={"p_email": "authz-blocked@teacher-app.test",
                                  "p_phone": None})
                check("non-allowlisted email is refused while locked",
                      s == 200 and b is False, f"got {s} {str(b)[:80]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/can_self_register",
                            body={"p_email": "AUTHZ-ALLOWED@teacher-app.test",
                                  "p_phone": None})
                check("allowlist email match is case-insensitive",
                      s == 200 and b is True, f"got {s} {str(b)[:80]}")
                blocked_jwt, _ = sign_in(
                    url, anon, "authz-blocked@teacher-app.test", pw_blocked)
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/create_teacher_profile_for_self",
                            jwt=blocked_jwt,
                            body={"p_display_name": "مرفوض",
                                  "p_phone": None})
                check("blocked user cannot create a teacher profile",
                      s >= 400, f"got {s} {str(b)[:120]}")
                allowed_jwt, _ = sign_in(
                    url, anon, "authz-allowed@teacher-app.test", pw_allowed)
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/create_teacher_profile_for_self",
                            jwt=allowed_jwt,
                            body={"p_display_name": "مسموح",
                                  "p_phone": None})
                check("allowlisted user creates a profile",
                      s == 200 and isinstance(b, dict)
                      and b.get("id") == allowed_uid,
                      f"got {s} {str(b)[:120]}")
                row = sql(ref, "select account_activated from teachers "
                               f"where id = '{allowed_uid}'")
                check("new self-registered profile starts non-activated",
                      row and row[0]["account_activated"] is False,
                      f"got {row}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/create_teacher_profile_for_self",
                            jwt=allowed_jwt,
                            body={"p_display_name": "مسموح",
                                  "p_phone": None})
                check("profile creation is idempotent (existing row returned)",
                      s == 200 and isinstance(b, dict)
                      and b.get("id") == allowed_uid,
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "GET",
                            "/rest/v1/teacher_allowlist?select=id",
                            jwt=demo_jwt)
                check("a teacher cannot read the allowlist",
                      s in (401, 403, 404) or (s == 200 and b == []),
                      f"got {s} {str(b)[:80]}")
                # بلا سياسة UPDATE يرجع PostgREST ‏204 بلا أي صف معدَّل —
                # الحكم هنا من القاعدة نفسها (القيمة ما زالت false)، لا
                # من كود الحالة (نفس نمط فحص append-only في قسم 0055).
                s, b = rest(url, anon, "PATCH",
                            "/rest/v1/platform_settings?key=eq.registration_open",
                            jwt=demo_jwt, body={"value": True})
                val = sql(ref, "select value from platform_settings "
                               "where key = 'registration_open'")
                check("a teacher cannot flip the registration lock",
                      val and val[0]["value"] is False,
                      f"got {s} {val}")
            finally:
                sql(ref, "update platform_settings set value = 'true'::jsonb "
                         "where key = 'registration_open'")
                sql(ref, "delete from teacher_allowlist "
                         "where email = 'authz-allowed@teacher-app.test'")
                sql(ref, "delete from auth.users "
                         f"where id in ('{allowed_uid}', '{blocked_uid}')")
                left = sql(ref, "select "
                                "(select count(*) from teacher_allowlist "
                                "where email = 'authz-allowed@teacher-app.test') as al, "
                                "(select count(*) from teachers "
                                f"where id in ('{allowed_uid}', '{blocked_uid}')) as t, "
                                "(select value from platform_settings "
                                "where key = 'registration_open') as open")
                check("0057 fixtures cleaned + registration reopened",
                      left and int(left[0]["al"]) == 0
                      and int(left[0]["t"]) == 0
                      and left[0]["open"] is True, f"got {left}")

        # ---------- PLANS + SUBSCRIPTIONS (0058 — T19 الخطوة 3) ----------
        # ⚠️ المهاجرة 0058 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود الجدول أولاً: إن
        # غاب يطبع تخطياً موثقاً (لا فشل — الغياب هو الحالة المتوقعة حتى
        # البوابة)، وبعد التطبيق يشتغل كاملاً تلقائياً في نفس التشغيلة.
        # الغرض: الباقات كبيانات بلا أسعار (م1 للمالك) + ربط كل حساب
        # بباقة — المالك يرى اشتراكه هو فقط عبر my_subscription، ومدرس
        # آخر لا يرى اشتراكه ولا يغيّره، والزائر لا يرى شيئاً؛ والأدمن
        # يقرأ عبر RPC الحارس. ملحوظة: فحص باقة الديمو نفسها بلا
        # كتابة (التعبئة الرجعية ربطته بالتجريبي؛ والديمو بقى Pro
        # بأمر مالك 2026-12-01 16:22 فالتوقع هنا pro/1000)؛ لا
        # تُغيَّر باقة أي حساب حي في هذا القسم — التغيير فعل أدمن
        # لاحق (الخطوة 4).
        print("PLANS + SUBSCRIPTIONS (0058):")
        pl_probe = sql(ref, "select to_regclass('public.plans') as t")
        if not pl_probe or not pl_probe[0].get("t"):
            print("  SKIP 0058 live section — migration 0058 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate — docs/PLATFORM-ADMIN-PLANS.md)")
        else:
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/my_subscription",
                        jwt=demo_jwt, body={"p_teacher_id": demo_teacher})
            check("owner reads his own subscription via my_subscription",
                  s == 200 and isinstance(b, dict)
                  and b.get("plan_slug") == "pro"
                  and isinstance(b.get("limits"), dict),
                  f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/plan_limits",
                        jwt=demo_jwt, body={"p_teacher_id": demo_teacher})
            check("owner reads his plan limits via plan_limits",
                  s == 200 and isinstance(b, dict)
                  and int(b.get("max_students", -1)) == 1000,
                  f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/my_subscription",
                        jwt=other_jwt, body={"p_teacher_id": demo_teacher})
            check("another teacher cannot read this subscription",
                  s >= 400, f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/my_subscription",
                        body={"p_teacher_id": demo_teacher})
            check("anon cannot call my_subscription (no grant)",
                  s in (401, 403, 404), f"got {s}")
            s, b = rest(url, anon, "GET",
                        "/rest/v1/subscriptions?select=teacher_id,plan_slug",
                        jwt=other_jwt)
            check("another teacher reads no subscription rows",
                  s == 200 and b == [], f"got {s} {str(b)[:80]}")
            s, b = rest(url, anon, "GET", "/rest/v1/plans?select=slug",
                        jwt=demo_jwt)
            check("a teacher cannot read the plans table directly",
                  s in (401, 403, 404) or (s == 200 and b == []),
                  f"got {s} {str(b)[:80]}")
            s, b = rest(url, anon, "PATCH",
                        "/rest/v1/subscriptions?teacher_id=eq." + demo_teacher,
                        jwt=demo_jwt, body={"plan_slug": "basic"})
            row = sql(ref, "select plan_slug from subscriptions "
                           f"where teacher_id = '{demo_teacher}'")
            # المحاولة تستهدف باقة مختلفة (basic) عن الحالية (pro)
            # عشان التأكيد يبقى ذا معنى: لو حاولت pro وهي pro أصلاً
            # كان التأكيد هيعدّي حتى لو الـPATCH اتنفذت.
            check("owner cannot change his own plan (no client UPDATE)",
                  row and row[0]["plan_slug"] == "pro",
                  f"got {s} {row}")
            s, b = rest(url, anon, "POST", "/rest/v1/rpc/plan_limits",
                        jwt=other_jwt, body={"p_teacher_id": demo_teacher})
            check("another teacher cannot read this plan limits",
                  s >= 400, f"got {s} {str(b)[:120]}")

        # ---------- ACCOUNT OVERRIDES (0059 — T18 الخطوة 4) ----------
        # ⚠️ المهاجرة 0059 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود الجدول أولاً: إن
        # غاب يطبع تخطياً موثقاً (لا فشل — الغياب هو الحالة المتوقعة حتى
        # البوابة)، وبعد التطبيق يشتغل كاملاً تلقائياً في نفس التشغيلة.
        # الغرض: التجاوز يفوز على الباقة وينتهي في ميعاده — والمدرس لا
        # يرى تجاوزاته إطلاقاً (لا قراءة جدول ولا RPC كتابة)، ويرى
        # الأثر فقط عبر effective_entitlements(). كل تجاوز يُنشأ هنا
        # يُلغى وينظَّف في finally؛ باقة الديمو نفسها لا تتغير إطلاقاً.
        print("ACCOUNT OVERRIDES (0059):")
        ov_probe = sql(ref, "select to_regclass('public.account_overrides') as t")
        if not ov_probe or not ov_probe[0].get("t"):
            print("  SKIP 0059 live section — migration 0059 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate — docs/PLATFORM-ADMIN-OVERRIDES.md)")
        else:
            pw_ov_admin = secrets.token_urlsafe(18)
            ov_admin_uid = create_user_sql(
                ref, "authz-ov-admin@teacher-app.test", pw_ov_admin)
            try:
                # الأساس قبل أي فعل (قرار #266 (ب)): تجاوزات نشطة
                # سابقة الوجود تُعدّ ولا تُحذف — فحص «الجدول فارغ»
                # على الدلتا لا على العدّ المطلق.
                ov_base = sql(ref, "select count(*) as n "
                                   "from account_overrides "
                                   "where expires_at is null "
                                   "or expires_at > now()")
                ov_base_n = int(ov_base[0]["n"]) if ov_base else 0
                ov_admin_jwt, _ = sign_in(
                    url, anon, "authz-ov-admin@teacher-app.test", pw_ov_admin)
                sql(ref, "insert into platform_admins (user_id, note) values "
                         f"('{ov_admin_uid}', 'authz overrides fixture')")
                s, b = rest(url, anon, "GET",
                            "/rest/v1/account_overrides?select=id",
                            jwt=demo_jwt)
                check("a teacher reads NO override rows directly",
                      s == 200 and b == [], f"got {s} {str(b)[:80]}")
                # «فارغ» هنا = لا تجاوزات نشطة: الإلغاء في 0059 يكون
                # بضبط expires_at (الصف يبقى سجلاً تاريخياً بالتصميم)،
                # فأي تشغيلة سابقة تترك صفوفاً منتهية تكسر فحص فراغ
                # الجدول الخام — نحوّل الفحص للنشط فقط بنفس محمول
                # عدّ التنظيف في قسم 0062.
                s, b = rest(url, anon, "GET",
                            "/rest/v1/account_overrides?select=id"
                            "&or=(expires_at.is.null,expires_at.gt.now())",
                            jwt=ov_admin_jwt)
                # «فارغ» هنا = لا تجاوزات نشطة جديدة: تجاوز سابقة
                # الوجود (قرار #266 (ب) — مثالها 2f6cf1c9 في تشغيلة
                # 2026-11-30) يُعدّ في الأساس ولا يُحذف؛ الفحص على
                # أن القراءة لم تُضِف صفاً نشطاً بعد.
                rows = b if isinstance(b, list) else []
                check("admin reads the overrides table (baseline only)",
                      s == 200 and len(rows) == ov_base_n,
                      f"got {s} {str(b)[:120]} (baseline {ov_base_n})")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/set_account_override",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_kind": "limit",
                                  "p_key": "max_students",
                                  "p_value": 999,
                                  "p_reason": "authz spoof"})
                check("a teacher cannot set an override",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/set_account_override",
                            jwt=ov_admin_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_kind": "limit",
                                  "p_key": "max_students",
                                  "p_value": 200,
                                  "p_reason": "authz fixture"})
                ov_id = b if isinstance(b, str) and b else None
                check("admin sets a limit override",
                      s == 200 and ov_id, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/effective_entitlements",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher})
                check("override wins over the plan in effective_entitlements",
                      s == 200 and isinstance(b, dict)
                      and int(b.get("limits", {}).get("max_students", -1)) == 200
                      and "limit:max_students" in (b.get("overrides_applied") or []),
                      f"got {s} {str(b)[:160]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/effective_entitlements",
                            jwt=other_jwt,
                            body={"p_teacher_id": demo_teacher})
                check("another teacher cannot read these entitlements",
                      s >= 400, f"got {s} {str(b)[:120]}")
                # الأساس قبل الرفض (قرار #266 (ب)): تجاوز خاصية
                # سابقة الوجود لنفس المفتاح لا يُحذف — الفحص على أن
                # الرفض لم يزد صفاً (دلتا على المفتاح نفسه).
                feat_base = sql(ref, "select count(*) as n "
                                     "from account_overrides "
                                     f"where teacher_id = '{demo_teacher}' "
                                     "and kind = 'feature' "
                                     "and key = 'whatsapp_auto'")
                feat_base_n = int(feat_base[0]["n"]) if feat_base else 0
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/set_account_override",
                            jwt=ov_admin_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_kind": "feature",
                                  "p_key": "whatsapp_auto",
                                  "p_value": "yes",
                                  "p_reason": "authz bad value"})
                check("feature override with a non-boolean value is rejected",
                      s >= 400, f"got {s} {str(b)[:120]}")
                feat_after = sql(ref, "select count(*) as n "
                                      "from account_overrides "
                                      f"where teacher_id = '{demo_teacher}' "
                                      "and kind = 'feature' "
                                      "and key = 'whatsapp_auto'")
                check("rejected override left no feature row",
                      feat_after
                      and int(feat_after[0]["n"]) == feat_base_n,
                      f"got {feat_after} (baseline {feat_base_n})")
                if ov_id:
                    s, b = rest(url, anon, "POST",
                                "/rest/v1/rpc/revoke_account_override",
                                jwt=ov_admin_jwt,
                                body={"p_override_id": ov_id})
                    check("admin revokes the override",
                          s == 200 and b == ov_id,
                          f"got {s} {str(b)[:120]}")
                    s, b = rest(url, anon, "POST",
                                "/rest/v1/rpc/effective_entitlements",
                                jwt=demo_jwt,
                                body={"p_teacher_id": demo_teacher})
                    check("after revoke the plan limit returns (pro 1000)",
                          s == 200 and isinstance(b, dict)
                          and int(b.get("limits", {}).get("max_students", -1)) == 1000
                          and "limit:max_students"
                          not in (b.get("overrides_applied") or []),
                          f"got {s} {str(b)[:160]}")
                # صفوف التدقيق تُنسب لأدمن المقطع (قرار #266 (ب)):
                # الدالة تسجّل admin_user_id = المنادي — فالفحص
                # والحذف بأدمن المقطع لا يمسان صفوفاً سابقة الوجود.
                audit = sql(ref, "select action, count(*) as c "
                                 "from platform_audit_log "
                                 f"where admin_user_id = '{ov_admin_uid}' "
                                 "and action in ('override_set', 'override_revoked') "
                                 "group by action order by action")
                acts = {r["action"]: int(r["c"]) for r in audit}
                check("set + revoke both left audit rows",
                      acts.get("override_set", 0) >= 1
                      and acts.get("override_revoked", 0) >= 1,
                      f"got {acts}")
            finally:
                # الحذف بعلامة المقطع فقط (قرار #266 (ب)): صفوف
                # التجاوزات بالسبب «authz fixture» وصفوف التدقيق
                # بأدمن المقطع — أي تجاوز / سجل تدقيق سابقة الوجود
                # (مثالها 2f6cf1c9 + 8a2dcec2، محذوفان في تشغيلة
                # 2026-11-30 بالحذف الواسع السابق) لا يُمسّ أبداً.
                sql(ref, "delete from account_overrides "
                         f"where teacher_id = '{demo_teacher}' "
                         "and reason = 'authz fixture'")
                sql(ref, "delete from platform_audit_log "
                         f"where admin_user_id = '{ov_admin_uid}' "
                         "and action in ('override_set', 'override_revoked')")
                sql(ref, "delete from auth.users "
                         f"where id = '{ov_admin_uid}'")
                left = sql(ref, "select "
                                "(select count(*) from account_overrides "
                                f"where teacher_id = '{demo_teacher}' "
                                "and reason = 'authz fixture') as ov, "
                                "(select count(*) from platform_admins "
                                f"where user_id = '{ov_admin_uid}') as pa")
                check("0059 fixtures cleaned",
                      left and int(left[0]["ov"]) == 0
                      and int(left[0]["pa"]) == 0, f"got {left}")

        # ---------- PLATFORM PANEL (0061 — T17 الخطوة 7) ----------
        # ⚠️ المهاجرة 0061 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود الدوال أولاً: إن
        # غابت يطبع تخطياً موثقاً (لا فشل — الغياب هو الحالة المتوقعة حتى
        # البوابة)، وبعد التطبيق يشتغل كاملاً تلقائياً في نفس التشغيلة.
        # الغرض: دوال اللوحة للأدمن فقط (قوائم ومؤشرات وأفعال) — المدرس
        # والمجهول مرفوضان، وقلب التفعيل يكتب سطر تدقيق، والإيراد المتوقع
        # null (لا أسعار معتمدة — قرار مالك م1). حالة الديمو (التفعيل +
        # الباقة) تُقرأ قبل أي لمس وتُستعاد حرفياً في finally.
        print("PLATFORM PANEL (0061):")
        panel_probe = sql(ref, "select to_regprocedure("
                               "'public.platform_workspaces()') as f")
        if not panel_probe or not panel_probe[0].get("f"):
            print("  SKIP 0061 live section — migration 0061 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate — docs/PLATFORM-ADMIN-PANEL.md)")
        else:
            pw_panel_admin = secrets.token_urlsafe(18)
            panel_admin_uid = create_user_sql(
                ref, "authz-panel-admin@teacher-app.test", pw_panel_admin)
            orig = sql(ref, "select t.account_activated as act, "
                            "s.plan_slug as plan from teachers t "
                            "left join subscriptions s "
                            "on s.teacher_id = t.id "
                            f"where t.id = '{demo_teacher}'")
            orig_act = bool(orig[0]["act"]) if orig else True
            orig_plan = orig[0]["plan"] if orig else None
            try:
                panel_admin_jwt, _ = sign_in(
                    url, anon, "authz-panel-admin@teacher-app.test",
                    pw_panel_admin)
                sql(ref, "insert into platform_admins (user_id, note) values "
                         f"('{panel_admin_uid}', 'authz panel fixture')")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_workspaces",
                            jwt=demo_jwt, body={})
                check("a teacher cannot list platform workspaces",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_indicators",
                            jwt=demo_jwt, body={})
                check("a teacher cannot read platform indicators",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_set_account_activated",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_activated": False,
                                  "p_reason": "authz spoof"})
                check("a teacher cannot flip account activation",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_workspaces",
                            jwt=None, body={})
                check("anon cannot list platform workspaces",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_workspaces",
                            jwt=panel_admin_jwt, body={})
                demo_row = None
                if s == 200 and isinstance(b, list):
                    demo_row = next(
                        (r for r in b
                         if r.get("teacher_id") == demo_teacher), None)
                check("admin lists workspaces incl. the demo teacher",
                      demo_row is not None
                      and demo_row.get("plan_slug") == orig_plan,
                      f"got {s} {str(b)[:160]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_indicators",
                            jwt=panel_admin_jwt, body={})
                check("admin reads indicators; revenue stays null (no prices)",
                      s == 200 and isinstance(b, dict)
                      and int(b.get("teachers_total", 0)) >= 1
                      and b.get("expected_revenue") is None
                      and set((b.get("subscriptions_by_plan") or {}).keys())
                      == {"trial", "basic", "pro", "pilot"},
                      f"got {s} {str(b)[:200]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_set_account_activated",
                            jwt=panel_admin_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_activated": not orig_act,
                                  "p_reason": "authz flip"})
                check("admin flips the demo activation flag",
                      s == 200, f"got {s} {str(b)[:120]}")
                flipped = sql(ref, "select account_activated as act "
                                   "from teachers "
                                   f"where id = '{demo_teacher}'")
                check("the flip landed in teachers.account_activated",
                      flipped and bool(flipped[0]["act"]) == (not orig_act),
                      f"got {flipped}")
                audit = sql(ref, "select count(*) as c "
                                 "from platform_audit_log "
                                 f"where target_teacher_id = '{demo_teacher}' "
                                 "and action in ('account_activated', "
                                 "'account_deactivated')")
                check("the flip wrote a platform audit row",
                      audit and int(audit[0]["c"]) >= 1, f"got {audit}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_set_subscription_plan",
                            jwt=panel_admin_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_plan_slug": "no-such-plan"})
                check("assigning an unknown plan is rejected",
                      s >= 400, f"got {s} {str(b)[:120]}")
            finally:
                sql(ref, "update teachers set account_activated = "
                         f"{'true' if orig_act else 'false'} "
                         f"where id = '{demo_teacher}'")
                if orig_plan:
                    sql(ref, "update subscriptions set plan_slug = "
                             f"'{orig_plan}' where teacher_id = "
                             f"'{demo_teacher}'")
                sql(ref, "delete from platform_audit_log "
                         f"where target_teacher_id = '{demo_teacher}' "
                         "and action in ('account_activated', "
                         "'account_deactivated', "
                         "'subscription_plan_changed')")
                sql(ref, "delete from auth.users "
                         f"where id = '{panel_admin_uid}'")
                left = sql(ref, "select "
                                "(select count(*) from platform_admins "
                                f"where user_id = '{panel_admin_uid}') as pa, "
                                "(select account_activated from teachers "
                                f"where id = '{demo_teacher}') as act")
                check("0061 fixtures cleaned + demo state restored",
                      left and int(left[0]["pa"]) == 0
                      and bool(left[0]["act"]) == orig_act, f"got {left}")

        # ---------- USAGE COUNTERS + ENFORCEMENT (0062 — T19 الخطوة 5) ----------
        # ⚠️ المهاجرة 0062 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود الدالة أولاً: إن
        # غابت يطبع تخطياً موثقاً (لا فشل — الغياب هو الحالة المتوقعة حتى
        # البوابة)، وبعد التطبيق يشتغل كاملاً تلقائياً في نفس التشغيلة.
        # الغرض: ملخص الاستخدام للمالك/العضو/الأدمن فقط (المجهول
        # مرفوض)، وعدّاد الرسائل بلا كتابة عميل، وإنفاذ حد الطلاب
        # خادمياً: تجاوز max_students=0 يرفض إدراج طالب جديد، وسحب
        # التجاوز يعيد الإدراج — ثم تنظيف كامل (حذف الطالب الاستكشافي
        # + سحب التجاوز + حذف مستخدم الأدمن المؤقت).
        print("USAGE COUNTERS (0062):")
        usage_probe = sql(ref, "select to_regprocedure(\n"
                               "'public.usage_summary(uuid)') as f")
        if not usage_probe or not usage_probe[0].get("f"):
            print("  SKIP 0062 live section — migration 0062 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate)")
        else:
            pw_usage_admin = secrets.token_urlsafe(18)
            usage_admin_uid = create_user_sql(
                ref, "authz-usage-admin@teacher-app.test", pw_usage_admin)
            usage_override_id = None
            usage_headroom_id = None
            limit_before = None
            try:
                usage_admin_jwt, _ = sign_in(
                    url, anon, "authz-usage-admin@teacher-app.test",
                    pw_usage_admin)
                sql(ref, "insert into platform_admins (user_id, note) values "
                         f"('{usage_admin_uid}', 'authz usage fixture')")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/usage_counters",
                            jwt=demo_jwt,
                            body={"teacher_id": demo_teacher,
                                  "period_month": "2026-11-01",
                                  "counter_key": "messages_month",
                                  "value": 1})
                check("a teacher cannot insert into usage_counters",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/usage_summary",
                            body={"p_teacher_id": demo_teacher})
                check("anon cannot call usage_summary",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/usage_summary",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher})
                summary_ok = (
                    s == 200 and isinstance(b, dict)
                    and str(b.get("period_month", ""))[:7]
                    == time.strftime("%Y-%m", time.gmtime())
                    and all(
                        isinstance(b.get(k), dict)
                        and isinstance(b[k].get("used"), int)
                        and b[k].get("used") >= 0
                        and isinstance(b[k].get("at_limit"), bool)
                        for k in ("students", "messages_month", "storage_mb",
                                  "team_members", "ai_messages_month")))
                summary_body = b if summary_ok else None
                # حد الخطة قبل أي تجاوز — مرجع إثبات السحب أدناه.
                limit_before = ((summary_body or {}).get("students", {})
                                .get("limit"))
                check("owner reads own usage summary (5 keys, used >= 0)",
                      summary_ok, f"got {s} {str(b)[:200]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/check_usage_limit",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_key": "max_students"})
                check("check_usage_limit agrees with the summary",
                      s == 200 and isinstance(b, dict)
                      and b.get("key") == "max_students"
                      and isinstance(b.get("allowed"), bool)
                      and (summary_body is None
                           or b.get("allowed")
                           == (not summary_body["students"]["at_limit"])),
                      f"got {s} {str(b)[:160]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/check_usage_limit",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_key": "no_such_key"})
                check("an unknown usage key is rejected",
                      s >= 400, f"got {s} {str(b)[:120]}")
                # حد مضبوط على صفر عبر تجاوز أدمن: الملخص والفحص
                # يرفضان، وإدراج طالب جديد يرفضه التريجر، وسحب التجاوز
                # يعيد الإدراج.
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/set_account_override",
                            jwt=usage_admin_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_kind": "limit",
                                  "p_key": "max_students",
                                  "p_value": 0,
                                  "p_reason": "authz limit probe"})
                usage_override_id = b if isinstance(b, str) else None
                check("admin sets a max_students=0 override",
                      s == 200 and usage_override_id,
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/usage_summary",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher})
                check("the override flows into the summary (limit 0)",
                      s == 200 and isinstance(b, dict)
                      and b.get("students", {}).get("limit") == 0
                      and b.get("students", {}).get("at_limit") is True,
                      f"got {s} {str(b)[:160]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/check_usage_limit",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_key": "max_students"})
                check("the override makes check_usage_limit refuse",
                      s == 200 and isinstance(b, dict)
                      and b.get("allowed") is False
                      and b.get("limit") == 0,
                      f"got {s} {str(b)[:160]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/students",
                            jwt=demo_jwt,
                            body={"teacher_id": demo_teacher,
                                  "name": "authz-limit-probe"})
                check("the student-limit trigger rejects the insert",
                      s >= 400, f"got {s} {str(b)[:160]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/revoke_account_override",
                            jwt=usage_admin_jwt,
                            body={"p_override_id": usage_override_id})
                check("admin revokes the override",
                      s == 200, f"got {s} {str(b)[:120]}")
                usage_override_id = None
                # إثبات السحب أولاً: الملخص بعد السحب يرجع لحد الخطة
                # نفسه (بلا تجاوز) — ثم هامش مؤقت (+10) للإدراج وحده:
                # عدد طلاب الديمو الحي يتحرك مع جولات أخرى (R12 أوصلته
                # 50/50 لحظة الجولة 5) فإدراج المسبار بلا هامش كان يفشل
                # بحد الخطة لا بالتجاوز — والهامش يجعل القسم مكتفياً
                # بذاته. قرار مدير #288 (ج).
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/usage_summary",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher})
                limit_after_revoke = (b.get("students", {}).get("limit")
                                      if isinstance(b, dict) else None)
                headroom = ((limit_before + 10)
                            if isinstance(limit_before, int) else 60)
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/set_account_override",
                            jwt=usage_admin_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_kind": "limit",
                                  "p_key": "max_students",
                                  "p_value": headroom,
                                  "p_reason": "authz headroom probe"})
                usage_headroom_id = b if isinstance(b, str) else None
                s, b = rest(url, anon, "POST",
                            "/rest/v1/students",
                            jwt=demo_jwt,
                            body={"teacher_id": demo_teacher,
                                  "name": "authz-limit-probe"})
                # إدراج الجدول مع return=representation يرجّع قائمة
                # بصف واحد لا كائناً (نمط PR #60) — نلتقط الصف من
                # أيّ الشكلين.
                probe_row = b[0] if isinstance(b, list) and b else (
                    b if isinstance(b, dict) else None)
                check("the insert works again after the revoke",
                      s in (200, 201) and probe_row
                      and probe_row.get("name") == "authz-limit-probe"
                      and limit_before is not None
                      and limit_after_revoke == limit_before,
                      f"got {s} {str(b)[:160]} "
                      f"limit_before={limit_before} "
                      f"after_revoke={limit_after_revoke}")
                if usage_headroom_id:
                    s, b = rest(url, anon, "POST",
                                "/rest/v1/rpc/revoke_account_override",
                                jwt=usage_admin_jwt,
                                body={"p_override_id": usage_headroom_id})
                    usage_headroom_id = None
            finally:
                if usage_override_id:
                    sql(ref, "delete from account_overrides "
                             f"where id = '{usage_override_id}'")
                if usage_headroom_id:
                    sql(ref, "delete from account_overrides "
                             f"where id = '{usage_headroom_id}'")
                sql(ref, "delete from students "
                         f"where teacher_id = '{demo_teacher}' "
                         "and name = 'authz-limit-probe'")
                # بلا حذف من usage_counters: محاولة الإدراج المرفوضة لا
                # تترك صفاً أصلاً، وحذف صف بعدّاد حقيقي (قيمة 1) كان
                # سيفسد بيانات استخدام فعلية.
                # حذف التدقيق بأدمن المقطع (قرار #266 (ب) — امتداد
                # 0059): الحذف الواسع السابق كان يمسح صفوف تجاوزات
                # سابقة الوجود لنفس المدرّس.
                sql(ref, "delete from platform_audit_log "
                         f"where admin_user_id = '{usage_admin_uid}' "
                         "and action in ('override_set', 'override_revoked')")
                sql(ref, "delete from auth.users "
                         f"where id = '{usage_admin_uid}'")
                left = sql(ref, "select "
                                "(select count(*) from platform_admins "
                                f"where user_id = '{usage_admin_uid}') as pa, "
                                "(select count(*) from account_overrides "
                                f"where teacher_id = '{demo_teacher}' "
                                "and key = 'max_students' "
                                "and (expires_at is null "
                                "or expires_at > now())) as ov, "
                                "(select count(*) from students "
                                f"where teacher_id = '{demo_teacher}' "
                                "and name = 'authz-limit-probe') as st")
                check("0062 fixtures cleaned + demo state restored",
                      left and int(left[0]["pa"]) == 0
                      and int(left[0]["ov"]) == 0
                      and int(left[0]["st"]) == 0, f"got {left}")
        # ---------- ROLE TEMPLATES (0063 — T18 قوالب الأدوار الجاهزة) ----------
        # ⚠️ المهاجرة 0063 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود الجدول أولاً: إن
        # غاب يطبع تخطياً موثقاً (لا فشل — الغياب هو الحالة المتوقعة حتى
        # البوابة)، وبعد التطبيق يشتغل كاملاً تلقائياً في نفس التشغيلة.
        # الغرض: القالب حزمة استحقاقات جاهزة — تطبيقه يكتب تجاوزاً
        # فردياً واحداً لكل إدخال عبر set_account_override نفسه، فيُحلّ
        # عبر effective_entitlements (بما فيها خريطة settings الجديدة
        # ومفتاحا التأكيد الإلزامي 17:19)، والمدرس لا يرى القوالب
        # إطلاقاً. كل ما يُنشأ هنا يُلغى وينظَّف في finally؛ باقة
        # الديمو نفسها لا تتغير إطلاقاً.
        print("ROLE TEMPLATES (0063):")
        tpl_probe = sql(ref, "select to_regclass('public.role_templates') as t")
        if not tpl_probe or not tpl_probe[0].get("t"):
            print("  SKIP 0063 live section — migration 0063 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate — docs/PLATFORM-ADMIN-TEMPLATES.md)")
        else:
            pw_tpl_admin = secrets.token_urlsafe(18)
            tpl_admin_uid = create_user_sql(
                ref, "authz-tpl-admin@teacher-app.test", pw_tpl_admin)
            tpl_id = None
            try:
                tpl_admin_jwt, _ = sign_in(
                    url, anon, "authz-tpl-admin@teacher-app.test", pw_tpl_admin)
                sql(ref, "insert into platform_admins (user_id, note) values "
                         f"('{tpl_admin_uid}', 'authz templates fixture')")
                s, b = rest(url, anon, "GET",
                            "/rest/v1/role_templates?select=id",
                            jwt=demo_jwt)
                check("a teacher reads NO template rows directly",
                      s == 200 and b == [], f"got {s} {str(b)[:80]}")
                s, b = rest(url, anon, "GET",
                            "/rest/v1/role_templates?select=id",
                            jwt=tpl_admin_jwt)
                check("admin reads the templates table (empty)",
                      s == 200 and b == [], f"got {s} {str(b)[:80]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/create_role_template",
                            jwt=demo_jwt,
                            body={"p_slug": "authz-pilot",
                                  "p_name": "authz spoof",
                                  "p_description": "",
                                  "p_entitlements": {"features": {}}})
                check("a teacher cannot create a template",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/create_role_template",
                            jwt=tpl_admin_jwt,
                            body={"p_slug": "authz-bad",
                                  "p_name": "bad entitlements",
                                  "p_description": "",
                                  "p_entitlements": {
                                      "features": {"not_a_feature": True}}})
                check("a template with an unknown feature is rejected",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/create_role_template",
                            jwt=tpl_admin_jwt,
                            body={"p_slug": "authz-pilot",
                                  "p_name": "authz pilot template",
                                  "p_description": "authz fixture",
                                  "p_entitlements": {
                                      "features": {
                                          "confirmation_required": True},
                                      "limits": {"max_students": 200},
                                      "settings": {
                                          "confirmation_channel": "whatsapp"}}})
                tpl_id = b if isinstance(b, str) and b else None
                check("admin creates a template (feature + limit + setting)",
                      s == 200 and tpl_id, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/apply_role_template",
                            jwt=demo_jwt,
                            body={"p_template_id": tpl_id,
                                  "p_teacher_id": demo_teacher,
                                  "p_reason": "authz template fixture"})
                check("a teacher cannot apply a template",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/apply_role_template",
                            jwt=tpl_admin_jwt,
                            body={"p_template_id": tpl_id,
                                  "p_teacher_id": demo_teacher,
                                  "p_reason": "authz template fixture"})
                check("admin applies the template (3 overrides written)",
                      s == 200 and isinstance(b, list) and len(b) == 3,
                      f"got {s} {str(b)[:160]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/effective_entitlements",
                            jwt=tpl_admin_jwt,
                            body={"p_teacher_id": demo_teacher})
                check("applied template resolves via effective_entitlements",
                      s == 200 and isinstance(b, dict)
                      and b.get("features", {}).get(
                          "confirmation_required") is True
                      and b.get("settings", {}).get(
                          "confirmation_channel") == "whatsapp"
                      and int(b.get("limits", {}).get("max_students", -1)) == 200
                      and "setting:confirmation_channel" in (
                          b.get("overrides_applied") or []),
                      f"got {s} {str(b)[:160]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/update_role_template",
                            jwt=tpl_admin_jwt,
                            body={"p_template_id": tpl_id,
                                  "p_name": "authz pilot template",
                                  "p_description": "authz fixture",
                                  "p_entitlements": {
                                      "features": {
                                          "confirmation_required": True},
                                      "limits": {"max_students": 200},
                                      "settings": {
                                          "confirmation_channel": "whatsapp"}},
                                  "p_is_active": False})
                check("admin deactivates the template",
                      s == 200 and b == tpl_id, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/apply_role_template",
                            jwt=tpl_admin_jwt,
                            body={"p_template_id": tpl_id,
                                  "p_teacher_id": demo_teacher,
                                  "p_reason": "authz template fixture"})
                check("a deactivated template cannot be applied",
                      s >= 400, f"got {s} {str(b)[:120]}")
                audit = sql(ref, "select action, count(*) as c "
                                 "from platform_audit_log "
                                 f"where details->>'template_id' = '{tpl_id}' "
                                 "group by action order by action")
                acts = {r["action"]: int(r["c"]) for r in audit}
                check("template create + apply both left audit rows",
                      acts.get("role_template_created", 0) >= 1
                      and acts.get("role_template_applied", 0) >= 1,
                      f"got {acts}")
            finally:
                sql(ref, "delete from account_overrides "
                         f"where teacher_id = '{demo_teacher}' "
                         "and reason = 'authz template fixture'")
                sql(ref, "delete from platform_audit_log "
                         f"where target_teacher_id = '{demo_teacher}' "
                         "and details->>'reason' = 'authz template fixture'")
                if tpl_id:
                    sql(ref, "delete from platform_audit_log "
                             f"where details->>'template_id' = '{tpl_id}'")
                    sql(ref, "delete from role_templates "
                             f"where id = '{tpl_id}'")
                sql(ref, "delete from auth.users "
                         f"where id = '{tpl_admin_uid}'")
                left = sql(ref, "select "
                                "(select count(*) from role_templates "
                                "where slug = 'authz-pilot') as tpl, "
                                "(select count(*) from account_overrides "
                                f"where teacher_id = '{demo_teacher}' "
                                "and reason = 'authz template fixture') as ov, "
                                "(select count(*) from platform_admins "
                                f"where user_id = '{tpl_admin_uid}') as pa")
                check("0063 fixtures cleaned",
                      left and int(left[0]["tpl"]) == 0
                      and int(left[0]["ov"]) == 0
                      and int(left[0]["pa"]) == 0, f"got {left}")

        # ---------- TEAM LIMIT + SUSPEND (0064 — T21 المهمة 21) ----------
        # ⚠️ المهاجرة 0064 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود التريجر أولاً: إن
        # غاب يطبع تخطياً موثقاً (لا فشل — الغياب هو الحالة المتوقعة حتى
        # البوابة)، وبعد التطبيق يشتغل كاملاً تلقائياً في نفس التشغيلة.
        # الغرض: إنفاذ حدّ max_team_members خادمياً (تريجر team_limit_trg)
        # + الإيقاف/التفعيل يقطع/يعيد وصول العضو فوراً (سياسات المساعد
        # تشترط status='active').
        # ملحوظة: تشغيلة الـ authz نفسها تضيف عضواً للمدرّس التجريبي
        # (asst_uid — فعّال) قبل هذا القسم، فالمقاعد المشغولة = 1
        # والحدّ برو = 10 (الديمو بقى Pro بأمر مالك 2026-12-01
        # 16:22 — كان تجريبياً = 1): التسلسل يرفع الحدّ بتجاوز 2
        # أولاً (إثبات الضابط)، ثم يخفضه إلى 0 (إثبات الرفض)، ثم
        # يسحب التجاوز فيعود الحدّ 10 مع مقعدين مشغولين فيُسمح
        # الإدراج — والاتجاهان معاً يثبتان أن حدّ الباقة هو الحاكم
        # بعد سحب التجاوز.
        print("TEAM LIMIT + SUSPEND (0064):")
        team_probe = sql(ref, "select to_regprocedure(\n"
                               "'public.enforce_team_limit()') as f")
        if not team_probe or not team_probe[0].get("f"):
            print("  SKIP 0064 live section — migration 0064 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate)")
        else:
            pw_team_admin = secrets.token_urlsafe(18)
            pw_team_member = secrets.token_urlsafe(18)
            pw_team_member2 = secrets.token_urlsafe(18)
            team_admin_uid = create_user_sql(
                ref, "authz-team-admin@teacher-app.test", pw_team_admin)
            team_member_uid = create_user_sql(
                ref, "authz-team-member@teacher-app.test", pw_team_member)
            team_member2_uid = create_user_sql(
                ref, "authz-team-member2@teacher-app.test", pw_team_member2)
            team_override_id = None
            team_member_row = None
            try:
                team_admin_jwt, _ = sign_in(
                    url, anon, "authz-team-admin@teacher-app.test",
                    pw_team_admin)
                sql(ref, "insert into platform_admins (user_id, note) values "
                         f"('{team_admin_uid}', 'authz team fixture')")
                # رفع الحدّ إلى 2 بتجاوز أدمن — الضابط: إدراج عضو جديد ينجح.
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/set_account_override",
                            jwt=team_admin_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_kind": "limit",
                                  "p_key": "max_team_members",
                                  "p_value": 2,
                                  "p_reason": "authz team limit probe"})
                team_override_id = b if isinstance(b, str) else None
                check("admin sets a max_team_members=2 override",
                      s == 200 and team_override_id,
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/teacher_members",
                            jwt=demo_jwt,
                            body={"teacher_id": demo_teacher,
                                  "user_id": team_member_uid,
                                  "role": "assistant",
                                  # القراءة التشغيلية (0079): أي صلاحية
                                  # تشغيلية واحدة تكفي لقراءة الطلاب
                                  # (سياسة students_assistant_read)؛
                                  # can_manage_students ما زال لازماً
                                  # للكتابة، وبصلاحية الحضور فقط يقرأ
                                  # العضو الطلاب لكنه لا ينشئ طالباً.
                                  "permissions": {
                                      "can_take_attendance": True,
                                      "can_manage_students": True},
                                  "status": "active"})
                # إدراج الجدول مع return=representation يرجّع قائمة
                # بصف واحد لا كائناً (نمط PR #60) — الالتقاط من
                # الشكلين؛ البقاء على الكائن وحده أبقى الصف None
                # وانهار القسم عند أول استخدام له (تشغيلة 28b).
                team_member_row = b[0] if isinstance(b, list) and b else (
                    b if isinstance(b, dict) else None)
                check("the team-limit trigger allows the insert under the raised limit",
                      s in (200, 201) and team_member_row
                      and team_member_row.get("user_id") == team_member_uid,
                      f"got {s} {str(b)[:160]}")
                team_member_jwt, _ = sign_in(
                    url, anon, "authz-team-member@teacher-app.test",
                    pw_team_member)
                s, b = rest(url, anon, "GET",
                            "/rest/v1/students?select=id&limit=1",
                            jwt=team_member_jwt)
                check("an active member reads the host teacher's students",
                      s == 200 and isinstance(b, list) and len(b) == 1,
                      f"got {s} {str(b)[:120]}")
                # إيقاف العضو — الوصول يُقطع فوراً (سياسات المساعد تشترط active).
                s, b = rest(url, anon, "PATCH",
                            f"/rest/v1/teacher_members?id=eq.{team_member_row['id']}",
                            jwt=demo_jwt,
                            body={"status": "suspended"})
                check("the owner suspends the member",
                      s in (200, 204), f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "GET",
                            "/rest/v1/students?select=id&limit=1",
                            jwt=team_member_jwt)
                check("a suspended member reads no students",
                      s == 200 and b == [], f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "PATCH",
                            f"/rest/v1/teacher_members?id=eq.{team_member_row['id']}",
                            jwt=demo_jwt,
                            body={"status": "active"})
                check("the owner reactivates the member",
                      s in (200, 204), f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "GET",
                            "/rest/v1/students?select=id&limit=1",
                            jwt=team_member_jwt)
                check("a reactivated member reads students again",
                      s == 200 and isinstance(b, list) and len(b) == 1,
                      f"got {s} {str(b)[:120]}")
                # خفض الحدّ إلى 0 — التريجر يرفض أي إدراج جديد.
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/set_account_override",
                            jwt=team_admin_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_kind": "limit",
                                  "p_key": "max_team_members",
                                  "p_value": 0,
                                  "p_reason": "authz team limit probe 0"})
                team_override_id = b if isinstance(b, str) else None
                check("admin sets a max_team_members=0 override",
                      s == 200 and team_override_id,
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/teacher_members",
                            jwt=demo_jwt,
                            body={"teacher_id": demo_teacher,
                                  "user_id": team_member2_uid,
                                  "role": "assistant",
                                  "permissions": {"can_take_attendance": True},
                                  "status": "active"})
                check("the team-limit trigger rejects the insert at limit 0",
                      s >= 400, f"got {s} {str(b)[:160]}")
                # سحب التجاوز: الحدّ يعود 10 (برو) مع مقعدين مشغولين
                # (عضو التشغيلة + عضو الاستكشاف) فيُسمح الإدراج —
                # إثبات أن حدّ الباقة هو الحاكم بعد سحب التجاوز.
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/revoke_account_override",
                            jwt=team_admin_jwt,
                            body={"p_override_id": team_override_id})
                check("admin revokes the override",
                      s == 200, f"got {s} {str(b)[:120]}")
                team_override_id = None
                s, b = rest(url, anon, "POST",
                            "/rest/v1/teacher_members",
                            jwt=demo_jwt,
                            body={"teacher_id": demo_teacher,
                                  "user_id": team_member2_uid,
                                  "role": "assistant",
                                  "permissions": {"can_take_attendance": True},
                                  "status": "active"})
                check("the insert is allowed at the pro limit (10)",
                      s in (200, 201), f"got {s} {str(b)[:160]}")
                # قيد CHECK على activity_log يقبل حدث الإيقاف الجديد
                # (0064 §2): بلا التمديد يفشل هذا الإدراج ويرفع sql()
                # خطأً صريحاً — إثبات حيّ أن سجل النشاط يقبل الحدثين.
                sql(ref, "insert into activity_log "
                         f"(teacher_id, actor_id, actor_role, event_type, "
                         f"entity_type, entity_id, details) values "
                         f"('{demo_teacher}', '{demo_uid}', 'owner', "
                         f"'member_suspended', 'member', "
                         f"'{team_member_row['id']}', '{{}}'::jsonb)")
                probe = sql(ref, "select count(*) as n from activity_log "
                                 f"where teacher_id = '{demo_teacher}' "
                                 f"and event_type = 'member_suspended' "
                                 f"and entity_id = '{team_member_row['id']}'")
                check("the activity_log CHECK accepts member_suspended",
                      probe and probe[0].get("n", 0) >= 1, f"got {probe}")
                sql(ref, "delete from activity_log "
                         f"where teacher_id = '{demo_teacher}' "
                         f"and event_type = 'member_suspended' "
                         f"and entity_id = '{team_member_row['id']}'")
            finally:
                if team_override_id:
                    sql(ref, "delete from account_overrides "
                             f"where id = '{team_override_id}'")
                sql(ref, "delete from teacher_members "
                         f"where teacher_id = '{demo_teacher}' "
                         f"and user_id in ('{team_member_uid}', "
                         f"'{team_member2_uid}')")
                # حذف التدقيق بأدمن المقطع (قرار #266 (ب) — امتداد
                # 0059): الحذف الواسع السابق كان يمسح صفوف تجاوزات
                # سابقة الوجود لنفس المدرّس.
                sql(ref, "delete from platform_audit_log "
                         f"where admin_user_id = '{team_admin_uid}' "
                         "and action in ('override_set', 'override_revoked')")
                sql(ref, "delete from auth.users "
                         f"where id in ('{team_admin_uid}', "
                         f"'{team_member_uid}', '{team_member2_uid}')")
                left = sql(ref, "select "
                                "(select count(*) from platform_admins "
                                f"where user_id = '{team_admin_uid}') as pa, "
                                "(select count(*) from account_overrides "
                                f"where teacher_id = '{demo_teacher}' "
                                "and key = 'max_team_members' "
                                "and (expires_at is null "
                                "or expires_at > now())) as ov, "
                                "(select count(*) from teacher_members "
                                f"where teacher_id = '{demo_teacher}' "
                                f"and user_id in ('{team_member_uid}', "
                                f"'{team_member2_uid}')) as tm")
                check("0064 fixtures cleaned + demo state restored",
                      left and int(left[0]["pa"]) == 0
                      and int(left[0]["ov"]) == 0
                      and int(left[0]["tm"]) == 0, f"got {left}")
        # ---------- ASSISTANT OPERATIONAL READ (0079 — عيب صلاحيات المساعد) ----------
        # ⚠️ المهاجرة 0079 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود السياسة أولاً: إن
        # غابت يطبع تخطياً موثقاً (لا فشل — الغياب هو الحالة المتوقعة حتى
        # البوابة)، وبعد التطبيق يشتغل كاملاً تلقائياً في نفس التشغيلة.
        # الغرض (رد سند 93 — 2026-11-28): سياسات 0001 كانت تشترط مفتاح
        # الإدارة نفسه للقراءة، فمساعد الحضور (attendance-only) يقرأ صفر
        # طلاب/مجموعات رغم أن السنتر فيه 6 طلاب و3 مجموعات، فتظهر له حالة
        # الفراغ المضللة. 0079 تفصل القراءة عن الكتابة: أي صلاحية تشغيلية
        # واحدة تمنح قراءة الطلاب/المجموعات/التسجيلات، والكتابة تبقى مقيدة
        # بمفتاح الإدارة. ومساعد بلا أي صلاحية تشغيلية يبقى بلا قراءة
        # بالتصميم (والواجهة تعرض له بطاقة صلاحية بدل الفراغ).
        # يعيد استخدام عضو التشغيلة الرئيسي (asst — حضور فقط) لفحوص القراءة
        # والكتابة، وينشئ عضواً واحداً بلا صلاحيات لفحوص الحجب.
        print("ASSISTANT OPERATIONAL READ (0079):")
        op_probe = sql(ref, "select count(*) as n from pg_policies "
                             "where schemaname = 'public' "
                             "and tablename = 'students' "
                             "and policyname = 'students_assistant_read'")
        if not op_probe or int(op_probe[0].get("n", 0)) == 0:
            print("  SKIP 0079 live section — migration 0079 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate)")
        else:
            pw_noperm = secrets.token_urlsafe(18)
            noperm_uid = None
            team_admin79_uid = None
            limit79_override_id = None
            try:
                # الحارس: المدرّس التجريبي حده max_team_members=1
                # وعضو التشغيلة asst يشغله أصلاً — فإضافة عضو جديد
                # تفشل بـlimit_reached من غير رفع مؤقت. قرار #266
                # (ب): رفع مؤقت للحد (5) بتجاوز «authz 0079 limit
                # probe» (نمط 0064)، ويُلغى ويُحذف في finally.
                pw_team_admin79 = secrets.token_urlsafe(18)
                team_admin79_uid = create_user_sql(
                    ref, "authz-team-admin79@teacher-app.test",
                    pw_team_admin79)
                sql(ref, "insert into platform_admins (user_id) "
                         f"values ('{team_admin79_uid}')")
                team_admin79_jwt, _ = sign_in(
                    url, anon, "authz-team-admin79@teacher-app.test",
                    pw_team_admin79)
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/set_account_override",
                            jwt=team_admin79_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_kind": "limit",
                                  "p_key": "max_team_members",
                                  "p_value": 5,
                                  "p_reason": "authz 0079 limit probe"})
                limit79_override_id = b if isinstance(b, str) else None
                check("0079 temporary max_team_members raise applied",
                      s == 200 and limit79_override_id,
                      f"got {s} {str(b)[:120]}")
                noperm_uid = create_user_sql(
                    ref, "authz-0079-noperm@teacher-app.test", pw_noperm)
                s, b = rest(url, anon, "POST",
                            "/rest/v1/teacher_members",
                            jwt=demo_jwt,
                            body={"teacher_id": demo_teacher,
                                  "user_id": noperm_uid,
                                  "role": "assistant",
                                  "permissions": {},
                                  "status": "active"})
                check("0079 owner adds a no-permission member",
                      s in (200, 201), f"got {s} {str(b)[:160]}")
                noperm_jwt, _ = sign_in(
                    url, anon, "authz-0079-noperm@teacher-app.test",
                    pw_noperm)
                s, b = rest(url, anon, "GET",
                            "/rest/v1/students?select=id&limit=1",
                            jwt=asst_jwt)
                check("0079 attendance-only member reads the host teacher's students",
                      s == 200 and isinstance(b, list) and len(b) == 1,
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "GET",
                            "/rest/v1/groups?select=id&limit=1",
                            jwt=asst_jwt)
                check("0079 attendance-only member reads the host teacher's groups",
                      s == 200 and isinstance(b, list) and len(b) == 1,
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "GET",
                            "/rest/v1/enrollments?select=id&limit=1",
                            jwt=asst_jwt)
                check("0079 attendance-only member reads the host teacher's enrollments",
                      s == 200 and isinstance(b, list) and len(b) == 1,
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/students",
                            jwt=asst_jwt,
                            body={"teacher_id": demo_teacher,
                                  "name": "authz 0079 intruder"})
                check("0079 attendance-only member cannot insert a student (write still gated)",
                      s in (401, 403), f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/groups",
                            jwt=asst_jwt,
                            body={"teacher_id": demo_teacher,
                                  "name": "authz 0079 intruder",
                                  "start_time": "16:30:00"})
                check("0079 attendance-only member cannot insert a group (write still gated)",
                      s in (401, 403), f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "GET",
                            "/rest/v1/students?select=id&limit=1",
                            jwt=noperm_jwt)
                check("0079 no-permission member reads no students",
                      s == 200 and b == [], f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "GET",
                            "/rest/v1/groups?select=id&limit=1",
                            jwt=noperm_jwt)
                check("0079 no-permission member reads no groups",
                      s == 200 and b == [], f"got {s} {str(b)[:120]}")
            finally:
                # إلغاء الرفع المؤقت + حذف أدمنه (نمط 0064): الحذف
                # بالسبب المميّز للمقطع — لا يمسّ أي تجاوز سابقة الوجود.
                if limit79_override_id:
                    sql(ref, "delete from account_overrides "
                             f"where id = '{limit79_override_id}'")
                sql(ref, "delete from account_overrides "
                         f"where teacher_id = '{demo_teacher}' "
                         "and reason = 'authz 0079 limit probe'")
                if team_admin79_uid:
                    sql(ref, "delete from auth.users "
                             f"where id = '{team_admin79_uid}'")
                if noperm_uid:
                    sql(ref, "delete from teacher_members "
                             f"where teacher_id = '{demo_teacher}' "
                             f"and user_id = '{noperm_uid}'")
                    sql(ref, "delete from auth.users "
                             f"where id = '{noperm_uid}'")
                    left = sql(ref, "select "
                                    "(select count(*) from teacher_members "
                                    f"where teacher_id = '{demo_teacher}' "
                                    f"and user_id = '{noperm_uid}') as tm, "
                                    "(select count(*) from account_overrides "
                                    f"where teacher_id = '{demo_teacher}' "
                                    "and reason = 'authz 0079 limit probe') as ov")
                    check("0079 fixtures cleaned",
                          left and int(left[0].get("tm", 1)) == 0
                          and int(left[0].get("ov", 1)) == 0, f"got {left}")
        # ---------- ATOMIC STUDENT CREATE + ENROL (0082 — عيبا زين MR-D15/D16) ----------
        # ⚠️ المهاجرة 0082 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود الدالة أولاً: إن
        # غابت يطبع تخطياً موثقاً (لا فشل — الغياب هو الحالة المتوقعة حتى
        # البوابة)، وبعد التطبيق يشتغل كاملاً تلقائياً في نفس التشغيلة.
        # الغرض: دالة create_student_with_enrollments تنشئ الطالب وتسجيلاته
        # في معاملة واحدة — رفض السعة/الأرشفة يتراجع عن الكل بلا طالب
        # يتيم (سابقة PR #95: الطالب كان يُنشأ ثم يُرفض تسجيله). الحارس:
        # المالك أو عضو can_manage_students فقط؛ المجهول والمعلم الآخر
        # ومساعد بلا مفتاح الإدارة كلهم مرفوضون. كل ما يُنشأ هنا يُلغى
        # وينظَّف في finally؛ باقة الديمو نفسها لا تتغير إطلاقاً.
        print("ATOMIC STUDENT CREATE + ENROL (0082):")
        fn_probe = sql(ref, "select count(*) as n from pg_proc "
                            "where proname = 'create_student_with_enrollments'")
        if not fn_probe or int(fn_probe[0].get("n", 0)) == 0:
            print("  SKIP 0082 live section — migration 0082 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate)")
        else:
            group_0082 = student_0082 = None
            try:
                rpc_body = {"p_teacher_id": demo_teacher,
                            "p_student": {"name": "authz 0082 probe",
                                          "grade": None, "school": None,
                                          "phone": None, "guardian_name": None,
                                          "guardian_phone": None,
                                          "level_note": None, "paused": False},
                            "p_enrollments": [],
                            "p_public_code": None}
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/create_student_with_enrollments",
                            body=rpc_body)
                check("0082 anon cannot execute create_student_with_enrollments",
                      s in (401, 403), f"got {s}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/create_student_with_enrollments",
                            jwt=other_jwt,
                            body=rpc_body)
                check("0082 other teacher cannot execute create_student_with_enrollments",
                      s >= 400 and "forbidden" in json.dumps(b).lower(),
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/create_student_with_enrollments",
                            jwt=asst_jwt,
                            body=rpc_body)
                check("0082 assistant without can_manage_students cannot execute",
                      s >= 400 and "forbidden" in json.dumps(b).lower(),
                      f"got {s} {str(b)[:120]}")
                # مجموعة اختبار بسعة 1 للمسار السعيد ثم رفض الامتلاء.
                s, b = rest(url, anon, "POST", "/rest/v1/groups",
                            jwt=demo_jwt,
                            body={"teacher_id": demo_teacher,
                                  "name": "authz 0082 group",
                                  "start_time": "16:30:00",
                                  "capacity": 1})
                # PostgREST table inserts return a list, not a single object.
                if isinstance(b, dict):
                    group_0082 = b.get("id")
                elif isinstance(b, list) and b and isinstance(b[0], dict):
                    group_0082 = b[0].get("id")
                else:
                    group_0082 = None
                check("0082 owner creates a capacity-1 test group",
                      s in (200, 201) and bool(group_0082),
                      f"got {s} {str(b)[:120]}")
                happy_body = {"p_teacher_id": demo_teacher,
                              "p_student": {"name": "authz 0082 student",
                                            "grade": None, "school": None,
                                            "phone": None, "guardian_name": None,
                                            "guardian_phone": None,
                                            "level_note": None, "paused": False},
                              "p_enrollments": [{"group_id": group_0082,
                                                 "price_override": None,
                                                 "prepaid_sessions": None}],
                              "p_public_code": None}
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/create_student_with_enrollments",
                            jwt=demo_jwt,
                            body=happy_body)
                check("0082 happy path creates student + enrolment atomically",
                      s == 200 and isinstance(b, dict) and b.get("id")
                      and b.get("public_code") and b.get("name") == "authz 0082 student",
                      f"got {s} {str(b)[:160]}")
                student_0082 = b.get("id") if isinstance(b, dict) else None
                # Never interpolate a None id into SQL: report a FAIL, don't
                # crash the whole suite (a failed happy path must not kill
                # the sections after this one).
                enr = None
                if student_0082 and group_0082:
                    enr = sql(ref, "select count(*) as n from enrollments "
                                   f"where student_id = '{student_0082}' "
                                   f"and group_id = '{group_0082}'")
                check("0082 enrolment row exists for the created student",
                      enr and int(enr[0].get("n", 0)) == 1, f"got {enr}")
                # المجموعة الآن ممتلئة (سعة 1): طالب ثانٍ يُرفض بلا صف يتيم.
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/create_student_with_enrollments",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_student": {"name": "authz 0082 orphan",
                                                "grade": None, "school": None,
                                                "phone": None, "guardian_name": None,
                                                "guardian_phone": None,
                                                "level_note": None, "paused": False},
                                  "p_enrollments": [{"group_id": group_0082,
                                                     "price_override": None,
                                                     "prepaid_sessions": None}],
                                  "p_public_code": None})
                check("0082 full-group rejection names the capacity",
                      s >= 400 and "group_full" in json.dumps(b).lower(),
                      f"got {s} {str(b)[:120]}")
                orphan = sql(ref, "select count(*) as n from students "
                                  f"where teacher_id = '{demo_teacher}' "
                                  "and name = 'authz 0082 orphan'")
                check("0082 full-group rejection leaves no orphan student row",
                      orphan and int(orphan[0].get("n", 1)) == 0, f"got {orphan}")
            except Exception as exc:
                # حارس عزل المقطع (قرار #266 (أ)): تحطّم مقطع واحد
                # (كما في تشغيلة 2026-12-01: 22P02 من 'None' في
                # استعلام التسجيلات) لا يقتل التشغيلة كلها — يُسجَّل
                # كفشل ويستمر التشغيل للمقاطع التالية. الـfinally
                # أدناه ما زال ينظّف التجهيزات.
                check("0082 section crashed",
                      False, f"unexpected error: {exc!r}")
            finally:
                if student_0082:
                    sql(ref, f"delete from students where id = '{student_0082}'")
                if group_0082:
                    sql(ref, f"delete from groups where id = '{group_0082}'")
                left = sql(ref, "select (select count(*) from students "
                                f"where teacher_id = '{demo_teacher}' "
                                "and name like 'authz 0082%') as st, "
                                "(select count(*) from groups "
                                f"where teacher_id = '{demo_teacher}' "
                                "and name = 'authz 0082 group') as gr")
                check("0082 fixtures cleaned + demo state restored",
                      left and int(left[0]["st"]) == 0
                      and int(left[0]["gr"]) == 0, f"got {left}")
        # ---------- BULK STUDENT IMPORT (0088 — عيب الأداء MR-D38 / 3A-948) ----------
        # ⚠️ المهاجرة 0088 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود الدالة أولاً: إن
        # غابت يطبع تخطياً موثقاً (لا فشل — الغياب هو الحالة المتوقعة حتى
        # البوابة)، وبعد التطبيق يشتغل كاملاً تلقائياً في نفس التشغيلة.
        # الغرض: دالة import_students_bulk تستقبل الدفعة كلها (مقاطع 50
        # صفاً من العميل) وتنفذها خادمياً صفاً صفاً عبر
        # create_student_with_enrollments (0082) حرفياً — نفس الحراس
        # (سعة/أرشفة/حد الخطة/كود مكرر) بلا منطق مكرر. صف فاشل يفشل
        # وحده بعلامته ولا يوقف بقية الدفعة ولا يتراجع عنها (بلا تراجع
        # جماعي). الحارس: المالك أو عضو can_manage_students فقط؛
        # المجهول والمعلم الآخر ومساعد بلا مفتاح الإدارة كلهم مرفوضون.
        # كل ما يُنشأ هنا يُلغى وينظَّف في finally؛ باقة الديمو نفسها
        # لا تتغير إطلاقاً.
        print("BULK STUDENT IMPORT (0088):")
        fn_probe = sql(ref, "select count(*) as n from pg_proc "
                            "where proname = 'import_students_bulk'")
        if not fn_probe or int(fn_probe[0].get("n", 0)) == 0:
            print("  SKIP 0088 live section — migration 0088 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate)")
        else:
            group_0088 = group_arch_0088 = None
            limit88_override_id = None
            admin88_uid = None
            try:
                # رفع مؤقت لحد الطلاب (قرار مدير #275): الديمو 48/50
                # والقسم ينشئ 4 طلاب (مسار سعيد 2 + spare ‏1 + dup-one ‏1)
                # فيبلغ الذروة 52 — فالرفع إلى 60 يعطي هامشاً. نمط 0079
                # حرفياً (أدمن منصة جديد + set_account_override +
                # إلغاء بالـid والسبب في finally).
                pw_admin88 = secrets.token_urlsafe(18)
                admin88_uid = create_user_sql(
                    ref, "authz-0088-admin@teacher-app.test", pw_admin88)
                sql(ref, "insert into platform_admins (user_id) "
                         f"values ('{admin88_uid}')")
                admin88_jwt, _ = sign_in(
                    url, anon, "authz-0088-admin@teacher-app.test",
                    pw_admin88)
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/set_account_override",
                            jwt=admin88_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_kind": "limit",
                                  "p_key": "max_students",
                                  "p_value": 60,
                                  "p_reason": "authz 0088 limit probe"})
                limit88_override_id = b if isinstance(b, str) else None
                check("0088 temporary max_students raise applied",
                      s == 200 and limit88_override_id,
                      f"got {s} {str(b)[:120]}")
                def bulk_student(name, code=None, group_id=None):
                    return {"row_number": 1,
                            "student": {"name": name, "grade": None,
                                        "school": None, "phone": None,
                                        "guardian_name": None,
                                        "guardian_phone": None,
                                        "level_note": None, "paused": False},
                            "enrollments": ([{"group_id": group_id,
                                              "price_override": None,
                                              "prepaid_sessions": None}]
                                            if group_id else []),
                            "public_code": code}
                probe_rows = [bulk_student("authz 0088 probe")]
                probe_rows[0]["row_number"] = 1
                rpc_body = {"p_teacher_id": demo_teacher, "p_rows": probe_rows}
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/import_students_bulk",
                            body=rpc_body)
                check("0088 anon cannot execute import_students_bulk",
                      s in (401, 403), f"got {s}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/import_students_bulk",
                            jwt=other_jwt,
                            body=rpc_body)
                check("0088 other teacher cannot execute import_students_bulk",
                      s >= 400 and "forbidden" in json.dumps(b).lower(),
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/import_students_bulk",
                            jwt=asst_jwt,
                            body=rpc_body)
                check("0088 assistant without can_manage_students cannot execute",
                      s >= 400 and "forbidden" in json.dumps(b).lower(),
                      f"got {s} {str(b)[:120]}")
                # مجموعة اختبار بسعة 1 للمسار السعيد ثم رفض الامتلاء.
                s, b = rest(url, anon, "POST", "/rest/v1/groups",
                            jwt=demo_jwt,
                            body={"teacher_id": demo_teacher,
                                  "name": "authz 0088 group",
                                  "start_time": "16:30:00",
                                  "capacity": 1})
                # PostgREST table inserts return a list, not a single object
                # (نمط PR #60 — نفس إصلاح 0082): قراءة b كقاموس وحده
                # تُبقي group_0088 = None فيُترك صف المجموعة بلا حذف
                # (بقايا 2026-11-30: d0835db5 / c2b548f5).
                if isinstance(b, dict):
                    group_0088 = b.get("id")
                elif isinstance(b, list) and b and isinstance(b[0], dict):
                    group_0088 = b[0].get("id")
                else:
                    group_0088 = None
                check("0088 owner creates a capacity-1 test group",
                      s in (200, 201) and bool(group_0088),
                      f"got {s} {str(b)[:120]}")
                # المسار السعيد: طالبان في نداء واحد — معهما الهوية والكود.
                rows = [bulk_student("authz 0088 one", group_id=group_0088),
                        bulk_student("authz 0088 two")]
                rows[0]["row_number"] = 1
                rows[1]["row_number"] = 2
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/import_students_bulk",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher, "p_rows": rows})
                res = b.get("results") if isinstance(b, dict) else None
                check("0088 owner bulk-creates 2 students in one call",
                      s == 200 and isinstance(res, list) and len(res) == 2
                      and all(r.get("ok") for r in res)
                      and all(r.get("student_id") and r.get("public_code")
                              for r in res),
                      f"got {s} {str(b)[:160]}")
                # المجموعة الآن ممتلئة (سعة 1): صف ممتلئ يفشل وحده
                # وصف سليم في النداء نفسه ينجح — بلا طالب يتيم.
                rows = [bulk_student("authz 0088 full", group_id=group_0088),
                        bulk_student("authz 0088 spare")]
                rows[0]["row_number"] = 1
                rows[1]["row_number"] = 2
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/import_students_bulk",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher, "p_rows": rows})
                res = b.get("results") if isinstance(b, dict) else None
                check("0088 full-group row fails alone while the other succeeds",
                      s == 200 and isinstance(res, list) and len(res) == 2
                      and res[0].get("ok") is False
                      and "group_full" in str(res[0].get("error", ""))
                      and res[1].get("ok") is True,
                      f"got {s} {str(b)[:160]}")
                orphan = sql(ref, "select count(*) as n from students "
                                  f"where teacher_id = '{demo_teacher}' "
                                  "and name = 'authz 0088 full'")
                check("0088 full-group rejection leaves no orphan student row",
                      orphan and int(orphan[0].get("n", 1)) == 0, f"got {orphan}")
                # مجموعة مؤرشفة: صفها يفشل وحده بعلامة الأرشفة.
                s, b = rest(url, anon, "POST", "/rest/v1/groups",
                            jwt=demo_jwt,
                            body={"teacher_id": demo_teacher,
                                  "name": "authz 0088 archived",
                                  "start_time": "16:30:00"})
                # نفس نمط القائمة أعلاه (PostgREST يرجّع قائمة).
                if isinstance(b, dict):
                    group_arch_0088 = b.get("id")
                elif isinstance(b, list) and b and isinstance(b[0], dict):
                    group_arch_0088 = b[0].get("id")
                else:
                    group_arch_0088 = None
                check("0088 owner creates a test group to archive",
                      s in (200, 201) and bool(group_arch_0088),
                      f"got {s} {str(b)[:120]}")
                # لا تُقحم معرّفاً None في SQL أبداً ('None' → 22P02
                # يقتل التشغيلة): إن فشل الإنشاء يُترك الصف مفتوحاً
                # ويفشل فحص الأرشفة وحده بدل التحطّم.
                if group_arch_0088:
                    sql(ref, "update groups set archived_at = now() "
                             f"where id = '{group_arch_0088}'")
                rows = [bulk_student("authz 0088 arch", group_id=group_arch_0088)]
                rows[0]["row_number"] = 1
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/import_students_bulk",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher, "p_rows": rows})
                res = b.get("results") if isinstance(b, dict) else None
                check("0088 archived-group row fails alone with the archive marker",
                      s == 200 and isinstance(res, list) and len(res) == 1
                      and res[0].get("ok") is False
                      and "group_archived" in str(res[0].get("error", "")),
                      f"got {s} {str(b)[:160]}")
                # كود مكرر: الصف الثاني بالكود نفسه يفشل وحده.
                rows = [bulk_student("authz 0088 dup-one", code="AUTHZ88DUP")]
                rows[0]["row_number"] = 1
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/import_students_bulk",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher, "p_rows": rows})
                res = b.get("results") if isinstance(b, dict) else None
                check("0088 first use of a public code succeeds",
                      s == 200 and isinstance(res, list) and res
                      and res[0].get("ok") is True,
                      f"got {s} {str(b)[:160]}")
                rows = [bulk_student("authz 0088 dup-two", code="AUTHZ88DUP")]
                rows[0]["row_number"] = 1
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/import_students_bulk",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher, "p_rows": rows})
                res = b.get("results") if isinstance(b, dict) else None
                check("0088 duplicate-code row fails alone with the duplicate marker",
                      s == 200 and isinstance(res, list) and len(res) == 1
                      and res[0].get("ok") is False
                      and "duplicate_code" in str(res[0].get("error", "")),
                      f"got {s} {str(b)[:160]}")
            except Exception as exc:
                # حارس عزل المقطع (قرار #266 (أ) — نفس 0082).
                check("0088 section crashed",
                      False, f"unexpected error: {exc!r}")
            finally:
                # إلغاء الرفع المؤقت + حذف أدمنه (نمط 0079): الحذف
                # بالـid وبالسبب المميّز للمقطع.
                if limit88_override_id:
                    sql(ref, "delete from account_overrides "
                             f"where id = '{limit88_override_id}'")
                sql(ref, "delete from account_overrides "
                         f"where teacher_id = '{demo_teacher}' "
                         "and reason = 'authz 0088 limit probe'")
                if admin88_uid:
                    sql(ref, "delete from auth.users "
                             f"where id = '{admin88_uid}'")
                sql(ref, "delete from students "
                         f"where teacher_id = '{demo_teacher}' "
                         "and name like 'authz 0088%'")
                # حذف المجموعات بالاسم أيضاً لا بالمُعرّف وحده: تشغيلة
                # ماتت قبل التقاط المُعرّف تترك مجموعة لا يصلها حذف
                # المُعرّف (بقايا 2026-11-30) — والاسم علامة تجهيزة
                # السويت وحدها.
                sql(ref, "delete from groups "
                         f"where teacher_id = '{demo_teacher}' "
                         "and name like 'authz 0088%'")
                left = sql(ref, "select (select count(*) from students "
                                f"where teacher_id = '{demo_teacher}' "
                                "and name like 'authz 0088%') as st, "
                                "(select count(*) from groups "
                                f"where teacher_id = '{demo_teacher}' "
                                "and name like 'authz 0088%') as gr, "
                                "(select count(*) from account_overrides "
                                f"where teacher_id = '{demo_teacher}' "
                                "and reason = 'authz 0088 limit probe') as ov")
                check("0088 fixtures cleaned + demo state restored",
                      left and int(left[0]["st"]) == 0
                      and int(left[0]["gr"]) == 0
                      and int(left[0]["ov"]) == 0, f"got {left}")
        # ---------- ANNOUNCEMENTS + TICKETS (0065 — T17/T23 الخطوة 8) ----------
        # ⚠️ المهاجرة 0065 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود الجدول أولاً: إن
        # غاب يطبع تخطياً موثقاً (لا فشل — الغياب هو الحالة المتوقعة حتى
        # البوابة)، وبعد التطبيق يشتغل كاملاً تلقائياً في نفس التشغيلة.
        # الغرض: الإعلان يُنشر من الأدمن ويُقرأ من أي مدرس عبر RPC
        # وحده (بلا قراءة جدول مباشرة)؛ التذكرة ملك حسابها — مدرس آخر
        # لا يراها ولا يرد عليها؛ الرد يقلب الحالة (أدمن →
        # waiting_teacher، مدرس → in_progress)؛ والمغلقة ترفض أي رد.
        # كل ما يُنشأ هنا يُلغى وينظَّف في finally؛ باقة الديمو نفسها
        # لا تتغير إطلاقاً.
        print("ANNOUNCEMENTS + TICKETS (0065):")
        at_probe = sql(ref, "select to_regclass('public.support_tickets') as t")
        if not at_probe or not at_probe[0].get("t"):
            print("  SKIP 0065 live section — migration 0065 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate — docs/PLATFORM-ADMIN-ANNOUNCEMENTS-TICKETS.md)")
        else:
            pw_at_admin = secrets.token_urlsafe(18)
            at_admin_uid = create_user_sql(
                ref, "authz-at-admin@teacher-app.test", pw_at_admin)
            at_ann_id = None
            at_ticket_id = None
            try:
                at_admin_jwt, _ = sign_in(
                    url, anon, "authz-at-admin@teacher-app.test", pw_at_admin)
                sql(ref, "insert into platform_admins (user_id, note) values "
                         f"('{at_admin_uid}', 'authz announcements fixture')")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_announcement_publish",
                            jwt=demo_jwt,
                            body={"p_title": "authz spoof",
                                  "p_body": "spoof",
                                  "p_kind": "general"})
                check("a teacher cannot publish an announcement",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_announcement_publish",
                            jwt=at_admin_jwt,
                            body={"p_title": "authz announcement",
                                  "p_body": "authz fixture body",
                                  "p_kind": "update"})
                at_ann_id = b if isinstance(b, str) and b else None
                check("admin publishes an announcement",
                      s == 200 and at_ann_id, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_announcements_for_me",
                            jwt=demo_jwt,
                            body={})
                check("a teacher reads the published announcement via RPC",
                      s == 200 and isinstance(b, list)
                      and any(isinstance(x, dict)
                              and x.get("id") == at_ann_id for x in b),
                      f"got {s} {str(b)[:160]}")
                s, b = rest(url, anon, "GET",
                            "/rest/v1/platform_announcements?select=id",
                            jwt=demo_jwt)
                check("a teacher reads NO announcement rows directly",
                      s == 200 and b == [], f"got {s} {str(b)[:80]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/submit_support_ticket",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_subject": "authz ticket",
                                  "p_body": "authz fixture body"})
                at_ticket_id = (b.get("id") if isinstance(b, dict) else None)
                check("a teacher opens a support ticket",
                      s == 200 and at_ticket_id, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/support_ticket_thread",
                            jwt=other_jwt,
                            body={"p_ticket_id": at_ticket_id})
                check("another teacher cannot read the ticket thread",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/reply_support_ticket",
                            jwt=at_admin_jwt,
                            body={"p_ticket_id": at_ticket_id,
                                  "p_body": "admin reply"})
                check("admin reply flips status to waiting_teacher",
                      s == 200 and isinstance(b, dict)
                      and b.get("status") == "waiting_teacher"
                      and b.get("author_kind") == "admin",
                      f"got {s} {str(b)[:160]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/reply_support_ticket",
                            jwt=demo_jwt,
                            body={"p_ticket_id": at_ticket_id,
                                  "p_body": "teacher reply"})
                check("teacher reply flips status to in_progress",
                      s == 200 and isinstance(b, dict)
                      and b.get("status") == "in_progress"
                      and b.get("author_kind") == "teacher",
                      f"got {s} {str(b)[:160]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/set_ticket_status",
                            jwt=at_admin_jwt,
                            body={"p_ticket_id": at_ticket_id,
                                  "p_status": "closed"})
                check("admin closes the ticket",
                      s == 200 and isinstance(b, dict)
                      and b.get("status") == "closed",
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/reply_support_ticket",
                            jwt=demo_jwt,
                            body={"p_ticket_id": at_ticket_id,
                                  "p_body": "too late"})
                check("a reply to a closed ticket is rejected",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_announcement_delete",
                            jwt=at_admin_jwt,
                            body={"p_id": at_ann_id})
                check("admin deletes the announcement",
                      s == 200 and b is True, f"got {s} {str(b)[:120]}")
                audit = sql(ref, "select action, count(*) as c "
                                 "from platform_audit_log "
                                 "where action in ('announcement_published', "
                                 "'announcement_deleted', 'ticket_status_changed') "
                                 "and (details->>'announcement_id' = "
                                 f"'{at_ann_id}' or details->>'ticket_id' = "
                                 f"'{at_ticket_id}') "
                                 "group by action order by action")
                acts = {r["action"]: int(r["c"]) for r in audit}
                check("announcement publish/delete + ticket close left audit rows",
                      acts.get("announcement_published", 0) >= 1
                      and acts.get("announcement_deleted", 0) >= 1
                      and acts.get("ticket_status_changed", 0) >= 1,
                      f"got {acts}")
            finally:
                if at_ann_id:
                    sql(ref, "delete from platform_announcements "
                             f"where id = '{at_ann_id}'")
                if at_ticket_id:
                    sql(ref, "delete from support_tickets "
                             f"where id = '{at_ticket_id}'")
                sql(ref, "delete from platform_audit_log "
                         "where action in ('announcement_published', "
                         "'announcement_deleted', 'ticket_status_changed') "
                         "and (details->>'announcement_id' = "
                         f"'{at_ann_id}' or details->>'ticket_id' = "
                         f"'{at_ticket_id}')")
                sql(ref, "delete from auth.users "
                         f"where id = '{at_admin_uid}'")
                left = sql(ref, "select "
                                "(select count(*) from platform_announcements "
                                f"where id = '{at_ann_id}') as ann, "
                                "(select count(*) from support_tickets "
                                f"where id = '{at_ticket_id}') as tk, "
                                "(select count(*) from platform_admins "
                                f"where user_id = '{at_admin_uid}') as pa")
                check("0065 fixtures cleaned",
                      left and int(left[0]["ann"]) == 0
                      and int(left[0]["tk"]) == 0
                      and int(left[0]["pa"]) == 0, f"got {left}")

        # ---------- ANNOUNCEMENT READS (0118 — إقرار قراءة الإعلانات) ----------
        # ⚠️ المهاجرة 0118 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود الجدول أولاً: إن
        # غاب يطبع تخطياً موثقاً (لا فشل — الغياب هو الحالة المتوقعة حتى
        # البوابة)، وبعد التطبيق يشتغل كاملاً تلقائياً في نفس التشغيلة.
        # الغرض: الإقرار على مستوى الحساب لا المستخدم — المدرس يُقرّ
        # لحساباته هو فقط (الدالة بلا معامل حساب أصلاً فلا إقرار نيابةً
        # عن الغير)، والتكرار لا يضيف صفوفاً، والإدراج المباشر باسم
        # حساب آخر ترفضه RLS، وعدّادات القراءة للأدمن وحده.
        # كل ما يُنشأ هنا يُحذف في finally (حذف الإعلان يكفي — الإقرارات
        # تذهب cascade)؛ باقة الديمو نفسها لا تتغير إطلاقاً.
        print("ANNOUNCEMENT READS (0118):")
        ar_probe = sql(ref, "select to_regclass('public.platform_announcement_reads') as t")
        if not ar_probe or not ar_probe[0].get("t"):
            print("  SKIP 0118 live section — migration 0118 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate — docs/PLATFORM-ADMIN-ANNOUNCEMENTS-TICKETS.md)")
        else:
            pw_ar_admin = secrets.token_urlsafe(18)
            ar_admin_uid = create_user_sql(
                ref, "authz-ar-admin@teacher-app.test", pw_ar_admin)
            ar_ann_id = None
            try:
                ar_admin_jwt, _ = sign_in(
                    url, anon, "authz-ar-admin@teacher-app.test", pw_ar_admin)
                sql(ref, "insert into platform_admins (user_id, note) values "
                         f"('{ar_admin_uid}', 'authz announcement-reads fixture')")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_announcement_publish",
                            jwt=ar_admin_jwt,
                            body={"p_title": "authz reads announcement",
                                  "p_body": "authz fixture body",
                                  "p_kind": "general"})
                ar_ann_id = b if isinstance(b, str) and b else None
                check("admin publishes the reads-fixture announcement",
                      s == 200 and ar_ann_id, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/mark_announcement_read",
                            jwt=demo_jwt,
                            body={"p_announcement_id": ar_ann_id})
                check("a teacher acknowledges reading the announcement",
                      s == 200 and b is True, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/mark_announcement_read",
                            jwt=demo_jwt,
                            body={"p_announcement_id": ar_ann_id})
                rows = sql(ref, "select count(*) as c "
                                "from platform_announcement_reads "
                                f"where announcement_id = '{ar_ann_id}' "
                                f"and teacher_id = '{demo_teacher}'")
                check("re-acknowledging is idempotent (still one row)",
                      s == 200 and rows and int(rows[0]["c"]) == 1,
                      f"got {s} rows={rows}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/mark_announcement_read",
                            jwt=other_jwt,
                            body={"p_announcement_id": ar_ann_id})
                rows = sql(ref, "select teacher_id, count(*) as c "
                                "from platform_announcement_reads "
                                f"where announcement_id = '{ar_ann_id}' "
                                "group by teacher_id")
                by_teacher = {r["teacher_id"]: int(r["c"]) for r in rows}
                check("another teacher's ack lands on HIS workspace only "
                      "(cannot ack as teacher A)",
                      s == 200 and by_teacher.get(demo_teacher) == 1
                      and by_teacher.get(other_teacher_id) == 1
                      and len(by_teacher) == 2,
                      f"got {s} by_teacher={by_teacher}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/platform_announcement_reads",
                            jwt=other_jwt,
                            body={"announcement_id": ar_ann_id,
                                  "teacher_id": demo_teacher,
                                  "user_id": other_uid})
                check("a direct insert acking as another teacher is refused",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "GET",
                            "/rest/v1/platform_announcement_reads"
                            f"?select=teacher_id&announcement_id=eq.{ar_ann_id}",
                            jwt=other_jwt)
                check("a teacher reads only his own ack rows directly",
                      s == 200 and isinstance(b, list) and len(b) == 1
                      and b[0].get("teacher_id") == other_teacher_id,
                      f"got {s} {str(b)[:160]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_announcement_stats",
                            jwt=demo_jwt, body={})
                check("a teacher cannot read announcement read-stats",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_announcement_stats",
                            jwt=ar_admin_jwt, body={})
                stat_row = None
                if isinstance(b, dict) and isinstance(b.get("announcements"), list):
                    stat_row = next(
                        (x for x in b["announcements"]
                         if isinstance(x, dict)
                         and x.get("announcement_id") == ar_ann_id), None)
                check("admin stats show both acks + a teacher denominator",
                      s == 200 and stat_row is not None
                      and int(stat_row.get("reads_count", 0)) == 2
                      and int(b.get("total_teachers", 0)) >= 2,
                      f"got {s} {str(b)[:200]}")
            finally:
                if ar_ann_id:
                    sql(ref, "delete from platform_announcements "
                             f"where id = '{ar_ann_id}'")
                sql(ref, "delete from platform_audit_log "
                         "where action = 'announcement_published' "
                         f"and details->>'announcement_id' = '{ar_ann_id}'")
                sql(ref, "delete from auth.users "
                         f"where id = '{ar_admin_uid}'")
                left = sql(ref, "select "
                                "(select count(*) from platform_announcement_reads "
                                f"where announcement_id = '{ar_ann_id}') as rd, "
                                "(select count(*) from platform_admins "
                                f"where user_id = '{ar_admin_uid}') as pa")
                check("0118 fixtures cleaned",
                      left and int(left[0]["rd"]) == 0
                      and int(left[0]["pa"]) == 0, f"got {left}")

        # ---------- AUDIT INTEGRATION (0066 — T23 الخطوة 6) ----------
        # ⚠️ المهاجرة 0066 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود الدوال أولاً: إن
        # غابت يطبع تخطياً موثقاً (لا فشل — الغياب هو الحالة المتوقعة حتى
        # البوابة)، وبعد التطبيق يشتغل كاملاً تلقائياً في نفس التشغيلة.
        # الغرض: سجل التدقيق كامل — إضافة/حذف السماح وقلب قفل التسجيل
        # ملاحظة: platform_allowlist_add تأخذ (p_email, p_phone,
        # p_note default null) — فـp_phone بلا افتراضي ويجب تمريره
        # (null لإدخال بريد فقط) وإلا يرجع PostgREST ‏404 PGRST202.
        # عبر RPCs موثّقة تكتب سطراً لكل فعل، وقراءة السجل للأدمن فقط
        # بمرشّحاتها، والتزوير باسم أدمن آخر مرفوض (الإدراج المباشر
        # باسمه غير اسمه). حالة التسجيل (مفتوح/مقفول) تُقرأ قبل أي لمس
        # وتُستعاد حرفياً في finally؛ صفوف السماح الاستكشافية تُحذف.
        print("AUDIT INTEGRATION (0066):")
        audit_probe = sql(ref, "select to_regprocedure("
                               "'public.platform_audit_log_list(int, int, uuid, text)') as f")
        if not audit_probe or not audit_probe[0].get("f"):
            print("  SKIP 0066 live section — migration 0066 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate — docs/PLATFORM-ADMIN-AUDIT.md)")
        else:
            pw_audit_admin = secrets.token_urlsafe(18)
            audit_admin_uid = create_user_sql(
                ref, "authz-audit-admin@teacher-app.test", pw_audit_admin)
            orig_open = sql(ref, "select (value)::text = 'true' as open "
                                 "from platform_settings "
                                 "where key = 'registration_open'")
            orig_open_val = bool(orig_open[0]["open"]) if orig_open else True
            try:
                audit_admin_jwt, _ = sign_in(
                    url, anon, "authz-audit-admin@teacher-app.test", pw_audit_admin)
                sql(ref, "insert into platform_admins (user_id, note) values "
                         f"('{audit_admin_uid}', 'authz audit fixture')")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_audit_log_list",
                            jwt=demo_jwt,
                            body={})
                check("a teacher cannot list the platform audit log",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_audit_log_list",
                            jwt=audit_admin_jwt,
                            body={})
                check("admin lists the audit log (object with rows+total)",
                      s == 200 and isinstance(b, dict)
                      and isinstance(b.get("rows"), list)
                      and isinstance(b.get("total"), int),
                      f"got {s} {str(b)[:160]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_allowlist_add",
                            jwt=demo_jwt,
                            body={"p_email": "authz-audit@teacher-app.test",
                                  "p_phone": None})
                check("a teacher cannot add an allowlist entry",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_allowlist_add",
                            jwt=audit_admin_jwt,
                            body={"p_email": "authz-audit@teacher-app.test",
                                  "p_phone": None,
                                  "p_note": "authz fixture"})
                allow_id = b if isinstance(b, str) and b else None
                check("admin adds an allowlist entry via the audited RPC",
                      s == 200 and allow_id, f"got {s} {str(b)[:120]}")
                audit = sql(ref, "select count(*) as c "
                                 "from platform_audit_log "
                                 "where action = 'allowlist_added' "
                                 "and details ->> 'email' = "
                                 "'authz-audit@teacher-app.test'")
                check("the allowlist add wrote one audit row",
                      audit and int(audit[0]["c"]) == 1, f"got {audit}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_set_registration_open",
                            jwt=demo_jwt,
                            body={"p_open": not orig_open_val})
                check("a teacher cannot flip the registration lock",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_set_registration_open",
                            jwt=audit_admin_jwt,
                            body={"p_open": not orig_open_val,
                                  "p_reason": "authz fixture"})
                check("admin flips the registration lock",
                      s == 200 and b == (not orig_open_val),
                      f"got {s} {str(b)[:120]}")
                flipped = sql(ref, "select (value)::text = 'true' as open "
                                   "from platform_settings "
                                   "where key = 'registration_open'")
                check("the flip landed in platform_settings",
                      flipped and bool(flipped[0]["open"]) == (not orig_open_val),
                      f"got {flipped}")
                audit = sql(ref, "select count(*) as c "
                                 "from platform_audit_log "
                                 "where action = 'registration_open_changed'")
                check("the flip wrote a platform audit row",
                      audit and int(audit[0]["c"]) >= 1, f"got {audit}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_audit_log_list",
                            jwt=audit_admin_jwt,
                            body={"p_action": "allowlist_added"})
                check("audit list filters by action",
                      s == 200 and isinstance(b, dict)
                      and all(r.get("action") == "allowlist_added"
                              for r in (b.get("rows") or [])),
                      f"got {s} {str(b)[:160]}")
                # تزوير: إدراج مباشر في السجل باسم أدمن آخر (admin_user_id
                # ≠ auth.uid()) — سياسة الإدراج ترفضه، فلا سطر بلا فاعل.
                s, b = rest(url, anon, "POST",
                            "/rest/v1/platform_audit_log",
                            jwt=audit_admin_jwt,
                            body={"admin_user_id": demo_teacher,
                                  "action": "spoofed",
                                  "details": {}})
                check("a spoofed audit insert under another admin is rejected",
                      s >= 400, f"got {s} {str(b)[:120]}")
                if allow_id:
                    s, b = rest(url, anon, "POST",
                                "/rest/v1/rpc/platform_allowlist_remove",
                                jwt=audit_admin_jwt,
                                body={"p_allowlist_id": allow_id})
                    check("admin removes the allowlist entry via the audited RPC",
                          s == 200 and b == allow_id,
                          f"got {s} {str(b)[:120]}")
                    audit = sql(ref, "select count(*) as c "
                                     "from platform_audit_log "
                                     "where action = 'allowlist_removed' "
                                     "and details ->> 'allowlist_id' = "
                                     f"'{allow_id}'")
                    check("the allowlist remove wrote one audit row",
                          audit and int(audit[0]["c"]) == 1, f"got {audit}")
            finally:
                sql(ref, "update platform_settings set value = "
                         f"'{str(orig_open_val).lower()}'::jsonb, "
                         "updated_at = now() where key = 'registration_open'")
                sql(ref, "delete from teacher_allowlist "
                         "where email = 'authz-audit@teacher-app.test'")
                sql(ref, "delete from platform_audit_log "
                         "where action in ('allowlist_added', "
                         "'allowlist_removed', 'registration_open_changed') "
                         "and details ->> 'email' = "
                         "'authz-audit@teacher-app.test'")
                sql(ref, "delete from platform_audit_log "
                         "where action = 'registration_open_changed' "
                         "and details ->> 'reason' = 'authz fixture'")
                sql(ref, "delete from auth.users "
                         f"where id = '{audit_admin_uid}'")
                left = sql(ref, "select "
                                "(select count(*) from platform_admins "
                                f"where user_id = '{audit_admin_uid}') as pa, "
                                "(select count(*) from teacher_allowlist "
                                "where email = 'authz-audit@teacher-app.test') as al, "
                                "(select (value)::text = 'true' from platform_settings "
                                "where key = 'registration_open') as open")
                check("0066 fixtures cleaned + registration lock restored",
                      left and int(left[0]["pa"]) == 0
                      and int(left[0]["al"]) == 0
                      and bool(left[0]["open"]) == orig_open_val,
                      f"got {left}")

        # ---------- PLATFORM ADMIN MFA GUARD (0067 — T23 التحقق بخطوتين) ----------
        # ⚠️ المهاجرة 0067 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود الحارس وجدول
        # platform_admins أولاً: إن غابا يطبع تخطياً موثقاً (لا فشل —
        # الغياب هو الحالة المتوقعة حتى البوابة)، وبعد التطبيق يشتغل
        # كاملاً تلقائياً في نفس التشغيلة.
        # الغرض: حارس aal2 خادمياً — my_platform_admin_aal2() ترجع true
        # فقط لجلسة أدمن بـ aal2، وfalse لغيرها. الاختبار الإيجابي
        # الكامل يسجّل TOTP حقيقياً عبر GoTrue (enroll → TOTP بايثون
        # خالص RFC 6238 → challenge+verify) ثم ينادي الـ RPC بالـ JWT
        # الجديد. إن كان MFA نفسه غير مفعّل في إعدادات المشروع (خطوة
        # لوحة تحكم يدوية، لا مهاجرة) فالتدفق الإيجابي يُتخطى بتوثيق
        # بينما تبقى الفحوصات السلبية (aal1 → false) دليلاً على الحارس.
        print("PLATFORM ADMIN MFA GUARD (0067):")
        mfa_probe = sql(ref, "select to_regprocedure(\n"
                              "'public.platform_admin_aal2()') as f")
        mfa_admin_table = sql(ref, "select to_regclass(\n"
                                    "'public.platform_admins') as t")
        if (not mfa_probe or not mfa_probe[0].get("f")
                or not mfa_admin_table or not mfa_admin_table[0].get("t")):
            print("  SKIP 0067 live section — migration 0067 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate)")
        else:
            pw_mfa_admin = secrets.token_urlsafe(18)
            mfa_admin_uid = create_user_sql(
                ref, "authz-mfa-admin@teacher-app.test", pw_mfa_admin)
            try:
                mfa_admin_jwt, _ = sign_in(
                    url, anon, "authz-mfa-admin@teacher-app.test",
                    pw_mfa_admin)
                sql(ref, "insert into platform_admins (user_id, note) values "
                         f"('{mfa_admin_uid}', 'authz mfa fixture')")
                # سلبية (1): أدمن بجلسة aal1 (كلمة سر فقط) → false.
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/my_platform_admin_aal2",
                            jwt=mfa_admin_jwt, body={})
                check("an aal1 admin gets false from my_platform_admin_aal2",
                      s == 200 and b is False, f"got {s} {str(b)[:120]}")
                # سلبية (2): مدرس بـ aal1 → false.
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/my_platform_admin_aal2",
                            jwt=demo_jwt, body={})
                check("a teacher (aal1) gets false from my_platform_admin_aal2",
                      s == 200 and b is False, f"got {s} {str(b)[:120]}")
                # سلبية (3): بلا JWT (دور anon بلا تنفيذ على الدالة) →
                # رفض (401/403/404 حسب إخفاء PostgREST للدالة).
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/my_platform_admin_aal2",
                            jwt=None, body={})
                check("anonymous cannot call my_platform_admin_aal2",
                      s in (401, 403, 404), f"got {s} {str(b)[:120]}")
                # إيجابية: تسجيل TOTP حقيقي عبر GoTrue.
                s, b = rest(url, anon, "POST", "/auth/v1/factors",
                            jwt=mfa_admin_jwt,
                            body={"friendly_name": "authz mfa probe",
                                  "factor_type": "totp",
                                  "issuer": "Mister"})
                if s != 200 and "mfa" in str(b).lower():
                    print("  SKIP 0067 positive flow — MFA is not enabled on "
                          "the Supabase project yet (enable it in the "
                          "dashboard: Authentication → MFA) — the negatives "
                          "above still prove the aal2 guard")
                else:
                    check("TOTP factor enrolls for the fixture admin",
                          s == 200 and isinstance(b, dict) and b.get("id")
                          and isinstance(b.get("totp"), dict)
                          and b["totp"].get("secret"),
                          f"got {s} {str(b)[:160]}")
                    if s == 200:
                        factor_id = b["id"]
                        secret = b["totp"]["secret"]
                        aal2_jwt = None
                        last_mfa_err = "no attempt made"
                        for _ in range(3):
                            # الكود يُحسب بعد نجاح التحدي مباشرة
                            # (لا قبله) حتى لا تنتهي نافذة الـ30 ثانية
                            # بين الحساب والتحقق؛ وفشل التحدي يعيد
                            # المحاولة بدل قطع الحلقة.
                            s, b = rest(
                                url, anon, "POST",
                                f"/auth/v1/factors/{factor_id}/challenge",
                                jwt=mfa_admin_jwt, body={})
                            if s != 200 or not isinstance(b, dict) \
                                    or not b.get("id"):
                                last_mfa_err = (
                                    f"challenge failed: got {s} "
                                    f"{str(b)[:120]}")
                                time.sleep(1)
                                continue
                            code = totp_code(secret)
                            s, b = rest(
                                url, anon, "POST",
                                f"/auth/v1/factors/{factor_id}/verify",
                                jwt=mfa_admin_jwt,
                                body={"challenge_id": b["id"],
                                      "code": code})
                            if s == 200 and isinstance(b, dict) \
                                    and b.get("access_token"):
                                aal2_jwt = b["access_token"]
                                break
                            last_mfa_err = (
                                f"verify failed: got {s} "
                                f"{str(b)[:120]}")
                            time.sleep(1)
                        check("TOTP challenge+verify promotes the session to aal2",
                              bool(aal2_jwt),
                              f"no aal2 token after 3 attempts "
                              f"({last_mfa_err})")
                        if aal2_jwt:
                            s, b = rest(url, anon, "POST",
                                        "/rest/v1/rpc/my_platform_admin_aal2",
                                        jwt=aal2_jwt, body={})
                            check("an aal2 admin gets true from my_platform_admin_aal2",
                                  s == 200 and b is True,
                                  f"got {s} {str(b)[:120]}")
            finally:
                sql(ref, "delete from platform_admins "
                         f"where user_id = '{mfa_admin_uid}'")
                sql(ref, "delete from auth.users "
                         f"where id = '{mfa_admin_uid}'")
                left = sql(ref, "select "
                                "(select count(*) from platform_admins "
                                f"where user_id = '{mfa_admin_uid}') as pa, "
                                "(select count(*) from auth.users "
                                f"where id = '{mfa_admin_uid}') as u")
                check("0067 fixtures cleaned + demo state restored",
                      left and int(left[0]["pa"]) == 0
                      and int(left[0]["u"]) == 0, f"got {left}")

        # ---------- NEW-DEVICE ALERTS (0068 — T23 تنبيهات الأجهزة الجديدة) ----------
        # ⚠️ المهاجرة 0068 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود الجدول أولاً: إن
        # غاب يطبع تخطياً موثقاً (لا فشل — الغياب هو الحالة المتوقعة حتى
        # البوابة)، وبعد التطبيق يشتغل كاملاً تلقائياً في نفس التشغيلة.
        # الغرض: تسجيل جهاز الأدمن ببصمة SHA-256 (upsert + is_new) +
        # قائمة أجهزته + توثيق/إلغاء — كلها بحارس is_platform_admin().
        print("NEW-DEVICE ALERTS (0068):")
        dev_probe = sql(ref, "select to_regclass('public.platform_admin_devices') as t")
        if not dev_probe or not dev_probe[0].get("t"):
            print("  SKIP 0068 live section — migration 0068 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate — docs/PLATFORM-ADMIN-DEVICE-ALERTS.md)")
        else:
            pw_dev_admin = secrets.token_urlsafe(18)
            dev_admin_uid = create_user_sql(
                ref, "authz-dev-admin@teacher-app.test", pw_dev_admin)
            dev_id = None
            try:
                dev_admin_jwt, _ = sign_in(
                    url, anon, "authz-dev-admin@teacher-app.test",
                    pw_dev_admin)
                sql(ref, "insert into platform_admins (user_id, note) values "
                         f"('{dev_admin_uid}', 'authz devices fixture')")
                dev_hash = "b" * 64
                # سلبيات: المدرّس والمجهول لا يسجلان جهازاً ولا يقرآن قائمة
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/register_platform_device",
                            jwt=demo_jwt,
                            body={"p_device_hash": dev_hash, "p_label": "chrome / windows"})
                check("a teacher cannot register a device",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/register_platform_device",
                            body={"p_device_hash": dev_hash, "p_label": "chrome / windows"})
                check("anon cannot register a device",
                      s in (401, 403, 404), f"got {s}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/list_platform_devices",
                            jwt=demo_jwt)
                check("a teacher lists no devices (empty, not an error)",
                      s == 200 and b == [], f"got {s} {str(b)[:80]}")
                # هاش مشوه يُرفض من الضابط نفسه
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/register_platform_device",
                            jwt=dev_admin_jwt,
                            body={"p_device_hash": "not-a-hash", "p_label": "x"})
                check("a malformed device hash is rejected",
                      s >= 400, f"got {s} {str(b)[:120]}")
                # إيجابية: أول تسجيل is_new=true، والثاني is_new=false
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/register_platform_device",
                            jwt=dev_admin_jwt,
                            body={"p_device_hash": dev_hash, "p_label": "chrome / windows"})
                dev_row = b[0] if isinstance(b, list) and b else None
                dev_id = dev_row.get("device_id") if dev_row else None
                check("admin registers a device (is_new=true)",
                      s == 200 and dev_row and dev_row.get("is_new") is True and dev_id,
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/register_platform_device",
                            jwt=dev_admin_jwt,
                            body={"p_device_hash": dev_hash, "p_label": "chrome / windows"})
                check("re-registering the same device is not new",
                      s == 200 and isinstance(b, list) and b
                      and b[0].get("is_new") is False,
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/list_platform_devices",
                            jwt=dev_admin_jwt)
                check("admin lists exactly one device",
                      s == 200 and isinstance(b, list) and len(b) == 1
                      and b[0].get("device_hash") == dev_hash,
                      f"got {s} {str(b)[:120]}")
                # توثيق ثم إلغاء
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/trust_platform_device",
                            jwt=dev_admin_jwt,
                            body={"p_device_id": dev_id})
                check("admin trusts the device",
                      s == 200 and b is True, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/list_platform_devices",
                            jwt=dev_admin_jwt)
                check("the device shows trusted after trust",
                      s == 200 and isinstance(b, list) and b
                      and b[0].get("trusted") is True,
                      f"got {s} {str(b)[:120]}")
                # جهاز غير موجود: التوثيق يرجع null لا true
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/trust_platform_device",
                            jwt=dev_admin_jwt,
                            body={"p_device_id": str(uuid.uuid4())})
                check("trusting an unknown device returns null, not true",
                      s == 200 and b is None, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/revoke_platform_device",
                            jwt=dev_admin_jwt,
                            body={"p_device_id": dev_id})
                check("admin revokes the device",
                      s == 200 and b is True, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/list_platform_devices",
                            jwt=dev_admin_jwt)
                check("the device list is empty after revoke",
                      s == 200 and b == [], f"got {s} {str(b)[:80]}")
                dev_id = None
                # التدقيق (0066): إن كانت log_platform_audit مطبّقة، فحدث
                # device_new يصل سجل التدقيق عبر نفس النداء الذي تستخدمه
                # الواجهة — وإلا يُتخطى بتوثيق (الترتيب عند البوابة 0066 ثم 0068).
                audit_probe = sql(ref, "select to_regprocedure("
                                       "'public.log_platform_audit(text, uuid, jsonb)') as f")
                if not audit_probe or not audit_probe[0].get("f"):
                    print("  SKIP 0068 audit check — log_platform_audit (0066) "
                          "not applied yet (expected until the freeze gate)")
                else:
                    s, b = rest(url, anon, "POST",
                                "/rest/v1/rpc/log_platform_audit",
                                jwt=dev_admin_jwt,
                                body={"p_action": "device_new",
                                      "p_target_teacher_id": None,
                                      "p_details": {"device_label": "chrome / windows",
                                                    "device_hash_prefix": "bbbbbbbb"}})
                    check("device_new audit event lands via log_platform_audit",
                          s == 200 and isinstance(b, str) and b,
                          f"got {s} {str(b)[:120]}")
                    audit = sql(ref, "select count(*) as c from platform_audit_log "
                                     "where action = 'device_new' "
                                     "and details->>'device_label' = 'chrome / windows'")
                    check("the device_new row is in platform_audit_log",
                          audit and int(audit[0]["c"]) >= 1, f"got {audit}")
            finally:
                sql(ref, "delete from platform_admin_devices "
                         f"where user_id = '{dev_admin_uid}'")
                sql(ref, "delete from platform_audit_log "
                         "where action = 'device_new' "
                         "and details->>'device_label' = 'chrome / windows'")
                sql(ref, "delete from auth.users "
                         f"where id = '{dev_admin_uid}'")
                left = sql(ref, "select "
                                "(select count(*) from platform_admin_devices "
                                f"where user_id = '{dev_admin_uid}') as dv, "
                                "(select count(*) from platform_admins "
                                f"where user_id = '{dev_admin_uid}') as pa, "
                                "(select count(*) from platform_audit_log "
                                "where action = 'device_new' "
                                "and details->>'device_label' = 'chrome / windows') as au")
                check("0068 fixtures cleaned",
                      left and int(left[0]["dv"]) == 0
                      and int(left[0]["pa"]) == 0
                      and int(left[0]["au"]) == 0, f"got {left}")

        # ---------- SOFT ACCOUNT DELETE (0075 — F1 من اختبار سند) ----------
        # ⚠️ المهاجرة 0075 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود عمود
        # teachers.deleted_at أولاً: إن غاب يطبع تخطياً موثقاً (لا فشل —
        # الغياب هو الحالة المتوقعة حتى البوابة)، وبعد التطبيق يشتغل
        # كاملاً تلقائياً في نفس التشغيلة.
        # الغرض: حذف الحساب صار ناعماً وبحجة تأكيد خادمية — بلا تأكيد
        # مطابق لبريد الحساب يُرفض النداء قبل أي تغيير، وبالتأكيد
        # الصحيح يُعلَّم الحساب محذوفاً (البيانات تبقى)، تُقطع جلساته،
        # ويُحظر دخوله من جديد، ونداء ثانٍ يُرفض بـ already deleted.
        print("SOFT ACCOUNT DELETE (0075):")
        del_probe = sql(ref, "select 1 as x from information_schema.columns "
                             "where table_schema = 'public' "
                             "and table_name = 'teachers' "
                             "and column_name = 'deleted_at'")
        if not del_probe:
            print("  SKIP 0075 live section — migration 0075 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate)")
        else:
            pw_del = secrets.token_urlsafe(18)
            del_uid = create_user_sql(
                ref, "authz-softdel@teacher-app.test", pw_del)
            try:
                sql(ref, "insert into teachers (id, owner_user_id, "
                         "display_name) values "
                         f"('{del_uid}', '{del_uid}', 'authz softdel fixture')")
                del_jwt, _ = sign_in(
                    url, anon, "authz-softdel@teacher-app.test", pw_del)
                # (1) بلا حجة تأكيد أصلاً → رفض (لا مسار حذف بلا تأكيد).
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/delete_my_teacher_account",
                            jwt=del_jwt, body={})
                # بلا تأكيد يُرفض قبل أي تغيير: إما 400 برسالة
                # 'confirmation mismatch'، أو 404 PGRST202 لأن
                # التوقيع (p_confirmation text) بلا وسيط — فلا يوجد
                # overload بلا وسائط أصلاً.
                check("0075 delete without confirmation is rejected",
                      s in (400, 404) and ("confirmation" in str(b)
                                           or "p_confirmation" in str(b)
                                           or (isinstance(b, dict)
                                               and b.get("code") == "PGRST202")),
                      f"got {s} {str(b)[:140]}")
                # (2) تأكيد خاطئ → 'confirmation mismatch' ولا شيء يتغير.
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/delete_my_teacher_account",
                            jwt=del_jwt,
                            body={"p_confirmation": "wrong@example.com"})
                check("0075 wrong confirmation is rejected",
                      s == 400 and "confirmation mismatch" in str(b),
                      f"got {s} {str(b)[:140]}")
                row = sql(ref, "select deleted_at from teachers "
                               f"where id = '{del_uid}'")
                check("0075 rejected calls leave the account untouched",
                      row and row[0]["deleted_at"] is None,
                      f"got {row}")
                # (3) التأكيد الصحيح (بريد الحساب نفسه) → حذف ناعم.
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/delete_my_teacher_account",
                            jwt=del_jwt,
                            body={"p_confirmation":
                                  "authz-softdel@teacher-app.test"})
                check("0075 confirmed delete soft-deletes",
                      s == 200 and isinstance(b, dict)
                      and b.get("soft_deleted") is True,
                      f"got {s} {str(b)[:140]}")
                row = sql(ref, "select deleted_at from teachers "
                               f"where id = '{del_uid}'")
                check("0075 teacher row is retained with deleted_at set",
                      row and row[0]["deleted_at"] is not None,
                      f"got {row}")
                # (4) الدخول من جديد مرفوض (banned_until من المهاجرة).
                s, b = rest(url, anon, "POST",
                            "/auth/v1/token?grant_type=password",
                            body={"email": "authz-softdel@teacher-app.test",
                                  "password": pw_del})
                check("0075 soft-deleted account cannot sign in again",
                      s != 200 and "access_token" not in str(b),
                      f"got {s} {str(b)[:140]}")
                # (5) نداء ثانٍ بنفس التوكن → 'account already deleted'.
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/delete_my_teacher_account",
                            jwt=del_jwt,
                            body={"p_confirmation":
                                  "authz-softdel@teacher-app.test"})
                check("0075 second delete is rejected as already deleted",
                      s == 400 and "account already deleted" in str(b),
                      f"got {s} {str(b)[:140]}")
            finally:
                sql(ref, "delete from teachers "
                         f"where owner_user_id = '{del_uid}'")
                sql(ref, f"delete from auth.users where id = '{del_uid}'")
                left = sql(ref, "select count(*) as c from teachers "
                                f"where owner_user_id = '{del_uid}'")
                check("0075 fixtures cleaned",
                      left and int(left[0]["c"]) == 0, f"got {left}")
        # ---------- WHATSAPP AUTO-SEND + «جديد» (0073 — المهمة 24 / 3A-900) ----------
        # ⚠️ المهاجرة 0073 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود الجدول/الأعمدة
        # أولاً: إن غابت يطبع تخطياً موثقاً (لا فشل — الغياب هو الحالة
        # المتوقعة حتى البوابة)، وبعد التطبيق يشتغل كاملاً تلقائياً.
        # الغرض: بوابة المنصة مطفأة افتراضياً + ضوابط السنتر بقيمها
        # الافتراضية + RLS جدول teacher_feature_seen (المالك يختم/يقرأ،
        # المجهول لا شيء) + دالة الإرسال الداخلي مسحوبة من كل العملاء.
        print("WHATSAPP AUTO-SEND + FEATURE SEEN (0073):")
        probe73 = sql(ref, "select to_regclass('public.teacher_feature_seen') as t, "
                           "(select count(*) from information_schema.columns "
                           "where table_schema = 'public' "
                           "and table_name = 'teacher_whatsapp_config' "
                           "and column_name in ('auto_send_enabled', "
                           "'auto_send_daily_quota')) as cols")
        if not probe73 or not probe73[0].get("t") or int(probe73[0]["cols"]) != 2:
            print("  SKIP 0073 live section — migration 0073 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate — docs/PHASE2-T24-AUTO-NOTIFY.md)")
        else:
            try:
                gate73 = sql(ref, "select value::text as v from platform_settings "
                                  "where key = 'whatsapp_auto_send_enabled'")
                check("0073 platform auto-send gate defaults to false",
                      gate73 and gate73[0]["v"] == "false", f"got {gate73}")
                # الأساس قبل أي فعل (قرار #266 (ب) — نفس 0059):
                # جدول «شوهدت» فيه صفان حقيقيان حيّان للديمو
                # (assistant-deterministic 14:37 +
                # platform-announcements 20:05 — 2026-12-01) — مش
                # فيكستشرز — ففحص «الجدول فارغ» على العدّ المطلق
                # يفشل دائماً (نفس مرض 0048 في تشغيلة 6). الفحص
                # على الدلتا: العودة للأساس بعد حذف ختم المقطع.
                fs73_base = sql(ref, "select count(*) as n "
                                     "from teacher_feature_seen "
                                     f"where teacher_id = '{demo_teacher}'")
                fs73_base_n = int(fs73_base[0]["n"]) if fs73_base else 0
                # قيم السنتر الافتراضية: opt-in مطفأ + حصة 100 (صف مؤقت
                # يُحذف في finally — خط الأساس wa_config=0 يُستعاد)
                sql(ref, "insert into teacher_whatsapp_config (teacher_id) "
                         f"values ('{demo_teacher}')")
                cfg73 = sql(ref, "select auto_send_enabled, auto_send_daily_quota "
                                 "from teacher_whatsapp_config "
                                 f"where teacher_id = '{demo_teacher}'")
                check("0073 centre auto-send defaults (off, quota 100)",
                      cfg73 and cfg73[0]["auto_send_enabled"] is False
                      and int(cfg73[0]["auto_send_daily_quota"]) == 100,
                      f"got {cfg73}")
                # المجهول لا يقرأ جدول «شوهدت» ولا يستدعي الإرسال الداخلي
                s, b = rest(url, anon, "GET",
                            "/rest/v1/teacher_feature_seen?select=feature_id")
                check("0073 anon reads no feature-seen rows",
                      (s == 200 and b == []) or s in (401, 403),
                      f"got {s} {str(b)[:80]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/whatsapp_auto_dispatch",
                            body={"p_teacher_id": demo_teacher,
                                  "p_kind": "absence_notice",
                                  "p_phone": "01000000000",
                                  "p_params": ["x", "y"],
                                  "p_invoice_id": None})
                check("0073 anon cannot call whatsapp_auto_dispatch",
                      s in (401, 403, 404), f"got {s}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/whatsapp_auto_dispatch",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_kind": "absence_notice",
                                  "p_phone": "01000000000",
                                  "p_params": ["x", "y"],
                                  "p_invoice_id": None})
                check("0073 even the owner cannot call whatsapp_auto_dispatch "
                      "(internal only)", s in (401, 403, 404), f"got {s}")
                # المالك يختم خاصية ويقرأ ختمه
                s, b = rest(url, anon, "POST", "/rest/v1/teacher_feature_seen",
                            jwt=demo_jwt,
                            body={"teacher_id": demo_teacher,
                                  "feature_id": "authz-0073-probe"})
                check("0073 owner stamps a feature seen",
                      s in (200, 201, 204), f"got {s} {str(b)[:80]}")
                s, b = rest(url, anon, "GET",
                            "/rest/v1/teacher_feature_seen"
                            "?select=feature_id&feature_id=eq.authz-0073-probe",
                            jwt=demo_jwt)
                check("0073 owner reads his stamp back",
                      s == 200 and isinstance(b, list) and len(b) == 1,
                      f"got {s} {str(b)[:80]}")
            finally:
                sql(ref, "delete from teacher_feature_seen "
                         f"where teacher_id = '{demo_teacher}' "
                         "and feature_id = 'authz-0073-probe'")
                sql(ref, "delete from teacher_whatsapp_config "
                         f"where teacher_id = '{demo_teacher}'")
                left73 = sql(ref, "select "
                                  "(select count(*) from teacher_feature_seen "
                                  f"where teacher_id = '{demo_teacher}') as fs, "
                                  "(select count(*) from teacher_whatsapp_config "
                                  f"where teacher_id = '{demo_teacher}') as wc")
                check("0073 fixtures cleaned",
                      left73 and int(left73[0]["fs"]) == fs73_base_n
                      and int(left73[0]["wc"]) == 0,
                      f"got {left73} (baseline {fs73_base_n})")
        # ---------- TEACHER PERSONAL PAGE (0074 — 3A-929) ----------
        # ⚠️ المهاجرة 0074 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود الجدول أولاً: إن
        # غاب يطبع تخطياً موثقاً (لا فشل — الغياب هو الحالة المتوقعة حتى
        # البوابة)، وبعد التطبيق يشتغل كاملاً تلقائياً في نفس التشغيلة.
        # الغرض: الصفحة العامة لا تظهر إلا (ظاهرة + مستحقة برو)، وحمولتها
        # بلا أي حقل خاص، والتقييمات من روابط حقيقية لمسجّلين فعلياً فقط
        # بلا تكرار، والمدرّس يخفي تقييماً ولا يعدّله ولا يحذفه أبداً.
        print("TEACHER PERSONAL PAGE (0074):")
        p74_probe = sql(ref, "select to_regclass('public.teacher_profiles') as t")
        if not p74_probe or not p74_probe[0].get("t"):
            print("  SKIP 0074 live section — migration 0074 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate — docs/REFERENCE-FEATURES.md)")
        else:
            other_teacher74 = sql(
                ref, "select id from teachers where owner_user_id = "
                     f"'{other_uid}'")[0]["id"]
            g74_raw = "authz74-g-" + secrets.token_urlsafe(24)
            g74_hash = hashlib.sha256(g74_raw.encode()).hexdigest()
            s74_raw = "authz74-s-" + secrets.token_urlsafe(24)
            s74_hash = hashlib.sha256(s74_raw.encode()).hexdigest()
            link74_hash = hashlib.sha256(
                ("authz74-link-" + secrets.token_urlsafe(24)).encode()
            ).hexdigest()
            made_enrol74 = False
            made_link74 = False
            snap74_profiles = []
            snap74_ov = []
            g74 = stu74 = None
            try:
                # حفظ الحالة الحقيقية الموجودة مسبقًا (MR-D71):
                # مدرس الديمو بقى عنده صفحة حقيقية (me_tagryby)
                # وتجاوز personal_page دائم ومنشورات حقيقية — القسم
                # كان هيصطدم بصفّه عند زرع الفيكستشر ويمسحه هو
                # وبياناته في الـfinally. دلوقتي: الصفوف الحقيقية
                # بتتحفظ هنا وبتتحذف مؤقتًا لتحرير مفتاح teacher_id
                # وبتترجع في الـfinally، وقيم التجاوزات الحقيقية
                # بتتحفظ عشان فحص «بلا استحقاق» يقلبها false
                # مؤقتًا بدل ما يمسحها، وكل تنظيف بنطاق الفيكستشر.
                snap74_profiles = sql(
                    ref, "select teacher_id, slug, headline, bio, "
                         "cover_image_url, is_public from teacher_profiles "
                         f"where teacher_id in ('{demo_teacher}', "
                         f"'{other_teacher74}')")
                snap74_ov = sql(
                    ref, "select id, teacher_id, value::text as val "
                         "from account_overrides where "
                         f"teacher_id in ('{demo_teacher}', "
                         f"'{other_teacher74}') and kind = 'feature' "
                         "and key = 'personal_page'")
                # تركيبات: استحقاق برو (تجاوز personal_page) للمعلّمين،
                # وصفحة الديمو ظاهرة + منشور/كتاب منشوران ومسودّتان،
                # وصفحة الآخر مستحقة لكن مخفية.
                # تجاوز حقيقي سابقة الوجود يُقلَّب بدل إدراجه (تشغيلة 9):
                # الديمو عنده تجاوز personal_page دائم (صف 33d8c481 —
                # MR-D71) والفهرس الفريد
                # account_overrides_one_permanent_idx يرفض صفاً ثانياً
                # بـ23505 — الإدراج هنا كان يُسقط القسم عند الإعداد.
                snap74_ov_by_teacher = {r["teacher_id"]: r
                                        for r in snap74_ov}
                for t74 in (demo_teacher, other_teacher74):
                    # reason إلزامي (NOT NULL) — غيابه كان يُسقط
                    # التشغيلة بـ23502 عند إعداد 0074.
                    if t74 in snap74_ov_by_teacher:
                        sql(ref, "update account_overrides set value = "
                                 "'true'::jsonb where id = "
                                 f"'{snap74_ov_by_teacher[t74]['id']}'")
                    else:
                        sql(ref, "insert into account_overrides (teacher_id, "
                                 "kind, key, value, reason) values "
                                 f"('{t74}', 'feature', 'personal_page', 'true', "
                                 "'authz 0074 personal page probe')")
                if snap74_profiles:
                    sql(ref, "delete from teacher_profiles where "
                             f"teacher_id in ('{demo_teacher}', "
                             f"'{other_teacher74}')")
                sql(ref, "insert into teacher_profiles (teacher_id, slug, "
                         "headline, bio, is_public) values "
                         f"('{demo_teacher}', 'authz_profile', 'authz headline', "
                         "'authz bio', true)")
                sql(ref, "insert into teacher_profiles (teacher_id, slug, "
                         "is_public) values "
                         f"('{other_teacher74}', 'authz_hidden', false)")
                sql(ref, "insert into teacher_profile_posts (teacher_id, "
                         "title, body, is_published) values "
                         f"('{demo_teacher}', 'authz published post', 'body', true), "
                         f"('{demo_teacher}', 'authz draft post', 'body', false)")
                sql(ref, "insert into teacher_profile_content (teacher_id, "
                         "kind, title, external_url, is_published) values "
                         f"('{demo_teacher}', 'book', 'authz published book', "
                         "'https://example.com/book.pdf', true), "
                         f"('{demo_teacher}', 'course', 'authz draft course', "
                         "'https://example.com/course', false)")

                # الجداول الأساسية مغلقة على المجهول إطلاقاً.
                # teacher_profiles بلا عمود id أصلاً (المفتاح teacher_id)
                # — الاستعلام بـselect=id كان يرجع 400 في الجولة 5.
                s, b = rest(url, anon, "GET",
                            "/rest/v1/teacher_profiles?select=teacher_id")
                check("0074: anon reads no teacher_profiles rows",
                      s in (401, 403) or (s == 200 and b == []), f"got {s}")
                s, b = rest(url, anon, "GET",
                            "/rest/v1/teacher_profile_ratings?select=id")
                check("0074: anon reads no teacher_profile_ratings rows",
                      s in (401, 403) or (s == 200 and b == []), f"got {s}")
                # دالة الاستحقاق الداخلية ليست قابلة للتنفيذ من العملاء
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/teacher_has_personal_page",
                            jwt=demo_jwt, body={"p_teacher_id": demo_teacher})
                check("0074: teacher_has_personal_page is not client-callable",
                      s in (401, 403, 404), f"got {s}")

                # الصفحة العامة: ظاهرة + مستحقة ⇒ found، وبلا حقول خاصة،
                # والمسودّات لا تتسرب
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/public_teacher_profile",
                            body={"p_slug": "authz_profile"})
                payload74 = json.dumps(b, ensure_ascii=False) \
                    if isinstance(b, dict) else ""
                check("0074: public+entitled profile is found",
                      s == 200 and isinstance(b, dict) and b.get("found") is True,
                      f"got {s} {str(b)[:120]}")
                check("0074: payload carries published items only",
                      "authz published post" in payload74
                      and "authz published book" in payload74
                      and "authz draft post" not in payload74
                      and "authz draft course" not in payload74,
                      f"got {str(b)[:160]}")
                check("0074: payload leaks no private fields",
                      '"phone"' not in payload74 and '"email"' not in payload74
                      and '"teacher_id"' not in payload74,
                      f"got {str(b)[:160]}")
                # مخفية (وإن كانت مستحقة) ⇒ نفس found=false، ومجهولة كذلك
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/public_teacher_profile",
                            body={"p_slug": "authz_hidden"})
                check("0074: hidden profile reads as not found",
                      s == 200 and isinstance(b, dict)
                      and b.get("found") is False, f"got {s} {str(b)[:80]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/public_teacher_profile",
                            body={"p_slug": "authz-no-such-slug"})
                check("0074: unknown slug reads as not found",
                      s == 200 and isinstance(b, dict)
                      and b.get("found") is False, f"got {s}")
                # بلا استحقاق ⇒ لا تظهر ولو ظاهرة، ثم يُعاد الاستحقاق
                # إطفاء الاستحقاق مؤقتًا: حذف صف التحقيق + قلب أي
                # تجاوز حقيقي لقيمة false (بيترجع بعد الفحص) — المسح
                # الشامل القديم كان هيدمّر تجاوز MR-D71 الدائم.
                sql(ref, "delete from account_overrides where teacher_id = "
                         f"'{demo_teacher}' and key = 'personal_page' "
                         "and reason = 'authz 0074 personal page probe'")
                sql(ref, "update account_overrides set value = "
                         "'false'::jsonb where teacher_id = "
                         f"'{demo_teacher}' and kind = 'feature' "
                         "and key = 'personal_page'")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/public_teacher_profile",
                            body={"p_slug": "authz_profile"})
                check("0074: unentitled profile reads as not found",
                      s == 200 and isinstance(b, dict)
                      and b.get("found") is False, f"got {s}")
                # استعادة الاستحقاق بعد فحص «بلا استحقاق»: تجاوز
                # حقيقي سابقة الوجود يُستعاد بتقليب قيمته المحفوظة
                # في الحلقة التالية — إدراج صف جديد هنا كان سيصطدم
                # بالفهرس الفريد نفسه (23505) لأن الصف الحقيقي ما
                # زال موجوداً (expires_at null).
                if not any(ov74["teacher_id"] == demo_teacher
                           for ov74 in snap74_ov):
                    sql(ref, "insert into account_overrides (teacher_id, kind, "
                             "key, value, reason) values "
                             f"('{demo_teacher}', 'feature', 'personal_page', 'true', "
                             "'authz 0074 personal page probe')")
                for ov74 in snap74_ov:
                    if ov74["teacher_id"] == demo_teacher:
                        sql(ref, "update account_overrides set value = "
                                 f"'{ov74['val']}'::jsonb where id = "
                                 f"'{ov74['id']}'")

                # الحجز عبر السلاج: رابط حجز تركيبي مفعّل ⇒ الصفحة تفتح؛
                # والسلاج المخفي ⇒ رفض
                link74_existing = sql(
                    ref, "select teacher_id from enrolment_links where "
                         f"teacher_id = '{demo_teacher}'")
                if not link74_existing:
                    sql(ref, "insert into enrolment_links (teacher_id, "
                             "token_hash, enabled) values "
                             f"('{demo_teacher}', '{link74_hash}', true)")
                    made_link74 = True
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/enrolment_page_by_profile",
                            body={"p_slug": "authz_profile"})
                check("0074: booking page opens by profile slug",
                      s == 200 and isinstance(b, dict) and "groups" in b,
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/enrolment_page_by_profile",
                            body={"p_slug": "authz_hidden"})
                check("0074: booking by a hidden slug is refused",
                      s >= 400, f"got {s}")

                # التقييمات: وليّ طالب مسجّل فعلياً عند الديمو
                pair74 = sql(
                    ref,
                    "select gs.guardian_id, gs.student_id from "
                    "guardian_students gs join enrollments e "
                    "on e.student_id = gs.student_id "
                    "and e.teacher_id = gs.teacher_id "
                    f"where gs.teacher_id = '{demo_teacher}' limit 1")
                if not pair74:
                    link74 = sql(
                        ref,
                        "select guardian_id, student_id from guardian_students "
                        f"where teacher_id = '{demo_teacher}' limit 1")
                    grp74 = sql(
                        ref, "select id from groups where teacher_id = "
                             f"'{demo_teacher}' limit 1")
                    if link74 and grp74:
                        sql(ref, "insert into enrollments (teacher_id, "
                                 "student_id, group_id) values "
                                 f"('{demo_teacher}', "
                                 f"'{link74[0]['student_id']}', "
                                 f"'{grp74[0]['id']}')")
                        made_enrol74 = True
                        pair74 = link74
                if not pair74:
                    print("  SKIP 0074 ratings flow — no guardian-linked "
                          "student fixture available for the demo teacher")
                else:
                    g74 = pair74[0]["guardian_id"]
                    stu74 = pair74[0]["student_id"]
                    sql(ref, "insert into guardian_access_tokens (teacher_id, "
                             "guardian_id, student_id, token_hash, expires_at) "
                             f"values ('{demo_teacher}', '{g74}', '{stu74}', "
                             f"'{g74_hash}', now() + interval '30 days')")
                    sql(ref, "insert into student_access_tokens (teacher_id, "
                             "student_id, token_hash, expires_at) values "
                             f"('{demo_teacher}', '{stu74}', '{s74_hash}', "
                             "now() + interval '30 days')")
                    # رمز فاسد يُرفض
                    s, b = rest(url, anon, "POST",
                                "/rest/v1/rpc/submit_teacher_rating_guardian",
                                body={"p_token": "authz74-bogus",
                                      "p_student_id": stu74, "p_stars": 5})
                    check("0074: rating with a bogus token is refused",
                          s >= 400, f"got {s}")
                    # نجوم خارج 1..5 تُرفض
                    s, b = rest(url, anon, "POST",
                                "/rest/v1/rpc/submit_teacher_rating_guardian",
                                body={"p_token": g74_raw,
                                      "p_student_id": stu74, "p_stars": 6})
                    check("0074: stars outside 1..5 are refused",
                          s >= 400, f"got {s}")
                    # إرسال صالح ثم إعادة إرسال = صف واحد محدّث (لا تكرار)
                    s, b = rest(url, anon, "POST",
                                "/rest/v1/rpc/submit_teacher_rating_guardian",
                                body={"p_token": g74_raw,
                                      "p_student_id": stu74, "p_stars": 4,
                                      "p_comment": "authz first"})
                    check("0074: enrolled guardian submits a rating",
                          s == 200 and isinstance(b, dict)
                          and b.get("stars") == 4, f"got {s} {str(b)[:120]}")
                    s, b = rest(url, anon, "POST",
                                "/rest/v1/rpc/submit_teacher_rating_guardian",
                                body={"p_token": g74_raw,
                                      "p_student_id": stu74, "p_stars": 5,
                                      "p_comment": "authz updated"})
                    rows74 = sql(ref, "select stars from teacher_profile_ratings "
                                      f"where teacher_id = '{demo_teacher}' "
                                      "and reviewer_kind = 'guardian' "
                                      f"and guardian_id = '{g74}' "
                                      f"and student_id = '{stu74}'")
                    check("0074: re-submitting updates the same rating row",
                          s == 200 and len(rows74) == 1
                          and int(rows74[0]["stars"]) == 5,
                          f"got {s} rows={rows74}")
                    s, b = rest(url, anon, "POST",
                                "/rest/v1/rpc/my_teacher_rating_guardian",
                                body={"p_token": g74_raw,
                                      "p_student_id": stu74})
                    check("0074: guardian reads back his own rating",
                          s == 200 and isinstance(b, dict)
                          and b.get("stars") == 5, f"got {s} {str(b)[:80]}")
                    # تقييم الطالب نفسه برابطه
                    s, b = rest(url, anon, "POST",
                                "/rest/v1/rpc/submit_teacher_rating_student",
                                body={"p_token": s74_raw, "p_stars": 3})
                    srows74 = sql(ref, "select count(*) as c from "
                                       "teacher_profile_ratings where "
                                       f"teacher_id = '{demo_teacher}' "
                                       "and reviewer_kind = 'student' "
                                       f"and student_id = '{stu74}'")
                    check("0074: enrolled student submits his own rating",
                          s == 200 and int(srows74[0]["c"]) == 1,
                          f"got {s} {str(b)[:120]}")
                    # طالب آخر غير مسجّل عند الديمو: رابط وليّه لا يقيّم هنا
                    alien74 = sql(
                        ref, "select id from students where teacher_id = "
                             f"'{other_teacher74}' limit 1")
                    if alien74:
                        s, b = rest(
                            url, anon, "POST",
                            "/rest/v1/rpc/submit_teacher_rating_guardian",
                            body={"p_token": g74_raw,
                                  "p_student_id": alien74[0]["id"],
                                  "p_stars": 5})
                        check("0074: a foreign student cannot be rated "
                              "through this guardian link",
                              s >= 400, f"got {s}")
                    # الإشراف: غير المالك لا يخفي، والمالك يخفي فتختفي من
                    # العامة، ولا حذف ولا تعديل عبر REST أبداً
                    rid74 = sql(ref, "select id from teacher_profile_ratings "
                                     f"where teacher_id = '{demo_teacher}' "
                                     "and reviewer_kind = 'guardian' "
                                     f"and guardian_id = '{g74}' "
                                     f"and student_id = '{stu74}'")[0]["id"]
                    s, b = rest(url, anon, "POST",
                                "/rest/v1/rpc/set_teacher_rating_hidden",
                                jwt=other_jwt,
                                body={"p_rating_id": rid74, "p_hidden": True})
                    check("0074: a non-owner cannot hide a rating",
                          s >= 400, f"got {s}")
                    s, b = rest(url, anon, "POST",
                                "/rest/v1/rpc/set_teacher_rating_hidden",
                                jwt=demo_jwt,
                                body={"p_rating_id": rid74, "p_hidden": True})
                    check("0074: the owner hides a rating",
                          s == 200 and isinstance(b, dict)
                          and b.get("is_hidden") is True,
                          f"got {s} {str(b)[:120]}")
                    s, b = rest(url, anon, "POST",
                                "/rest/v1/rpc/public_teacher_profile",
                                body={"p_slug": "authz_profile"})
                    items74 = (b.get("ratings") or {}).get("items") \
                        if isinstance(b, dict) else None
                    check("0074: a hidden rating leaves the public payload",
                          isinstance(items74, list)
                          and all(i.get("id") != rid74 for i in items74),
                          f"got {str(b)[:160]}")
                    s, b = rest(url, anon, "DELETE",
                                "/rest/v1/teacher_profile_ratings"
                                f"?id=eq.{rid74}", jwt=demo_jwt)
                    check("0074: the teacher cannot delete a rating",
                          s in (401, 403), f"got {s}")
                    s, b = rest(url, anon, "PATCH",
                                "/rest/v1/teacher_profile_ratings"
                                f"?id=eq.{rid74}", jwt=demo_jwt,
                                body={"comment": "authz tampered"})
                    check("0074: the teacher cannot edit a rating's text",
                          s in (401, 403), f"got {s}")
            except Exception as exc:
                # حارس عزل المقطع (قرار #275 (د) — نفس 0082/0088): تحطّم
                # مقطع واحد (كما في تشغيلة 2026-12-01: 23502 من غياب reason
                # في إدراج إعداد 0074) لا يقتل التشغيلة كلها — يُسجَّل
                # كفشل ويستمر التشغيل للمقاطع التالية. الـfinally أدناه
                # ما زال ينظّف التجهيزات.
                check("0074 section crashed",
                      False, f"unexpected error: {exc!r}")
            finally:
                # تنظيف بنطاق الفيكستشر بس + إرجاع الحالة الحقيقية
                # المحفوظة (MR-D71): لا مسح شامل لأي جدول صفحات —
                # مدرس الديمو بقى عنده صفحة ومنشورات حقيقية دائمة.
                if stu74:
                    sql(ref, "delete from teacher_profile_ratings where "
                             f"teacher_id in ('{demo_teacher}', "
                             f"'{other_teacher74}') and student_id = "
                             f"'{stu74}'")
                sql(ref, "delete from teacher_profile_posts where "
                         f"teacher_id in ('{demo_teacher}', "
                         f"'{other_teacher74}') and title in "
                         "('authz published post', 'authz draft post')")
                sql(ref, "delete from teacher_profile_content where "
                         f"teacher_id in ('{demo_teacher}', "
                         f"'{other_teacher74}') and title in "
                         "('authz published book', 'authz draft course')")
                sql(ref, "delete from teacher_profiles where "
                         "slug in ('authz_profile', 'authz_hidden')")
                sql(ref, "delete from account_overrides where "
                         f"teacher_id in ('{demo_teacher}', '{other_teacher74}') "
                         "and key = 'personal_page' "
                         "and reason = 'authz 0074 personal page probe'")
                for ov74 in snap74_ov:
                    sql(ref, "update account_overrides set value = "
                             f"'{ov74['val']}'::jsonb where id = "
                             f"'{ov74['id']}'")
                def q74(v):
                    return ("null" if v is None else
                            "'" + str(v).replace("'", "''") + "'")
                # استرجاع الصفحات المحفوظة بـupsert (تشغيلة 9): لو
                # الـtry ماتت قبل حذف المحفوظ (كما في تشغيلة 8:
                # تحطّم الإعداد) فالصف ما زال موجوداً وINSERT عادي
                # يصطدم بالمفتاح ويقتل التشغيلة كلها من الـfinally.
                for p74snap in snap74_profiles:
                    sql(ref, "insert into teacher_profiles (teacher_id, "
                             "slug, headline, bio, cover_image_url, "
                             "is_public) values ("
                             f"'{p74snap['teacher_id']}', "
                             f"{q74(p74snap['slug'])}, "
                             f"{q74(p74snap['headline'])}, "
                             f"{q74(p74snap['bio'])}, "
                             f"{q74(p74snap['cover_image_url'])}, "
                             f"{'true' if p74snap['is_public'] else 'false'}) "
                             "on conflict (teacher_id) do update set "
                             "slug = excluded.slug, "
                             "headline = excluded.headline, "
                             "bio = excluded.bio, "
                             "cover_image_url = excluded.cover_image_url, "
                             "is_public = excluded.is_public")
                sql(ref, "delete from guardian_access_tokens where "
                         f"token_hash = '{g74_hash}'")
                sql(ref, "delete from student_access_tokens where "
                         f"token_hash = '{s74_hash}'")
                if made_link74:
                    sql(ref, "delete from enrolment_links where teacher_id = "
                             f"'{demo_teacher}'")
                if made_enrol74:
                    sql(ref, "delete from enrollments where teacher_id = "
                             f"'{demo_teacher}' and student_id = "
                             f"'{pair74[0]['student_id']}'")
                rt_scope74 = (f" and student_id = '{stu74}'" if stu74
                              else " and comment like 'authz%'")
                left74 = sql(ref, "select "
                                  "(select count(*) from teacher_profiles "
                                  "where slug in ('authz_profile', "
                                  "'authz_hidden')) as pf, "
                                  "(select count(*) from teacher_profile_ratings "
                                  f"where teacher_id in ('{demo_teacher}', "
                                  f"'{other_teacher74}')" + rt_scope74 + ") as rt, "
                                  "(select count(*) from teacher_profiles "
                                  f"where teacher_id in ('{demo_teacher}', "
                                  f"'{other_teacher74}')) as restored, "
                                  "(select count(*) from account_overrides "
                                  f"where teacher_id in ('{demo_teacher}', "
                                  f"'{other_teacher74}') "
                                  "and key = 'personal_page' "
                                  "and reason = 'authz 0074 personal page probe') as ov")
                check("0074 fixtures cleaned",
                      left74 and int(left74[0]["pf"]) == 0
                      and int(left74[0]["rt"]) == 0
                      and int(left74[0]["ov"]) == 0
                      and int(left74[0]["restored"]) == len(snap74_profiles),
                      f"got {left74}")
        # ---------- WHATSAPP RECOVERY CODES (0076 — 3A-927 استرداد واتساب) ----------
        # ⚠️ المهاجرة 0076 مكتوبة في الـPR لكنها **غير مطبّقة على الإنتاج**
        # بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند بوابة
        # تجميد فيز 2 + QA فقط. القسم يفحص وجود الجدول أولاً: إن غاب يطبع
        # تخطياً موثقاً (لا فشل — الغياب هو الحالة المتوقعة حتى البوابة)،
        # وبعد التطبيق يشتغل كاملاً تلقائياً في نفس التشغيلة.
        # الغرض: جدول الأكواد سجلّ أمني خادمي صرف — RLS بلا أي سياسة،
        # فلا قراءة ولا كتابة لأي دور عميل، ودالتا البحث/العدّاد
        # الداخليتان service_role فقط (بوابة التنفيذ هي الحارس).
        print("WHATSAPP RECOVERY (0076):")
        wr_probe = sql(ref, "select to_regclass('public.whatsapp_recovery_codes') as t")
        if not wr_probe or not wr_probe[0].get("t"):
            print("  SKIP 0076 live section — migration 0076 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate — docs/WHATSAPP-RECOVERY.md)")
        else:
            wr_phone = "+201199999999"
            try:
                sql(ref, "insert into whatsapp_recovery_codes "
                         "(phone, code_hash, expires_at) values "
                         f"('{wr_phone}', '{'c' * 64}', now() + interval '10 minutes')")
                # القراءة: الصف المزروع لا يتسرب لأي دور عميل
                s, b = rest(url, anon, "GET",
                            f"/rest/v1/whatsapp_recovery_codes?phone=eq.{wr_phone}")
                check("anon reads no recovery codes",
                      (s == 200 and b == []) or s >= 400,
                      f"got {s} {str(b)[:80]}")
                s, b = rest(url, anon, "GET",
                            f"/rest/v1/whatsapp_recovery_codes?phone=eq.{wr_phone}",
                            jwt=demo_jwt)
                check("a teacher reads no recovery codes",
                      (s == 200 and b == []) or s >= 400,
                      f"got {s} {str(b)[:80]}")
                # الكتابة: مرفوضة من المجهول والمدرّس معاً
                wr_body = {"phone": wr_phone, "code_hash": "d" * 64,
                           "expires_at": "2030-01-01T00:00:00Z"}
                s, b = rest(url, anon, "POST",
                            "/rest/v1/whatsapp_recovery_codes", body=wr_body)
                check("anon cannot insert a recovery code",
                      s >= 400, f"got {s} {str(b)[:80]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/whatsapp_recovery_codes",
                            jwt=demo_jwt, body=wr_body)
                check("a teacher cannot insert a recovery code",
                      s >= 400, f"got {s} {str(b)[:80]}")
                # الدالتان الداخليتان: التنفيذ service_role فقط
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/find_auth_user_id_by_phone_internal",
                            body={"p_phone": wr_phone})
                check("anon cannot execute the phone lookup rpc",
                      s in (401, 403, 404), f"got {s}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/find_auth_user_id_by_phone_internal",
                            jwt=demo_jwt, body={"p_phone": wr_phone})
                check("a teacher cannot execute the phone lookup rpc",
                      s in (401, 403, 404), f"got {s}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/increment_recovery_attempts_internal",
                            jwt=demo_jwt,
                            body={"p_code_id": str(uuid.uuid4())})
                check("a teacher cannot execute the attempts rpc",
                      s in (401, 403, 404), f"got {s}")
            finally:
                sql(ref, "delete from whatsapp_recovery_codes "
                         f"where phone = '{wr_phone}'")
                left = sql(ref, "select count(*) as c from whatsapp_recovery_codes "
                                f"where phone = '{wr_phone}'")
                check("0076 fixtures cleaned",
                      left and int(left[0]["c"]) == 0, f"got {left}")

        # ---------- OVERPAYMENT SERVER GUARD (0078 — 3A-910) ----------
        # ⚠️ المهاجرة 0078 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود الـtrigger أولاً:
        # إن غاب يطبع تخطياً موثقاً (لا فشل — الغياب هو الحالة المتوقعة
        # حتى البوابة)، وبعد التطبيق يشتغل كاملاً تلقائياً في نفس التشغيلة.
        # الغرض: دفعة موجبة أكبر من الرصيد الحي للفاتورة تُرفض خادمياً
        # (حارس العميل في createPayment أول شبكة، وهذا الضمان الصلب —
        # بما فيه سباق دفعتين متزامنتين بفضل قفل صف الفاتورة)؛ والعكس
        # السالب يمر، والدفعة المساوية للرصيد تمر، والجزئي ثم الباقي يمر.
        print("OVERPAYMENT SERVER GUARD (0078):")
        probe78 = sql(ref, "select count(*) as c from pg_trigger "
                           "where tgname = 'trg_payments_no_overpay'")
        if not probe78 or int(probe78[0]["c"]) == 0:
            print("  SKIP 0078 live section — migration 0078 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate)")
        else:
            inv78 = None
            inv78b = None
            stu78 = None
            grp78 = None
            try:
                # فيتشرز: مجموعة + طالب + فاتورة إجماليها 400 (سطر واحد).
                grp78 = sql(ref, "insert into groups (teacher_id, name, "
                                 "start_time) values "
                                 f"('{demo_teacher}', 'authz-0078', '10:00') "
                                 "returning id")[0]["id"]
                stu78 = sql(ref, "insert into students (teacher_id, name) "
                                 f"values ('{demo_teacher}', 'authz-0078') "
                                 "returning id")[0]["id"]
                inv78 = sql(ref, "insert into invoices (teacher_id, "
                                 "student_id, group_id, period_month) values "
                                 f"('{demo_teacher}', '{stu78}', '{grp78}', "
                                 "'2099-02-01') returning id")[0]["id"]
                sql(ref, "insert into invoice_lines (teacher_id, invoice_id, "
                         "description, amount) values "
                         f"('{demo_teacher}', '{inv78}', 'authz-0078', 400)")
                # (1) دفعة 500 على فاتورة 400 → رفض بالرسالة العربية،
                # ولا صف يُدرج (نفس حالة سند الحية 2026-11-28).
                try:
                    sql(ref, "insert into payments (teacher_id, invoice_id, "
                             "amount, receipt_no) values "
                             f"('{demo_teacher}', '{inv78}', 500, "
                             "'authz-0078-001')")
                    over_rejected = False
                    over_detail = "insert unexpectedly succeeded"
                except RuntimeError as e:
                    over_rejected = "مبلغ الدفعة أكبر من المتبقي" in str(e)
                    over_detail = str(e)[-160:]
                check("0078 overpayment (500 on 400) is rejected server-side",
                      over_rejected, over_detail)
                left78 = sql(ref, "select count(*) as c from payments "
                                  f"where invoice_id = '{inv78}'")
                check("0078 rejected overpayment inserts no row",
                      left78 and int(left78[0]["c"]) == 0, f"got {left78}")
                # (2) دفعة مساوية للرصيد تماماً (400) → تمر.
                sql(ref, "insert into payments (teacher_id, invoice_id, "
                         "amount, receipt_no) values "
                         f"('{demo_teacher}', '{inv78}', 400, 'authz-0078-002')")
                row78 = sql(ref, "select balance from invoice_balances "
                                 f"where invoice_id = '{inv78}'")
                check("0078 exact-balance payment (400 on 400) is allowed",
                      row78 and float(row78[0]["balance"]) == 0, f"got {row78}")
                # (3) فاتورة ثانية: جزئي 150 ثم الباقي 250 → يمران؛
                # ثم جنيه واحد زيادة → يُرفض.
                inv78b = sql(ref, "insert into invoices (teacher_id, "
                                  "student_id, group_id, period_month) values "
                                  f"('{demo_teacher}', '{stu78}', '{grp78}', "
                                  "'2099-03-01') returning id")[0]["id"]
                sql(ref, "insert into invoice_lines (teacher_id, invoice_id, "
                         "description, amount) values "
                         f"('{demo_teacher}', '{inv78b}', 'authz-0078', 400)")
                sql(ref, "insert into payments (teacher_id, invoice_id, "
                         "amount, receipt_no) values "
                         f"('{demo_teacher}', '{inv78b}', 150, 'authz-0078-003')")
                sql(ref, "insert into payments (teacher_id, invoice_id, "
                         "amount, receipt_no) values "
                         f"('{demo_teacher}', '{inv78b}', 250, 'authz-0078-004')")
                row78b = sql(ref, "select balance from invoice_balances "
                                  f"where invoice_id = '{inv78b}'")
                check("0078 partial 150 then remainder 250 both allowed",
                      row78b and float(row78b[0]["balance"]) == 0,
                      f"got {row78b}")
                try:
                    sql(ref, "insert into payments (teacher_id, invoice_id, "
                             "amount, receipt_no) values "
                             f"('{demo_teacher}', '{inv78b}', 1, 'authz-0078-005')")
                    one_rejected = False
                    one_detail = "insert unexpectedly succeeded"
                except RuntimeError as e:
                    one_rejected = "مبلغ الدفعة أكبر من المتبقي" in str(e)
                    one_detail = str(e)[-160:]
                check("0078 one pound over a settled invoice is rejected",
                      one_rejected, one_detail)
                # (4) عكس سالب يمر (تصحيح §5.3) ويعيد الرصيد.
                sql(ref, "insert into payments (teacher_id, invoice_id, "
                         "amount, receipt_no) values "
                         f"('{demo_teacher}', '{inv78b}', -250, "
                         "'authz-0078-006')")
                row78c = sql(ref, "select balance from invoice_balances "
                                  f"where invoice_id = '{inv78b}'")
                check("0078 negative reversal passes and restores balance",
                      row78c and float(row78c[0]["balance"]) == 250,
                      f"got {row78c}")
            finally:
                if inv78:
                    sql(ref, "delete from payments "
                             f"where invoice_id = '{inv78}'")
                    sql(ref, "delete from invoice_lines "
                             f"where invoice_id = '{inv78}'")
                    sql(ref, "delete from invoices "
                             f"where id = '{inv78}'")
                if inv78b:
                    sql(ref, "delete from payments "
                             f"where invoice_id = '{inv78b}'")
                    sql(ref, "delete from invoice_lines "
                             f"where invoice_id = '{inv78b}'")
                    sql(ref, "delete from invoices "
                             f"where id = '{inv78b}'")
                if stu78:
                    sql(ref, "delete from students "
                             f"where id = '{stu78}'")
                if grp78:
                    sql(ref, "delete from groups "
                             f"where id = '{grp78}'")
                left78f = sql(ref, "select "
                                   "(select count(*) from payments "
                                   "where receipt_no like 'authz-0078-%') as p, "
                                   "(select count(*) from students "
                                   "where name = 'authz-0078') as s")
                check("0078 fixtures cleaned",
                      left78f and int(left78f[0]["p"]) == 0
                      and int(left78f[0]["s"]) == 0, f"got {left78f}")

        # ---------- PAYMENT IDEMPOTENCY + DATE GUARD (0080 — دفعة زين ٥) ----------
        # ⚠️ المهاجرة 0080 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود القيد الفريد وتريجر
        # التاريخ أولاً: إن غاب أحدهما يطبع تخطياً موثقاً (لا فشل — الغياب
        # هو الحالة المتوقعة حتى البوابة)، وبعد التطبيق يشتغل كاملاً
        # تلقائياً في نفس التشغيلة.
        # الغرض: (MR-D12) مفتاح عدم تكرار يمنع إدراج الدفعة نفسها مرتين
        # — تكرار المفتاح يُرفض 23505 ويبقى صف واحد؛ (MR-D13) تاريخ
        # بعيد في المستقبل يُرفض برسالة عربية ولا صف يُدرج، وتاريخ اليوم
        # يمر (ضابط)؛ (MR-D18) عكس دفعة بتاريخ مستقبلي يُعفى من حدّ
        # التاريخ ويمرّ بتاريخ الأصلية.
        print("PAYMENT IDEMPOTENCY + DATE GUARD (0080):")
        probe80 = sql(ref, "select "
                           "(select count(*) from pg_indexes where "
                           "indexname = 'payments_teacher_idempotency_key_uidx') "
                           "as idx, (select count(*) from pg_trigger where "
                           "tgname = 'trg_payments_date_guard') as trg")
        if not probe80 or int(probe80[0]["idx"]) == 0 \
                or int(probe80[0]["trg"]) == 0:
            print("  SKIP 0080 live section — migration 0080 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate)")
        else:
            inv80 = None
            stu80 = None
            grp80 = None
            today80 = time.strftime('%Y-%m-%d', time.gmtime())
            try:
                grp80 = sql(ref, "insert into groups (teacher_id, name, "
                                 "start_time) values "
                                 f"('{demo_teacher}', 'authz-0080', '10:00') "
                                 "returning id")[0]["id"]
                stu80 = sql(ref, "insert into students (teacher_id, name) "
                                 f"values ('{demo_teacher}', 'authz-0080') "
                                 "returning id")[0]["id"]
                inv80 = sql(ref, "insert into invoices (teacher_id, "
                                 "student_id, group_id, period_month) values "
                                 f"('{demo_teacher}', '{stu80}', '{grp80}', "
                                 "'2099-04-01') returning id")[0]["id"]
                sql(ref, "insert into invoice_lines (teacher_id, invoice_id, "
                         "description, amount) values "
                         f"('{demo_teacher}', '{inv80}', 'authz-0080', 400)")
                # (1) مفتاح عدم تكرار: إدراج أول يمر، وتكرار المفتاح
                # يُرفض 23505 ويبقى صف واحد (MR-D12).
                sql(ref, "insert into payments (teacher_id, invoice_id, "
                         "amount, receipt_no, paid_on, idempotency_key) "
                         f"values ('{demo_teacher}', '{inv80}', 100, "
                         f"'authz-0080-001', '{today80}', 'authz-0080-key1')")
                try:
                    sql(ref, "insert into payments (teacher_id, invoice_id, "
                             "amount, receipt_no, paid_on, idempotency_key) "
                             f"values ('{demo_teacher}', '{inv80}', 100, "
                             f"'authz-0080-002', '{today80}', 'authz-0080-key1')")
                    dup_rejected = False
                    dup_detail = "duplicate insert unexpectedly succeeded"
                except RuntimeError as e:
                    dup_rejected = ("duplicate key" in str(e)
                                    or "23505" in str(e)
                                    or "unique" in str(e).lower())
                    dup_detail = str(e)[-160:]
                key_rows = sql(ref, "select count(*) as c from payments "
                                    "where idempotency_key = 'authz-0080-key1'")
                check("0080 duplicate idempotency key is rejected (23505)",
                      dup_rejected, dup_detail)
                check("0080 duplicate key leaves exactly one row",
                      key_rows and int(key_rows[0]["c"]) == 1, f"got {key_rows}")
                # (2) تاريخ بعيد في المستقبل يُرفض بالرسالة العربية
                # ولا صف يُدرج (MR-D13).
                try:
                    sql(ref, "insert into payments (teacher_id, invoice_id, "
                             "amount, receipt_no, paid_on) values "
                             f"('{demo_teacher}', '{inv80}', 100, "
                             "'authz-0080-003', '2099-12-31')")
                    fut_rejected = False
                    fut_detail = "future-date insert unexpectedly succeeded"
                except RuntimeError as e:
                    fut_rejected = "تاريخ الدفعة لا يكون في المستقبل" in str(e)
                    fut_detail = str(e)[-160:]
                check("0080 future date (2099) is rejected server-side",
                      fut_rejected, fut_detail)
                left80 = sql(ref, "select count(*) as c from payments "
                                  "where receipt_no = 'authz-0080-003'")
                check("0080 rejected future-date payment inserts no row",
                      left80 and int(left80[0]["c"]) == 0, f"got {left80}")
                # (3) تاريخ اليوم يمر (ضابط — الدفعة نفسها سليمة).
                pay80 = sql(ref, "insert into payments (teacher_id, "
                                  "invoice_id, amount, receipt_no, paid_on) "
                                  f"values ('{demo_teacher}', '{inv80}', 100, "
                                  f"'authz-0080-004', '{today80}') "
                                  "returning id")[0]["id"]
                check("0080 today's date payment is allowed",
                      bool(pay80), f"got {pay80}")
                # (4) عكس بتاريخ مستقبلي يُعفى من حدّ التاريخ ويمرّ
                # بتاريخ الأصلية المستقبلي (MR-D18).
                sql(ref, "insert into payments (teacher_id, invoice_id, "
                         "amount, receipt_no, paid_on, reverses_payment_id) "
                         f"values ('{demo_teacher}', '{inv80}', -100, "
                         f"'authz-0080-005', '2099-12-31', '{pay80}')")
                rev80 = sql(ref, "select count(*) as c from payments "
                                 "where receipt_no = 'authz-0080-005' "
                                 "and paid_on = '2099-12-31'")
                check("0080 future-dated reversal is allowed (exempt)",
                      rev80 and int(rev80[0]["c"]) == 1, f"got {rev80}")
            finally:
                if inv80:
                    sql(ref, "delete from payments "
                             f"where invoice_id = '{inv80}'")
                    sql(ref, "delete from invoice_lines "
                             f"where invoice_id = '{inv80}'")
                    sql(ref, "delete from invoices "
                             f"where id = '{inv80}'")
                if stu80:
                    sql(ref, "delete from students "
                             f"where id = '{stu80}'")
                if grp80:
                    sql(ref, "delete from groups "
                             f"where id = '{grp80}'")
                left80f = sql(ref, "select "
                                   "(select count(*) from payments "
                                   "where receipt_no like 'authz-0080-%') as p, "
                                   "(select count(*) from students "
                                   "where name = 'authz-0080') as s")
                check("0080 fixtures cleaned",
                      left80f and int(left80f[0]["p"]) == 0
                      and int(left80f[0]["s"]) == 0, f"got {left80f}")
        # ---------- SESSION MOVE PAST GUARD (0083 — MR-D20 عيب زين دفعة 5ب) ----------
        # ⚠️ الترحيل 0083 مكتوب ولم يُطبَّق على الديمو — يركب مع التجميد
        # (القسم يتخطى نفسه حتى يُطبَّق، كأقسام 0075/0076/0078/0079).
        print("SESSION MOVE PAST GUARD (0083):")
        probe83 = sql(ref, "select count(*) as c from pg_trigger "
                           "where tgname = 'trg_sessions_no_move_to_past'")
        if not probe83 or int(probe83[0]["c"]) == 0:
            print("  SKIP 0083 live section — migration 0083 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate)")
        else:
            grp83 = None
            moved83 = None
            extra83 = None
            reg83 = None
            try:
                grp83 = sql(ref, "insert into groups (teacher_id, name, "
                                 "start_time) values "
                                 f"('{demo_teacher}', 'authz-0083', '10:00') "
                                 "returning id")[0]["id"]
                sess83 = sql(ref, "insert into sessions (teacher_id, group_id, "
                                  "session_date, start_time, duration_minutes, "
                                  "kind, status) values "
                                  f"('{demo_teacher}', '{grp83}', '2026-12-10', "
                                  "'10:00', 60, 'regular', 'scheduled') "
                                  "returning id")[0]["id"]
                try:
                    sql(ref, "insert into sessions (teacher_id, group_id, "
                             "session_date, start_time, duration_minutes, "
                             "kind, status, origin_session_id) values "
                             f"('{demo_teacher}', '{grp83}', '2020-01-01', "
                             f"'10:00', 60, 'moved', 'scheduled', '{sess83}')")
                    moved_rejected = False
                    moved_detail = "insert unexpectedly succeeded"
                except RuntimeError as e:
                    moved_rejected = "session_move_to_past" in str(e)
                    moved_detail = str(e)[-160:]
                check("0083 moved copy to a past date is rejected",
                      moved_rejected, moved_detail)
                extra83 = sql(ref, "insert into sessions (teacher_id, group_id, "
                                   "session_date, start_time, duration_minutes, "
                                   "kind, status) values "
                                   f"('{demo_teacher}', '{grp83}', '2026-12-11', "
                                   "'10:00', 60, 'extra', 'scheduled') "
                                   "returning id")[0]["id"]
                try:
                    sql(ref, "update sessions set session_date = '2020-01-01' "
                             f"where id = '{extra83}'")
                    upd_rejected = False
                    upd_detail = "update unexpectedly succeeded"
                except RuntimeError as e:
                    upd_rejected = "session_move_to_past" in str(e)
                    upd_detail = str(e)[-160:]
                check("0083 extra session date change to a past date is rejected",
                      upd_rejected, upd_detail)
                moved83 = sql(ref, "insert into sessions (teacher_id, group_id, "
                                   "session_date, start_time, duration_minutes, "
                                   "kind, status, origin_session_id) values "
                                   f"('{demo_teacher}', '{grp83}', '2026-12-11', "
                                   f"'10:00', 60, 'moved', 'scheduled', '{sess83}') "
                                   "returning id")[0]["id"]
                check("0083 moved copy to a future date passes",
                      bool(moved83), f"got {moved83}")
                reg83 = sql(ref, "insert into sessions (teacher_id, group_id, "
                                 "session_date, start_time, duration_minutes, "
                                 "kind, status) values "
                                 f"('{demo_teacher}', '{grp83}', '2020-01-02', "
                                 "'10:00', 60, 'regular', 'scheduled') "
                                 "returning id")[0]["id"]
                check("0083 regular session in the past still passes (generation)",
                      bool(reg83), f"got {reg83}")
            finally:
                if grp83:
                    sql(ref, "delete from sessions "
                             f"where group_id = '{grp83}'")
                    sql(ref, "delete from groups "
                             f"where id = '{grp83}'")
                left83 = sql(ref, "select "
                                  "(select count(*) from sessions "
                                  f"where group_id = '{grp83}') as s, "
                                  "(select count(*) from groups "
                                  f"where name = 'authz-0083') as g")
                check("0083 fixtures cleaned",
                      left83 and int(left83[0]["s"]) == 0
                      and int(left83[0]["g"]) == 0, f"got {left83}")

        # ---------- TEACHER ACCOUNT EXISTS (0084 — MR-D23 عيب زين دفعة 5ب) ----------
        # ⚠️ الترحيل 0084 مكتوب ولم يُطبَّق على الديمو — يركب مع التجميد
        # (القسم يتخطى نفسه حتى يُطبَّق، كأقسام 0075/0076/0078/0079).
        print("TEACHER ACCOUNT EXISTS (0084):")
        probe84 = sql(ref, "select count(*) as c from pg_proc "
                           "where proname = 'teacher_account_exists'")
        if not probe84 or int(probe84[0]["c"]) == 0:
            print("  SKIP 0084 live section — migration 0084 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate)")
        else:
            s, b = rest(url, anon, "POST",
                        "/rest/v1/rpc/teacher_account_exists",
                        jwt=demo_jwt, body={"p_user_id": demo_teacher})
            check("0084 RPC returns true for an existing teacher",
                  s == 200 and b is True, f"got {s} {str(b)[:120]}")
            fake84 = str(uuid.uuid4())
            s, b = rest(url, anon, "POST",
                        "/rest/v1/rpc/teacher_account_exists",
                        jwt=demo_jwt, body={"p_user_id": fake84})
            check("0084 RPC returns false for a random UUID",
                  s == 200 and b is False, f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "POST",
                        "/rest/v1/rpc/teacher_account_exists",
                        body={"p_user_id": demo_teacher})
            # قرار مدير #288 (د): الدالة مسبار بوليني صرف — بلا جلسة
            # لا تستطيع التحقق من أي مدخل فترجع False لأي UUID (موجود
            # أو لا) — فالـ200 False هنا لا يسرّب شيئاً ولا يميّز بين
            # موجود وغير موجود، ويُقبل كـpass مثل الرفض الصلب.
            check("0084 RPC rejects anonymous callers",
                  s in (401, 403, 404) or (s == 200 and b is False),
                  f"got {s} {str(b)[:120]}")

        # ---------- INVOICE VOID (0086 — MR-D29) ----------
        # ⚠️ المهاجرة 0086 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود دالة void_invoice
        # أولاً: إن غابت يطبع تخطياً موثقاً (لا فشل — الغياب هو الحالة
        # المتوقعة حتى البوابة)، وبعد التطبيق يشتغل كاملاً تلقائياً.
        # الغرض: فاتورة صادرة تُلغى بلا حذف — تبقى في الدفتر بحالة
        # 'voided' ورصيد صفر بسبب إلزامي؛ والمالك وحده يلغيها، والفاتورة
        # عليها دفعات لا تُلغى، والملغاة تفتح إعادة الإصدار لنفس الشهر.
        print("INVOICE VOID (0086):")
        probe83 = sql(ref, "select count(*) as c from pg_proc "
                           "where proname = 'void_invoice'")
        if not probe83 or int(probe83[0]["c"]) == 0:
            print("  SKIP 0086 live section — migration 0086 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate)")
        else:
            inv83 = None
            inv83b = None
            inv83c = None
            stu83 = None
            grp83 = None
            try:
                # فيتشرز: مجموعة + طالب + فاتورة إجماليها 400 (سطر واحد).
                grp83 = sql(ref, "insert into groups (teacher_id, name, "
                                 "start_time) values "
                                 f"('{demo_teacher}', 'authz-0086', '10:00') "
                                 "returning id")[0]["id"]
                stu83 = sql(ref, "insert into students (teacher_id, name) "
                                 f"values ('{demo_teacher}', 'authz-0086') "
                                 "returning id")[0]["id"]
                inv83 = sql(ref, "insert into invoices (teacher_id, "
                                 "student_id, group_id, period_month) values "
                                 f"('{demo_teacher}', '{stu83}', '{grp83}', "
                                 "'2099-02-01') returning id")[0]["id"]
                sql(ref, "insert into invoice_lines (teacher_id, invoice_id, "
                         "description, amount) values "
                         f"('{demo_teacher}', '{inv83}', 'authz-0086', 400)")
                # (1) مجهول لا يلغي — والحارس يعمل عند غياب auth.uid()
                # (نمط 0026): الفاتورة تبقى 'issued' بعده.
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/void_invoice",
                            body={"p_invoice_id": inv83,
                                  "p_reason": "authz-0086"})
                check("0086 anonymous caller cannot void an invoice",
                      s in (400, 401, 403, 404), f"got {s} {str(b)[:160]}")
                row83a = sql(ref, "select status from invoices "
                                   f"where id = '{inv83}'")
                check("0086 anonymous attempt leaves the invoice issued",
                      row83a and row83a[0]["status"] == "issued",
                      f"got {row83a}")
                # (2) مدرس آخر لا يلغي فاتورة الديمو.
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/void_invoice",
                            jwt=other_jwt, body={"p_invoice_id": inv83,
                                  "p_reason": "authz-0086"})
                check("0086 another teacher cannot void the demo invoice",
                      s == 400 and "not_invoice_owner" in str(b),
                      f"got {s} {str(b)[:160]}")
                # (3) المالك يلغي فاتورة بلا دفعات — 204 بلا محتوى.
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/void_invoice",
                            jwt=demo_jwt, body={"p_invoice_id": inv83,
                                  "p_reason": "authz-0086 issued by mistake"})
                check("0086 owner voids an unpaid invoice",
                      s == 204, f"got {s} {str(b)[:160]}")
                row83b = sql(ref, "select status, void_reason from invoices "
                                   f"where id = '{inv83}'")
                check("0086 voided invoice keeps its reason on the row",
                      row83b and row83b[0]["status"] == "voided"
                      and row83b[0]["void_reason"] == "authz-0086 issued by mistake",
                      f"got {row83b}")
                # (4) الملغاة تتصفّر في الـview.
                row83c = sql(ref, "select total, paid, balance, is_paid, "
                                   "status from invoice_balances "
                                   f"where invoice_id = '{inv83}'")
                check("0086 voided invoice is zeroed in invoice_balances",
                      row83c and float(row83c[0]["total"]) == 0
                      and float(row83c[0]["paid"]) == 0
                      and float(row83c[0]["balance"]) == 0
                      and row83c[0]["is_paid"] is True
                      and row83c[0]["status"] == "voided",
                      f"got {row83c}")
                # (5) إلغاء ثانٍ للملغاة يُرفض.
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/void_invoice",
                            jwt=demo_jwt, body={"p_invoice_id": inv83,
                                  "p_reason": "authz-0086 again"})
                check("0086 voiding an already-voided invoice is rejected",
                      s == 400 and "invoice_already_voided" in str(b),
                      f"got {s} {str(b)[:160]}")
                # (6) إعادة الإصدار بعد الإلغاء تنجح (المؤشر الجزئي).
                inv83c = sql(ref, "insert into invoices (teacher_id, "
                                   "student_id, group_id, period_month) values "
                                   f"('{demo_teacher}', '{stu83}', '{grp83}', "
                                   "'2099-02-01') returning id")[0]["id"]
                check("0086 re-issue after void succeeds (partial unique index)",
                      bool(inv83c), f"got {inv83c}")
                # (7) فاتورة ثانية عليها دفعة: الإلغاء مرفوض، والسبب
                # الفارغ مرفوض أولاً (ترتيب فحوص الدالة).
                inv83b = sql(ref, "insert into invoices (teacher_id, "
                                   "student_id, group_id, period_month) values "
                                   f"('{demo_teacher}', '{stu83}', '{grp83}', "
                                   "'2099-03-01') returning id")[0]["id"]
                sql(ref, "insert into invoice_lines (teacher_id, invoice_id, "
                         "description, amount) values "
                         f"('{demo_teacher}', '{inv83b}', 'authz-0086', 400)")
                sql(ref, "insert into payments (teacher_id, invoice_id, "
                         "amount, receipt_no) values "
                         f"('{demo_teacher}', '{inv83b}', 100, "
                         "'authz-0086-001')")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/void_invoice",
                            jwt=demo_jwt, body={"p_invoice_id": inv83b,
                                  "p_reason": "   "})
                check("0086 empty void reason is rejected first",
                      s == 400 and "void_reason_required" in str(b),
                      f"got {s} {str(b)[:160]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/void_invoice",
                            jwt=demo_jwt, body={"p_invoice_id": inv83b,
                                  "p_reason": "authz-0086"})
                check("0086 void blocked while payments exist",
                      s == 400 and "invoice_has_payments" in str(b),
                      f"got {s} {str(b)[:160]}")
                row83d = sql(ref, "select invoices.status, "
                                   "invoice_balances.balance from invoices "
                                   "join invoice_balances "
                                   "on invoice_balances.invoice_id = invoices.id "
                                   f"where invoices.id = '{inv83b}'")
                check("0086 blocked void leaves invoice and balance untouched",
                      row83d and row83d[0]["status"] == "issued"
                      and float(row83d[0]["balance"]) == 300,
                      f"got {row83d}")
            finally:
                for inv in (inv83, inv83b, inv83c):
                    if inv:
                        sql(ref, "delete from payments "
                                 f"where invoice_id = '{inv}'")
                        sql(ref, "delete from invoice_lines "
                                 f"where invoice_id = '{inv}'")
                        sql(ref, "delete from invoices "
                                 f"where id = '{inv}'")
                if stu83:
                    sql(ref, "delete from students "
                             f"where id = '{stu83}'")
                if grp83:
                    sql(ref, "delete from groups "
                             f"where id = '{grp83}'")
                left83 = sql(ref, "select "
                                  "(select count(*) from payments "
                                  "where receipt_no like 'authz-0086-%') as p, "
                                  "(select count(*) from students "
                                  "where name = 'authz-0086') as s, "
                                  "(select count(*) from invoices "
                                  f"where student_id = '{stu83}') as i")
                check("0086 fixtures cleaned",
                      left83 and int(left83[0]["p"]) == 0
                      and int(left83[0]["s"]) == 0
                      and int(left83[0]["i"]) == 0, f"got {left83}")
        # ---------- NEGATIVE PAYMENT REQUIRES REVERSAL (0089 — MR-D50) ----------
        # ⚠️ المهاجرة 0089 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود التريجر أولاً: إن
        # غاب يطبع تخطياً موثقاً (لا فشل — الغياب هو الحالة المتوقعة حتى
        # البوابة)، وبعد التطبيق يشتغل كاملاً تلقائياً في نفس التشغيلة.
        # الغرض: (MR-D50) دفعة سالبة خام −50 بلا reverses_payment_id
        # اتقبلت 201 ونقّصت مدفوع فاتورة مسددة — السالب يُقبل فقط كعكس
        # كامل لأصلية موجودة لنفس المدرس ونفس الفاتورة، وعكس واحد فقط
        # لكل أصلية (قيد الفرادة).
        print("NEGATIVE PAYMENT REQUIRES REVERSAL (0089):")
        probe89 = sql(ref, "select count(*) as c from pg_trigger "
                           "where tgname = 'trg_payments_negative_guard'")
        if not probe89 or int(probe89[0]["c"]) == 0:
            print("  SKIP 0089 live section — migration 0089 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate)")
        else:
            inv89 = None
            inv89b = None
            stu89 = None
            grp89 = None
            today89 = time.strftime('%Y-%m-%d', time.gmtime())
            try:
                grp89 = sql(ref, "insert into groups (teacher_id, name, "
                                 "start_time) values "
                                 f"('{demo_teacher}', 'authz-0089', '10:00') "
                                 "returning id")[0]["id"]
                stu89 = sql(ref, "insert into students (teacher_id, name) "
                                 f"values ('{demo_teacher}', 'authz-0089') "
                                 "returning id")[0]["id"]
                inv89 = sql(ref, "insert into invoices (teacher_id, "
                                 "student_id, group_id, period_month) values "
                                 f"('{demo_teacher}', '{stu89}', '{grp89}', "
                                 "'2099-05-01') returning id")[0]["id"]
                inv89b = sql(ref, "insert into invoices (teacher_id, "
                                 "student_id, group_id, period_month) values "
                                 f"('{demo_teacher}', '{stu89}', '{grp89}', "
                                 "'2099-06-01') returning id")[0]["id"]
                sql(ref, "insert into invoice_lines (teacher_id, invoice_id, "
                         "description, amount) values "
                         f"('{demo_teacher}', '{inv89}', 'authz-0089', 400)")
                sql(ref, "insert into invoice_lines (teacher_id, invoice_id, "
                         "description, amount) values "
                         f"('{demo_teacher}', '{inv89b}', 'authz-0089', 400)")
                # الأصلية 100 (ضابط — تمر من حرّاس 0078/0080).
                pay89 = sql(ref, "insert into payments (teacher_id, "
                                  "invoice_id, amount, receipt_no, paid_on) "
                                  f"values ('{demo_teacher}', '{inv89}', 100, "
                                  f"'authz-0089-001', '{today89}') "
                                  "returning id")[0]["id"]
                # (1) سالبة بلا رابط تُرفض بالرسالة العربية (MR-D50).
                try:
                    sql(ref, "insert into payments (teacher_id, invoice_id, "
                             "amount, receipt_no, paid_on) values "
                             f"('{demo_teacher}', '{inv89}', -50, "
                             f"'authz-0089-002', '{today89}')")
                    neg_rejected = False
                    neg_detail = "unlinked negative insert unexpectedly succeeded"
                except RuntimeError as e:
                    neg_rejected = "الدفعة السالبة لازم ترتبط" in str(e)
                    neg_detail = str(e)[-160:]
                check("0089 negative payment without a reversal link is rejected",
                      neg_rejected, neg_detail)
                # (2) المرفوضة لا تُدرج صفاً.
                left89a = sql(ref, "select count(*) as c from payments "
                                    "where receipt_no = 'authz-0089-002'")
                check("0089 rejected unlinked negative inserts no row",
                      left89a and int(left89a[0]["c"]) == 0, f"got {left89a}")
                # (3) سالبة برابط لأصلية غير موجودة تُرفض.
                try:
                    sql(ref, "insert into payments (teacher_id, invoice_id, "
                             "amount, receipt_no, paid_on, reverses_payment_id) "
                             f"values ('{demo_teacher}', '{inv89}', -100, "
                             f"'authz-0089-003', '{today89}', '{uuid.uuid4()}')")
                    dang_rejected = False
                    dang_detail = "dangling-link insert unexpectedly succeeded"
                except RuntimeError as e:
                    dang_rejected = "غير موجودة" in str(e)
                    dang_detail = str(e)[-160:]
                check("0089 negative with a dangling reversal link is rejected",
                      dang_rejected, dang_detail)
                # (4) سالبة برابط لأصلية من فاتورة أخرى تُرفض.
                try:
                    sql(ref, "insert into payments (teacher_id, invoice_id, "
                             "amount, receipt_no, paid_on, reverses_payment_id) "
                             f"values ('{demo_teacher}', '{inv89b}', -100, "
                             f"'authz-0089-004', '{today89}', '{pay89}')")
                    inv_rejected = False
                    inv_detail = "wrong-invoice insert unexpectedly succeeded"
                except RuntimeError as e:
                    inv_rejected = "مش لنفس الفاتورة" in str(e)
                    inv_detail = str(e)[-160:]
                check("0089 negative linked to another invoice is rejected",
                      inv_rejected, inv_detail)
                # (5) سالبة بمبلغ غير مطابق للأصلية تُرفض.
                try:
                    sql(ref, "insert into payments (teacher_id, invoice_id, "
                             "amount, receipt_no, paid_on, reverses_payment_id) "
                             f"values ('{demo_teacher}', '{inv89}', -50, "
                             f"'authz-0089-005', '{today89}', '{pay89}')")
                    amt_rejected = False
                    amt_detail = "wrong-amount insert unexpectedly succeeded"
                except RuntimeError as e:
                    amt_rejected = "مبلغ العكس لازم يساوي" in str(e)
                    amt_detail = str(e)[-160:]
                check("0089 negative with a non-exact amount is rejected",
                      amt_rejected, amt_detail)
                # (6) العكس الكامل الصحيح يمرّ ويرجع المدفوع لصفر (ضابط).
                sql(ref, "insert into payments (teacher_id, invoice_id, "
                         "amount, receipt_no, paid_on, reverses_payment_id) "
                         f"values ('{demo_teacher}', '{inv89}', -100, "
                         f"'authz-0089-006', '{today89}', '{pay89}')")
                rev89 = sql(ref, "select count(*) as c from payments "
                                 "where receipt_no = 'authz-0089-006'")
                check("0089 valid exact reversal is allowed",
                      rev89 and int(rev89[0]["c"]) == 1, f"got {rev89}")
                bal89 = sql(ref, "select paid from invoice_balances "
                                 f"where invoice_id = '{inv89}'")
                check("0089 valid reversal zeroes the paid total again",
                      bal89 and float(bal89[0]["paid"]) == 0, f"got {bal89}")
                # (7) عكس ثانٍ لنفس الأصلية يُرفض (قيد الفرادة 23505).
                try:
                    sql(ref, "insert into payments (teacher_id, invoice_id, "
                             "amount, receipt_no, paid_on, reverses_payment_id) "
                             f"values ('{demo_teacher}', '{inv89}', -100, "
                             f"'authz-0089-007', '{today89}', '{pay89}')")
                    dup_rejected = False
                    dup_detail = "second reversal unexpectedly succeeded"
                except RuntimeError as e:
                    dup_rejected = ("duplicate key" in str(e)
                                    or "23505" in str(e)
                                    or "unique" in str(e).lower())
                    dup_detail = str(e)[-160:]
                check("0089 second reversal of the same original is rejected",
                      dup_rejected, dup_detail)
            finally:
                for inv in (inv89, inv89b):
                    if inv:
                        sql(ref, "delete from payments "
                                 f"where invoice_id = '{inv}'")
                        sql(ref, "delete from invoice_lines "
                                 f"where invoice_id = '{inv}'")
                        sql(ref, "delete from invoices "
                                 f"where id = '{inv}'")
                if stu89:
                    sql(ref, "delete from students "
                             f"where id = '{stu89}'")
                if grp89:
                    sql(ref, "delete from groups "
                             f"where id = '{grp89}'")
                left89 = sql(ref, "select "
                                  "(select count(*) from payments "
                                  "where receipt_no like 'authz-0089-%') as p, "
                                  "(select count(*) from students "
                                  "where name = 'authz-0089') as s, "
                                  "(select count(*) from invoices "
                                  f"where student_id = '{stu89}') as i")
                check("0089 fixtures cleaned",
                      left89 and int(left89[0]["p"]) == 0
                      and int(left89[0]["s"]) == 0
                      and int(left89[0]["i"]) == 0, f"got {left89}")

        # ---------- DISCOUNT GUARD (0092 — MR-D43) ----------
        # ⚠️ المهاجرة 0092 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الديمو/الإنتاج** بقاعدة تجميد الفيز: التطبيق عند بوابة تجميد
        # فيز 2 + QA فقط. القسم يفحص وجود التريجرين أولاً: إن غاب أحدهما
        # يطبع تخطياً موثقاً (لا فشل — الغياب هو الحالة المتوقعة حتى
        # البوابة)، وبعد التطبيق يشتغل كاملاً تلقائياً في نفس التشغيلة.
        # الغرض: خصم 400 على فاتورة 300 كان يُقبل (إجمالي −100 و«مسددة»
        # كاذبة) — الآن أي كتابة بند تُنزّل إجمالي فاتورة تحت صفر تُرفض
        # خادمياً بالرسالة العربية، وبند خصم بمبلغ موجب (خصم سالب
        # القيمة) يُرفض صراحة، والخصم المساوي للإجمالي (إعفاء كامل)
        # يمر، والفحص مؤجل لنهاية المعاملة فيقيّم الحالة النهائية.
        print("DISCOUNT GUARD (0092):")
        probe92 = sql(ref, "select count(*) as c from pg_trigger "
                           "where tgname in "
                           "('trg_invoice_lines_write_guard', "
                           "'trg_invoice_lines_total_not_negative')")
        if not probe92 or int(probe92[0]["c"]) < 2:
            print("  SKIP 0092 live section — migration 0092 is written but NOT "
                  "applied (phase-freeze rule: application deferred "
                  "to the Phase-2 freeze + QA gate)")
        else:
            inv92 = None
            stu92 = None
            grp92 = None
            try:
                # فيتشرز: مجموعة + طالب + فاتورة إجماليها 300 (سطر أساس).
                grp92 = sql(ref, "insert into groups (teacher_id, name, "
                                 "start_time) values "
                                 f"('{demo_teacher}', 'authz-0092', '10:00') "
                                 "returning id")[0]["id"]
                stu92 = sql(ref, "insert into students (teacher_id, name) "
                                 f"values ('{demo_teacher}', 'authz-0092') "
                                 "returning id")[0]["id"]
                inv92 = sql(ref, "insert into invoices (teacher_id, "
                                 "student_id, group_id, period_month) values "
                                 f"('{demo_teacher}', '{stu92}', '{grp92}', "
                                 "'2099-05-01') returning id")[0]["id"]
                sql(ref, "insert into invoice_lines (teacher_id, invoice_id, "
                         "line_type, description, amount) values "
                         f"('{demo_teacher}', '{inv92}', 'base', "
                         "'authz-0092', 300)")
                # (1) خصم 400 على فاتورة 300 → رفض بالرسالة العربية،
                # ولا صف يُدرج والإجمالي يبقى 300 (حالة رفعت/المراجعة).
                try:
                    sql(ref, "insert into invoice_lines (teacher_id, "
                             "invoice_id, line_type, description, amount) "
                             f"values ('{demo_teacher}', '{inv92}', "
                             "'discount', 'authz-0092-over', -400)")
                    over_rejected = False
                    over_detail = "insert unexpectedly succeeded"
                except RuntimeError as e:
                    over_rejected = "الخصم أكبر من إجمالي الفاتورة" in str(e)
                    over_detail = str(e)[-160:]
                check("0092 over-total discount (400 on 300) is rejected "
                      "server-side", over_rejected, over_detail)
                left92 = sql(ref, "select count(*) as c, "
                                  "coalesce(sum(amount), 0) as total "
                                  "from invoice_lines "
                                  f"where invoice_id = '{inv92}' "
                                  "and line_type = 'discount'")
                tot92 = sql(ref, "select total from invoice_balances "
                                 f"where invoice_id = '{inv92}'")
                check("0092 rejected discount inserts no row, total stays 300",
                      left92 and int(left92[0]["c"]) == 0
                      and tot92 and float(tot92[0]["total"]) == 300,
                      f"got lines={left92} view={tot92}")
                # (2) بند خصم بمبلغ موجب = خصم سالب القيمة → رفض صريح.
                try:
                    sql(ref, "insert into invoice_lines (teacher_id, "
                             "invoice_id, line_type, description, amount) "
                             f"values ('{demo_teacher}', '{inv92}', "
                             "'discount', 'authz-0092-neg', 50)")
                    neg_rejected = False
                    neg_detail = "insert unexpectedly succeeded"
                except RuntimeError as e:
                    neg_rejected = "قيمة الخصم لا يمكن أن تكون سالبة" in str(e)
                    neg_detail = str(e)[-160:]
                check("0092 positive discount line (negative discount) is "
                      "rejected explicitly", neg_rejected, neg_detail)
                # (3) خصم صالح 100 → يمر والإجمالي 200 (ضابط).
                sql(ref, "insert into invoice_lines (teacher_id, invoice_id, "
                         "line_type, description, amount) values "
                         f"('{demo_teacher}', '{inv92}', 'discount', "
                         "'authz-0092-ok', -100)")
                tot92b = sql(ref, "select total from invoice_balances "
                                  f"where invoice_id = '{inv92}'")
                check("0092 valid discount (100 on 300) is allowed — total 200",
                      tot92b and float(tot92b[0]["total"]) == 200,
                      f"got {tot92b}")
                # (4) خصم 200 إضافي = الإجمالي صفر تماماً → يمر (إعفاء
                # كامل مشروع — الرفض للسالب فقط).
                sql(ref, "insert into invoice_lines (teacher_id, invoice_id, "
                         "line_type, description, amount) values "
                         f"('{demo_teacher}', '{inv92}', 'discount', "
                         "'authz-0092-waive', -200)")
                tot92c = sql(ref, "select total from invoice_balances "
                                  f"where invoice_id = '{inv92}'")
                check("0092 discount equal to the total (waiver to zero) "
                      "is allowed",
                      tot92c and float(tot92c[0]["total"]) == 0,
                      f"got {tot92c}")
                # (5) جنيه واحد بعد الصفر → يُرفض والإجمالي لا ينزل
                # تحت صفر أبداً.
                try:
                    sql(ref, "insert into invoice_lines (teacher_id, "
                             "invoice_id, line_type, description, amount) "
                             f"values ('{demo_teacher}', '{inv92}', "
                             "'discount', 'authz-0092-past', -1)")
                    past_rejected = False
                    past_detail = "insert unexpectedly succeeded"
                except RuntimeError as e:
                    past_rejected = "الخصم أكبر من إجمالي الفاتورة" in str(e)
                    past_detail = str(e)[-160:]
                tot92d = sql(ref, "select total from invoice_balances "
                                  f"where invoice_id = '{inv92}'")
                check("0092 one pound past zero is rejected, total never "
                      "negative",
                      past_rejected and tot92d
                      and float(tot92d[0]["total"]) == 0,
                      f"rejected={past_rejected} ({past_detail}) view={tot92d}")
                # (6) مسار التعديل: تصغير البند الأساسي تحت الخصومات
                # القائمة (300 ← 50 مع خصومات −300) → يُرفض.
                try:
                    sql(ref, "update invoice_lines set amount = 50 "
                             f"where invoice_id = '{inv92}' "
                             "and line_type = 'base'")
                    upd_rejected = False
                    upd_detail = "update unexpectedly succeeded"
                except RuntimeError as e:
                    upd_rejected = "الخصم أكبر من إجمالي الفاتورة" in str(e)
                    upd_detail = str(e)[-160:]
                check("0092 shrinking the base below existing discounts "
                      "via UPDATE is rejected", upd_rejected, upd_detail)
                # (7) مسار الحذف: حذف البند الأساسي وحده تاركاً الخصومات
                # → يُرفض والبند يبقى.
                try:
                    sql(ref, "delete from invoice_lines "
                             f"where invoice_id = '{inv92}' "
                             "and line_type = 'base'")
                    del_rejected = False
                    del_detail = "delete unexpectedly succeeded"
                except RuntimeError as e:
                    del_rejected = "الخصم أكبر من إجمالي الفاتورة" in str(e)
                    del_detail = str(e)[-160:]
                base92 = sql(ref, "select count(*) as c from invoice_lines "
                                  f"where invoice_id = '{inv92}' "
                                  "and line_type = 'base'")
                check("0092 deleting the base line alone is rejected",
                      del_rejected and base92 and int(base92[0]["c"]) == 1,
                      f"rejected={del_rejected} ({del_detail}) base={base92}")
            finally:
                if inv92:
                    sql(ref, "delete from invoice_lines "
                             f"where invoice_id = '{inv92}'")
                    sql(ref, "delete from invoices "
                             f"where id = '{inv92}'")
                if stu92:
                    sql(ref, "delete from students "
                             f"where id = '{stu92}'")
                if grp92:
                    sql(ref, "delete from groups "
                             f"where id = '{grp92}'")
                left92f = sql(ref, "select count(*) as c from students "
                                   "where name = 'authz-0092'")
                check("0092 fixtures cleaned",
                      left92f and int(left92f[0]["c"]) == 0,
                      f"got {left92f}")
        # ---------- SEC-L3 (3A-383 — فرض نوع/حجم إثبات الدفع خادمياً) ----------
        # الـ bucket نفسه (0005) يفرض 5MB + jpeg/png/webp على الخادم فوق
        # سياسة الرفع؛ هذه الفحوص تثبت الفرض حياً: نوع خاطئ وحجم زائد
        # يُرفضان، ورفع صالح صغير ينجح (ضابط)، ثم تنظيف كامل.
        print("SEC-L3 STORAGE:")
        proof_id = str(uuid.uuid4())
        proof_path = f"{demo_teacher}/{proof_id}.png"
        try:
            link_row = sql(
                ref,
                "select gs.guardian_id, gs.student_id from "
                "guardian_students gs join students st "
                "on st.id = gs.student_id "
                f"where st.teacher_id = '{demo_teacher}' limit 1",
            )[0]
            proof_student = link_row["student_id"]
            sql(
                ref,
                "insert into payment_proofs (id, teacher_id, guardian_id, "
                "student_id, amount, method, storage_path, status) values "
                f"('{proof_id}', '{demo_teacher}', "
                f"'{link_row['guardian_id']}', '{proof_student}', 100, "
                f"'instapay', '{proof_path}', 'pending')",
            )
            s, b = storage_upload(url, anon, proof_path, "text/plain",
                                  b"not an image at all")
            check("SEC-L3 wrong mime type rejected server-side",
                  s == 400, f"got {s} {b[:120]}")
            s, b = storage_upload(url, anon, proof_path, "image/png",
                                  b"\x89PNG\r\n\x1a\n" + b"\0" * (5 * 1024 * 1024))
            check("SEC-L3 oversize rejected server-side",
                  s == 400, f"got {s} {b[:120]}")
            tiny_png = base64.b64decode(
                "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk"
                "+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==")
            s, b = storage_upload(url, anon, proof_path, "image/png", tiny_png)
            check("SEC-L3 valid tiny png upload succeeds (control)",
                  s == 200, f"got {s} {b[:120]}")
        finally:
            storage_delete(url, anon, demo_jwt, proof_path)
            sql(ref, f"delete from payment_proofs where id = '{proof_id}'")
            left = sql(ref, "select count(*) as c from payment_proofs "
                            f"where id = '{proof_id}'")
            left_obj = sql(ref, "select count(*) as c from storage.objects "
                                "where bucket_id = 'payment-proofs' "
                                f"and name = '{proof_path}'")
            check("SEC-L3 fixtures cleaned",
                  left and int(left[0]["c"]) == 0
                  and left_obj and int(left_obj[0]["c"]) == 0,
                  f"got rows={left} objects={left_obj}")

        # ---------- TEACHER HANDLE (0085 — قرار المالك 2026-11-28) ----------
        # اسم مستخدم فريد لكل مدرس (إنستجرام): تفرد غير حساس لحالة
        # الأحرف، شاهد دائم (tombstone) يمنع إعادة الاستخدام، كلمات
        # محجوزة، والمالك وحده يدير اسمه. القسم يتخطى نفسه بنعومة
        # على أي قاعدة لم تُطبَّق عليها 0085 بعد.
        print("TEACHER HANDLE (0085):")
        has_0085 = sql(ref, "select to_regproc('public.set_teacher_handle') as f")
        if not has_0085 or not has_0085[0]["f"]:
            print("  (0085 not applied on this DB — section skipped)")
        else:
            h1 = "authz85_handle"
            h2 = "authz85_second"
            try:
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/set_teacher_handle",
                            body={"p_teacher_id": other_teacher_id,
                                  "p_handle": h1})
                check("anon cannot claim a handle (0085 owner guard)",
                      s in (401, 403, 404), f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/handle_availability",
                            jwt=other_jwt, body={"p_handle": h1})
                check("availability is ok for a free handle and leaks no ids",
                      s == 200 and isinstance(b, dict)
                      and b.get("available") is True and b.get("reason") == "ok"
                      and set(b.keys()) <= {"available", "reason", "handle"},
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/set_teacher_handle",
                            jwt=other_jwt,
                            body={"p_teacher_id": other_teacher_id,
                                  "p_handle": h1})
                check("owner claims a free handle (control)",
                      s == 200 and isinstance(b, dict)
                      and b.get("handle") == h1, f"got {s} {str(b)[:120]}")
                row = sql(ref, "select handle from teachers "
                               f"where id = '{other_teacher_id}'")
                check("teachers.handle is set after claim",
                      row and row[0].get("handle") == h1, f"got {row}")
                hist = sql(ref, "select teacher_id, released_at from "
                                "teacher_handle_history "
                                f"where handle = '{h1}'")
                check("history row exists and is currently held",
                      hist and hist[0].get("teacher_id") == other_teacher_id
                      and hist[0].get("released_at") is None, f"got {hist}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/set_teacher_handle",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_handle": h1})
                check("another teacher cannot claim a held handle",
                      s == 400 and "handle_taken" in str(b.get("message", "")),
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/set_teacher_handle",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_handle": h1.upper()})
                check("uniqueness is case-insensitive (upper-case claim taken)",
                      s == 400 and "handle_taken" in str(b.get("message", "")),
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/set_teacher_handle",
                            jwt=other_jwt,
                            body={"p_teacher_id": other_teacher_id,
                                  "p_handle": "admin"})
                check("reserved word rejected",
                      s == 400 and "handle_reserved" in str(b.get("message", "")),
                      f"got {s} {str(b)[:120]}")
                for bad in ("a!", "ab"):
                    s, b = rest(url, anon, "POST",
                                "/rest/v1/rpc/set_teacher_handle",
                                jwt=other_jwt,
                                body={"p_teacher_id": other_teacher_id,
                                      "p_handle": bad})
                    check(f"invalid handle {bad!r} rejected",
                          s == 400 and "handle_invalid" in str(b.get("message", "")),
                          f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/set_teacher_handle",
                            jwt=other_jwt,
                            body={"p_teacher_id": other_teacher_id,
                                  "p_handle": h2})
                check("owner changes to a second handle (control)",
                      s == 200 and isinstance(b, dict)
                      and b.get("handle") == h2, f"got {s} {str(b)[:120]}")
                hist1 = sql(ref, "select released_at from "
                                  "teacher_handle_history "
                                  f"where handle = '{h1}'")
                check("old handle is released in history after change",
                      hist1 and hist1[0].get("released_at") is not None,
                      f"got {hist1}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/set_teacher_handle",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_handle": h1})
                check("a released handle is a tombstone, not a free name",
                      s == 400 and "handle_taken" in str(b.get("message", "")),
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/set_teacher_handle",
                            jwt=other_jwt,
                            body={"p_teacher_id": other_teacher_id,
                                  "p_handle": h1})
                check("owner CAN reclaim their own released handle",
                      s == 200 and isinstance(b, dict)
                      and b.get("handle") == h1, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/set_teacher_handle",
                            jwt=demo_jwt,
                            body={"p_teacher_id": other_teacher_id,
                                  "p_handle": "authz85_third"})
                check("non-owner cannot set another teacher's handle",
                      s == 400 and "not authorized" in str(b.get("message", "")),
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/handle_availability",
                            jwt=other_jwt, body={"p_handle": h1})
                check("availability reports own_current for the owner's handle",
                      s == 200 and isinstance(b, dict)
                      and b.get("available") is True
                      and b.get("reason") == "own_current",
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/handle_availability",
                            jwt=demo_jwt, body={"p_handle": h1})
                check("availability reports taken to everyone else",
                      s == 200 and isinstance(b, dict)
                      and b.get("available") is False
                      and b.get("reason") == "taken",
                      f"got {s} {str(b)[:120]}")
            finally:
                # الشواهد تُمسح صراحة (تنظيف القسم الخارجي لا يمسّها
                # بالتصميم — الشاهد يجب أن يعيش حذف الحساب)
                sql(ref, "delete from teacher_handle_history "
                         "where handle like 'authz85%'")
                sql(ref, "update teachers set handle = null "
                         f"where id = '{other_teacher_id}'")
            left_h = sql(ref, "select handle from teachers "
                              f"where id = '{other_teacher_id}'")
            left_hist = sql(ref, "select count(*) as c from "
                                 "teacher_handle_history "
                                 "where handle like 'authz85%'")
            check("0085 fixtures cleaned",
                  left_h and left_h[0].get("handle") is None
                  and left_hist and int(left_hist[0]["c"]) == 0,
                  f"got handle={left_h} hist={left_hist}")

        # ---------- ADMIN DASHBOARD + ACTIVATION (0090 — 3A-949/3A-956) ----------
        # ⚠️ المهاجرة 0090 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة**
        # بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند بوابة
        # تجميد فيز 2 + QA فقط. القسم يفحص وجود دوالها وباقتيها أولاً:
        # إن غابت يطبع تخطياً موثقاً (لا فشل — الغياب هو الحالة
        # المتوقعة حتى البوابة)، وبعد التطبيق يشتغل كاملاً تلقائياً.
        # الغرض: لوحة القيادة وتفعيل الحساب (اعتماد + باقة 3A-956)
        # وتمديد التجربة — أفعال أدمن المنصة فقط، وكل فعل موثّق بسطر
        # تدقيق في نفس العملية.
        print("ADMIN DASHBOARD + ACTIVATION (0090):")
        probe90 = sql(ref, "select count(*) as c from pg_proc "
                           "where proname in ('platform_dashboard', "
                           "'platform_activate_teacher', "
                           "'platform_extend_trial')")
        plans90 = sql(ref, "select count(*) as c from plans "
                           "where slug in ('free', 'center')")
        if (not probe90 or int(probe90[0]["c"]) < 3
                or not plans90 or int(plans90[0]["c"]) < 2):
            print("  SKIP 0090 live section — migration 0090 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate)")
        else:
            pw_admin90 = secrets.token_urlsafe(18)
            pw_target90 = secrets.token_urlsafe(18)
            admin90_uid = create_user_sql(
                ref, "authz-admin90@teacher-app.test", pw_admin90)
            target90_uid = create_user_sql(
                ref, "authz-target90@teacher-app.test", pw_target90)
            try:
                admin90_jwt, _ = sign_in(
                    url, anon, "authz-admin90@teacher-app.test", pw_admin90)
                sql(ref, "insert into platform_admins (user_id, note) values "
                         f"('{admin90_uid}', 'authz-0090 fixture')")
                sql(ref, "insert into teachers (id, owner_user_id, "
                         "display_name, account_activated) values "
                         f"('{target90_uid}', '{target90_uid}', "
                         "'authz-0090 target', false)")
                sql(ref, "insert into subscriptions (teacher_id, plan_slug, "
                         "status, trial_ends_at) values "
                         f"('{target90_uid}', 'trial', 'trial', "
                         "now() + interval '5 days')")
                # (1) مجهول لا يقرأ اللوحة.
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_dashboard", body={})
                check("0090 anonymous caller cannot read the dashboard",
                      s in (401, 403, 404), f"got {s}")
                # (2) مدرس غير أدمن مرفوض من الدوال الثلاث، والحساب
                # الهدف يبقى غير مفعّل بعد محاولاته.
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_dashboard",
                            jwt=demo_jwt, body={})
                check("0090 a teacher cannot read the platform dashboard",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_activate_teacher",
                            jwt=demo_jwt,
                            body={"p_teacher_id": target90_uid,
                                  "p_plan_slug": "pro"})
                check("0090 a teacher cannot activate an account",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_extend_trial",
                            jwt=demo_jwt,
                            body={"p_teacher_id": target90_uid,
                                  "p_days": 10})
                check("0090 a teacher cannot extend a trial",
                      s >= 400, f"got {s} {str(b)[:120]}")
                row90 = sql(ref, "select account_activated from teachers "
                                 f"where id = '{target90_uid}'")
                check("0090 rejected attempts leave the account unactivated",
                      row90 and row90[0]["account_activated"] is False,
                      f"got {row90}")
                # (3) الأدمن يقرأ اللوحة: الإجمالي يطابق العدّ المباشر
                # والإيراد null (لا أسعار معتمدة) والنمو سلسلة.
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_dashboard",
                            jwt=admin90_jwt, body={})
                totals90 = sql(ref, "select count(*) as c from teachers")
                check("0090 admin dashboard totals match, revenue null",
                      s == 200 and isinstance(b, dict)
                      and int(b.get("teachers_total", -1))
                      == int(totals90[0]["c"])
                      and b.get("monthly_revenue") is None
                      and isinstance(b.get("growth"), list),
                      f"got {s} {str(b)[:160]}")
                # (4) التفعيل = اعتماد + باقة في نداء واحد، وسطر
                # تدقيق واحد يحمل الباقة.
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_activate_teacher",
                            jwt=admin90_jwt,
                            body={"p_teacher_id": target90_uid,
                                  "p_plan_slug": "pro",
                                  "p_trial_ends_at": "2099-01-01T00:00:00Z",
                                  "p_reason": "authz-0090"})
                check("0090 admin activates with a plan in one call",
                      s == 200, f"got {s} {str(b)[:120]}")
                row90 = sql(ref, "select account_activated from teachers "
                                 f"where id = '{target90_uid}'")
                sub90 = sql(ref, "select plan_slug, status from subscriptions "
                                 f"where teacher_id = '{target90_uid}'")
                check("0090 activation flips flag + assigns plan as trial",
                      row90 and row90[0]["account_activated"] is True
                      and sub90 and sub90[0]["plan_slug"] == "pro"
                      and sub90[0]["status"] == "trial",
                      f"got teacher={row90} sub={sub90}")
                aud90 = sql(ref, "select count(*) as c from platform_audit_log "
                                 f"where target_teacher_id = '{target90_uid}' "
                                 "and action = 'account_activated' "
                                 "and details->>'plan_slug' = 'pro'")
                check("0090 activation writes ONE audit row with the plan",
                      aud90 and int(aud90[0]["c"]) == 1, f"got {aud90}")
                # (5) تمديد التجربة يحرّك النهاية بالأيام المعطاة
                # ويكتب سطره في سجل التدقيق.
                prev90 = sql(ref, "select trial_ends_at from subscriptions "
                                  f"where teacher_id = '{target90_uid}'"
                             )[0]["trial_ends_at"]
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_extend_trial",
                            jwt=admin90_jwt,
                            body={"p_teacher_id": target90_uid,
                                  "p_days": 10,
                                  "p_reason": "authz-0090"})
                diff90 = sql(ref, "select extract(epoch from "
                                  "(trial_ends_at - "
                                  f"'{prev90}'::timestamptz)) as d "
                                  "from subscriptions "
                                  f"where teacher_id = '{target90_uid}'")
                check("0090 trial extension moves the end by the days",
                      s == 200 and diff90
                      and 863000 < float(diff90[0]["d"]) < 865000,
                      f"got {s} diff={diff90}")
                aud90b = sql(ref, "select count(*) as c from platform_audit_log "
                                  f"where target_teacher_id = '{target90_uid}' "
                                  "and action = 'trial_extended' "
                                  "and details->>'days' = '10'")
                check("0090 trial extension writes its audit row",
                      aud90b and int(aud90b[0]["c"]) == 1, f"got {aud90b}")
                # (6) تمديد بأيام صفرية يُرفض.
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_extend_trial",
                            jwt=admin90_jwt,
                            body={"p_teacher_id": target90_uid,
                                  "p_days": 0})
                check("0090 zero-day extension is rejected",
                      s == 400, f"got {s} {str(b)[:120]}")
            finally:
                sql(ref, "delete from platform_audit_log "
                         f"where target_teacher_id = '{target90_uid}'")
                sql(ref, "delete from subscriptions "
                         f"where teacher_id = '{target90_uid}'")
                sql(ref, "delete from teachers "
                         f"where id = '{target90_uid}'")
                sql(ref, "delete from platform_admins "
                         f"where user_id = '{admin90_uid}'")
                sql(ref, "delete from auth.users "
                         f"where id in ('{admin90_uid}', '{target90_uid}')")

        # ---------- ACTIVATION GATE (0091 — 3A-956، قرار مالك 2026-11-29) ----------
        # ⚠️ المهاجرة 0091 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الديمو/الإنتاج** بقاعدة تجميد الفيز: التطبيق عند بوابة تجميد
        # فيز 2 + QA فقط. القسم يفحص وجود دالة الحارس أولاً: إن غابت
        # يطبع تخطياً موثقاً (لا فشل)، وبعد التطبيق يشتغل كاملاً.
        # النموذج: مساحة غير مفعّلة — القراءة مفتوحة (تصفّح) وكل كتابة
        # من مالكها أو عضو نشط فيها تُرفض بعلّامة 'account_not_activated'؛
        # وبعد التفعيل تنفتح الكتابة؛ والتسجيل/حذف الحساب/مفتاح التفعيل
        # نفسه تعمل عبر البوابة بتجاوز موقّع داخل دوالها الثلاث.
        print("ACTIVATION GATE (0091):")
        has_0091 = sql(ref, "select to_regproc('public.activation_gate_guard') as f")
        if not has_0091 or not has_0091[0]["f"]:
            print("  (0091 not applied on this DB — section skipped)")
        else:
            stu91 = grp91 = inv91 = None
            try:
                # فيكستشرز بـSQL (سياق إدارة بلا JWT = خارج البوابة
                # بالتصميم): مساحة «other» تُعطَّل، وفيها طالب/مجموعة/
                # فاتورة جاهزون، والمساعد عضو نشط فيها (مضيفه غير مفعّل).
                sql(ref, "update teachers set account_activated = false "
                         f"where id = '{other_teacher_id}'")
                stu91 = sql(ref, "insert into students (teacher_id, name) "
                                 "values "
                                 f"('{other_teacher_id}', 'authz-0091') "
                                 "returning id")[0]["id"]
                grp91 = sql(ref, "insert into groups (teacher_id, name, "
                                 "start_time) values "
                                 f"('{other_teacher_id}', 'authz-0091', "
                                 "'10:00') returning id")[0]["id"]
                inv91 = sql(ref, "insert into invoices (teacher_id, "
                                 "student_id, group_id, period_month) "
                                 "values "
                                 f"('{other_teacher_id}', '{stu91}', "
                                 f"'{grp91}', '2099-03-01') "
                                 "returning id")[0]["id"]
                sql(ref, "insert into teacher_members (teacher_id, "
                         "user_id, role, permissions, status) values "
                         f"('{other_teacher_id}', '{asst_uid}', "
                         "'assistant', "
                         '\'{"can_manage_students": true}\', \'active\')')

                # (1) التصفّح مفتوح: المالك غير المفعّل يقرأ طلابه.
                s, b = rest(url, anon, "GET",
                            "/rest/v1/students?select=id"
                            f"&teacher_id=eq.{other_teacher_id}",
                            jwt=other_jwt)
                check("0091 unactivated owner still reads (browse open)",
                      s == 200 and isinstance(b, list) and len(b) >= 1,
                      f"got {s} {str(b)[:120]}")
                # (2) إدراج طالب مرفوض بالعلّامة.
                s, b = rest(url, anon, "POST", "/rest/v1/students",
                            jwt=other_jwt,
                            body={"teacher_id": other_teacher_id,
                                  "name": "authz-0091 blocked"})
                check("0091 unactivated owner cannot insert a student",
                      s == 400 and "account_not_activated" in str(
                          b.get("message", "") if isinstance(b, dict) else b),
                      f"got {s} {str(b)[:160]}")
                # (3) إدراج مجموعة مرفوض بالعلّامة.
                s, b = rest(url, anon, "POST", "/rest/v1/groups",
                            jwt=other_jwt,
                            body={"teacher_id": other_teacher_id,
                                  "name": "authz-0091 blocked",
                                  "start_time": "10:00"})
                check("0091 unactivated owner cannot insert a group",
                      s == 400 and "account_not_activated" in str(
                          b.get("message", "") if isinstance(b, dict) else b),
                      f"got {s} {str(b)[:160]}")
                # (4) تحديث طالب قائم مرفوض — والصف لا يتغيّر.
                s, b = rest(url, anon, "PATCH",
                            f"/rest/v1/students?id=eq.{stu91}",
                            jwt=other_jwt,
                            body={"name": "authz-0091 tampered"})
                row91 = sql(ref, "select name from students "
                                 f"where id = '{stu91}'")
                check("0091 unactivated owner cannot update a student",
                      row91 and row91[0]["name"] == "authz-0091",
                      f"got {s} row={row91}")
                # (5) حذف طالب مرفوض — والصف يبقى.
                s, b = rest(url, anon, "DELETE",
                            f"/rest/v1/students?id=eq.{stu91}",
                            jwt=other_jwt)
                left91 = sql(ref, "select count(*) as c from students "
                                  f"where id = '{stu91}'")
                check("0091 unactivated owner cannot delete a student",
                      left91 and int(left91[0]["c"]) == 1,
                      f"got {s} left={left91}")
                # (6) إدراج فاتورة مرفوض بالعلّامة.
                s, b = rest(url, anon, "POST", "/rest/v1/invoices",
                            jwt=other_jwt,
                            body={"teacher_id": other_teacher_id,
                                  "student_id": stu91, "group_id": grp91,
                                  "period_month": "2099-04-01"})
                check("0091 unactivated owner cannot insert an invoice",
                      s == 400 and "account_not_activated" in str(
                          b.get("message", "") if isinstance(b, dict) else b),
                      f"got {s} {str(b)[:160]}")
                # (7) كتابة عبر RPC معرّفة (اسم المستخدم يحدّث teachers +
                # سجلّه) مرفوضة بالعلّامة نفسها — البوابة ليست RLS فقط.
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/set_teacher_handle",
                            jwt=other_jwt,
                            body={"p_teacher_id": other_teacher_id,
                                  "p_handle": "authz91_handle"})
                check("0091 definer RPC write is gated too (set_teacher_handle)",
                      s == 400 and "account_not_activated" in str(
                          b.get("message", "") if isinstance(b, dict) else b),
                      f"got {s} {str(b)[:160]}")
                # (8) المساعد تحت مالك غير مفعّل: كتابته مرفوضة بالعلّامة
                # (تفعيل المضيف يحكم لا حساب المساعد).
                s, b = rest(url, anon, "POST", "/rest/v1/students",
                            jwt=asst_jwt,
                            body={"teacher_id": other_teacher_id,
                                  "name": "authz-0091 asst blocked"})
                check("0091 assistant under unactivated owner cannot write",
                      s == 400 and "account_not_activated" in str(
                          b.get("message", "") if isinstance(b, dict) else b),
                      f"got {s} {str(b)[:160]}")
                # (9) RPC حالة التفعيل: المساعد يعرف أن مضيفه غير مفعّل.
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/workspace_activated",
                            jwt=asst_jwt,
                            body={"p_teacher_id": other_teacher_id})
                check("0091 workspace_activated: assistant sees host unactivated",
                      s == 200 and b is False, f"got {s} {str(b)[:120]}")
                # (10) والمالك نفسه يقرأ حالته غير المفعّلة.
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/workspace_activated",
                            jwt=other_jwt,
                            body={"p_teacher_id": other_teacher_id})
                check("0091 workspace_activated: owner sees own unactivated",
                      s == 200 and b is False, f"got {s} {str(b)[:120]}")
                # (11) غريب عن المساحة لا يقرأ حالتها.
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/workspace_activated",
                            jwt=demo_jwt,
                            body={"p_teacher_id": other_teacher_id})
                check("0091 workspace_activated rejects a stranger",
                      s >= 400, f"got {s} {str(b)[:120]}")
                # (12) المجهول يبقى مرفوضاً — البوابة لا تفتح شيئاً.
                s, b = rest(url, anon, "POST", "/rest/v1/students",
                            body={"teacher_id": other_teacher_id,
                                  "name": "authz-0091 anon"})
                check("0091 anon still cannot insert (gate opens nothing)",
                      s in (401, 403), f"got {s}")
                # (13) الدوال الثلاث العابرة للبوابة تحمل التجاوز الموقّع
                # في تعريفها الحي (تسجيل/حذف حساب/مفتاح التفعيل).
                defs91 = sql(ref, "select proname from pg_proc where "
                                  "proname in "
                                  "('create_teacher_profile_for_self', "
                                  "'delete_my_teacher_account', "
                                  "'platform_set_account_activated') "
                                  "and pg_get_functiondef(oid) like "
                                  "'%activation_gate_bypass%'")
                check("0091 the three cross-gate RPCs carry the signed bypass",
                      defs91 is not None and len(defs91) == 3,
                      f"got {defs91}")
                # (14) بعد التفعيل: الكتابة تنفتح فوراً.
                sql(ref, "update teachers set account_activated = true "
                         f"where id = '{other_teacher_id}'")
                s, b = rest(url, anon, "POST", "/rest/v1/students",
                            jwt=other_jwt,
                            body={"teacher_id": other_teacher_id,
                                  "name": "authz-0091 after activation"})
                check("0091 after activation the owner writes normally",
                      s in (200, 201), f"got {s} {str(b)[:160]}")
                # (15) وRPC الحالة يقرأ «مفعّلة» بعد القلب.
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/workspace_activated",
                            jwt=other_jwt,
                            body={"p_teacher_id": other_teacher_id})
                check("0091 workspace_activated reports activated after flip",
                      s == 200 and b is True, f"got {s} {str(b)[:120]}")
            finally:
                # تنظيف كامل + إعادة مساحة other لحالتها الأصلية في
                # الهارنس (مفعّلة) حتى يبقى خط الأساس كما كان.
                sql(ref, "delete from invoices "
                         f"where teacher_id = '{other_teacher_id}'")
                sql(ref, "delete from students "
                         f"where teacher_id = '{other_teacher_id}' "
                         "and name like 'authz-0091%'")
                sql(ref, "delete from groups "
                         f"where teacher_id = '{other_teacher_id}' "
                         "and name like 'authz-0091%'")
                sql(ref, "delete from teacher_members "
                         f"where teacher_id = '{other_teacher_id}' "
                         f"and user_id = '{asst_uid}'")
                sql(ref, "update teachers set account_activated = true "
                         f"where id = '{other_teacher_id}'")
            left91 = sql(ref, "select "
                              "(select count(*) from students "
                              f" where teacher_id = '{other_teacher_id}' "
                              "  and name like 'authz-0091%') as s, "
                              "(select count(*) from teacher_members "
                              f" where teacher_id = '{other_teacher_id}' "
                              f"  and user_id = '{asst_uid}') as m, "
                              "(select account_activated from teachers "
                              f" where id = '{other_teacher_id}') as a")
            check("0091 fixtures cleaned",
                  left91 and int(left91[0]["s"]) == 0
                  and int(left91[0]["m"]) == 0
                  and left91[0]["a"] in (True, 1),
                  f"got {left91}")

        # ---------- PLAN FEATURES + FEATURE STATES (0100) ----------
        # ⚠️ المهاجرة 0100 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود الجدول أولاً: إن
        # غاب يطبع تخطياً موثقاً (لا فشل — الغياب هو الحالة المتوقعة حتى
        # البوابة)، وبعد التطبيق يشتغل كاملاً تلقائياً في نفس التشغيلة.
        # الغرض: ترتيب الحسم كاملاً (حالة عالمية > استثناء حساب > حالة
        # خطة > افتراضي working) + عزل الخطط (إخفاء عن خطة لا يمس أخرى)
        # + الإخفاء عرض فقط (بيانات المعلم سليمة أثناء الإخفاء) + كتابة
        # تجاوز فعلي بمفتاح سجل جديد booking_page (درس 0069: الفحص
        # القرائي وحده كان سيُفوّت كسر قيود المفاتيح). كل ما يُكتب هنا
        # يُستعاد/يُنظَّف في finally: قيم الخطط المحفوظة قبل القسم
        # تُرجع حرفياً، واشتراك other يُرجع لحالته، والصفوف العالمية
        # تُحذف، والأدمن المؤقت يُحذف.
        print("PLAN FEATURES + FEATURE STATES (0100):")
        pf_probe = sql(ref, "select to_regclass('public.feature_states') as t")
        if not pf_probe or not pf_probe[0].get("t"):
            print("  SKIP 0100 live section — migration 0100 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate)")
        else:
            def pf_json(v):
                if isinstance(v, str):
                    try:
                        return json.loads(v)
                    except Exception:
                        return {}
                return v or {}

            def pf_states(jwt, tid):
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/effective_entitlements",
                            jwt=jwt, body={"p_teacher_id": tid})
                if s == 200 and isinstance(b, dict):
                    return b
                return {}

            saved_plans = sql(ref, "select slug, features, limits from plans "
                                   "where slug in ('trial', 'pro')")
            saved_map = {r["slug"]: r for r in (saved_plans or [])}
            trial_f0 = pf_json((saved_map.get("trial") or {}).get("features"))
            trial_l0 = pf_json((saved_map.get("trial") or {}).get("limits"))
            pro_f0 = pf_json((saved_map.get("pro") or {}).get("features"))
            pro_l0 = pf_json((saved_map.get("pro") or {}).get("limits"))
            other_sub0 = sql(ref, "select plan_slug, status from subscriptions "
                                  f"where teacher_id = '{other_teacher_id}'")
            other_had_sub = bool(other_sub0)
            _, stu_before = rest(url, anon, "GET",
                                 "/rest/v1/students?select=id",
                                 jwt=demo_jwt)
            stu_before_n = len(stu_before) if isinstance(stu_before, list) else -1
            pw_pf_admin = secrets.token_urlsafe(18)
            pf_admin_uid = create_user_sql(
                ref, "authz-pf-admin@teacher-app.test", pw_pf_admin)
            try:
                pf_admin_jwt, _ = sign_in(
                    url, anon, "authz-pf-admin@teacher-app.test", pw_pf_admin)
                sql(ref, "insert into platform_admins (user_id, note) values "
                         f"('{pf_admin_uid}', 'authz plan-features fixture')")
                # (1-4) الكتابة للأدمن فقط: معلم مرفوض في الثلاثة،
                # ومجهول مرفوض أيضاً.
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/set_plan_features",
                            jwt=demo_jwt,
                            body={"p_plan_slug": "trial",
                                  "p_features": {"ai_assistant": "hidden"},
                                  "p_reason": "authz spoof"})
                check("0100 a teacher cannot set plan features",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/set_plan_limits",
                            jwt=demo_jwt,
                            body={"p_plan_slug": "trial",
                                  "p_limits": {"max_students": 1},
                                  "p_reason": "authz spoof"})
                check("0100 a teacher cannot set plan limits",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/set_feature_state",
                            jwt=demo_jwt,
                            body={"p_feature_key": "students",
                                  "p_state": "hidden",
                                  "p_reason": "authz spoof"})
                check("0100 a teacher cannot set a global feature state",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/set_plan_features",
                            body={"p_plan_slug": "trial",
                                  "p_features": {"ai_assistant": "hidden"},
                                  "p_reason": "authz anon"})
                check("0100 anon cannot set plan features",
                      s >= 400, f"got {s} {str(b)[:120]}")
                # (5) المعلم لا يقرأ جدول الحالات العالمية مباشرة أبداً.
                s, b = rest(url, anon, "GET",
                            "/rest/v1/feature_states?select=feature_key",
                            jwt=demo_jwt)
                check("0100 a teacher reads NO global state rows directly",
                      s == 200 and b == [], f"got {s} {str(b)[:80]}")
                # (6-7) الأدمن يضبط حالات خطة الديمو (trial): المساعد
                # مخفي والتحليلات مقفولة بالخطة — والحسم يظهر في states.
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/set_plan_features",
                            jwt=pf_admin_jwt,
                            body={"p_plan_slug": "trial",
                                  "p_features": {"ai_assistant": "hidden",
                                                 "analytics": "plan_locked"},
                                  "p_reason": "authz fixture"})
                check("0100 admin sets plan features on trial",
                      s == 200 and isinstance(b, dict)
                      and b.get("ai_assistant") == "hidden",
                      f"got {s} {str(b)[:120]}")
                ent = pf_states(demo_jwt, demo_teacher)
                st = ent.get("states") or {}
                check("0100 plan states resolve for the demo teacher",
                      st.get("ai_assistant") == "hidden"
                      and st.get("analytics") == "plan_locked"
                      and st.get("students") == "working",
                      f"got {str(st)[:160]}")
                # (8-9) عزل الخطط: other على pro يرى المساعد شغالاً
                # بينما الديمو (trial) مخفي عنه.
                sql(ref, "insert into subscriptions "
                         "(teacher_id, plan_slug, status) values "
                         f"('{other_teacher_id}', 'pro', 'active') "
                         "on conflict (teacher_id) do update "
                         "set plan_slug = 'pro', status = 'active'")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/set_plan_features",
                            jwt=pf_admin_jwt,
                            body={"p_plan_slug": "pro",
                                  "p_features": {"ai_assistant": "working"},
                                  "p_reason": "authz fixture"})
                check("0100 admin sets plan features on pro",
                      s == 200, f"got {s} {str(b)[:120]}")
                ent_o = pf_states(other_jwt, other_teacher_id)
                st_o = ent_o.get("states") or {}
                st_d = (pf_states(demo_jwt, demo_teacher).get("states")
                        or {})
                check("0100 per-plan isolation: pro working, trial hidden",
                      st_o.get("ai_assistant") == "working"
                      and st_d.get("ai_assistant") == "hidden",
                      f"got pro={st_o.get('ai_assistant')} "
                      f"trial={st_d.get('ai_assistant')}")
                # (10-11) الحالة العالمية تهزم الجميع.
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/set_feature_state",
                            jwt=pf_admin_jwt,
                            body={"p_feature_key": "students",
                                  "p_state": "hidden",
                                  "p_reason": "authz fixture"})
                check("0100 admin sets a global hidden state",
                      s == 200 and b == "hidden",
                      f"got {s} {str(b)[:120]}")
                st_d = (pf_states(demo_jwt, demo_teacher).get("states")
                        or {})
                st_o = (pf_states(other_jwt, other_teacher_id).get("states")
                        or {})
                check("0100 global hidden beats both plans",
                      st_d.get("students") == "hidden"
                      and st_o.get("students") == "hidden",
                      f"got demo={st_d.get('students')} "
                      f"other={st_o.get('students')}")
                # (12) الإخفاء عرض فقط: بيانات الديمو كما هي تماماً.
                _, stu_after = rest(url, anon, "GET",
                                    "/rest/v1/students?select=id",
                                    jwt=demo_jwt)
                stu_after_n = (len(stu_after)
                               if isinstance(stu_after, list) else -1)
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/my_subscription",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher})
                check("0100 data intact while hidden (students + subscription)",
                      stu_before_n >= 0 and stu_after_n == stu_before_n
                      and s == 200,
                      f"got before={stu_before_n} after={stu_after_n} "
                      f"sub={s}")
                # (13-15) الاستثناء لا يهزم العالمي، ويهزم الخطة بعد
                # رفع العالمي: true يفتح ثم false يقفل بالخطة.
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/set_account_override",
                            jwt=pf_admin_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_kind": "feature",
                                  "p_key": "students",
                                  "p_value": True,
                                  "p_reason": "authz fixture"})
                check("0100 admin writes a students=true exception",
                      s == 200 and bool(b), f"got {s} {str(b)[:120]}")
                st_d = (pf_states(demo_jwt, demo_teacher).get("states")
                        or {})
                check("0100 global hidden beats the exception",
                      st_d.get("students") == "hidden",
                      f"got {st_d.get('students')}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/set_feature_state",
                            jwt=pf_admin_jwt,
                            body={"p_feature_key": "students",
                                  "p_state": "working",
                                  "p_reason": "authz fixture"})
                check("0100 admin clears the global state (working)",
                      s == 200 and b == "working",
                      f"got {s} {str(b)[:120]}")
                st_d = (pf_states(demo_jwt, demo_teacher).get("states")
                        or {})
                check("0100 after clearing, the exception opens the feature",
                      st_d.get("students") == "working",
                      f"got {st_d.get('students')}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/set_account_override",
                            jwt=pf_admin_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_kind": "feature",
                                  "p_key": "students",
                                  "p_value": False,
                                  "p_reason": "authz fixture"})
                check("0100 admin flips the exception to false",
                      s == 200 and bool(b), f"got {s} {str(b)[:120]}")
                st_d = (pf_states(demo_jwt, demo_teacher).get("states")
                        or {})
                check("0100 exception false resolves plan_locked",
                      st_d.get("students") == "plan_locked",
                      f"got {st_d.get('students')}")
                # (16) كتابة تجاوز بمفتاح سجل جديد فعلياً (درس 0069):
                # booking_page لم يكن في قائمة v4 — الكتابة نفسها هي
                # الفحص، لا القراءة.
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/set_account_override",
                            jwt=pf_admin_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_kind": "feature",
                                  "p_key": "booking_page",
                                  "p_value": False,
                                  "p_reason": "authz fixture"})
                bk_id = b if isinstance(b, str) and b else None
                check("0100 admin WRITES an override with the new key booking_page",
                      s == 200 and bk_id, f"got {s} {str(b)[:120]}")
                st_d = (pf_states(demo_jwt, demo_teacher).get("states")
                        or {})
                check("0100 the new-key override resolves plan_locked",
                      st_d.get("booking_page") == "plan_locked",
                      f"got {st_d.get('booking_page')}")
                # (17) المشوّه مرفوض: قيمة بوليانية في خريطة حالات،
                # مفتاح مجهول، وحالة عالمية مجهولة.
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/set_plan_features",
                            jwt=pf_admin_jwt,
                            body={"p_plan_slug": "trial",
                                  "p_features": {"ai_assistant": True},
                                  "p_reason": "authz bad shape"})
                check("0100 boolean plan-feature value is rejected",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/set_plan_features",
                            jwt=pf_admin_jwt,
                            body={"p_plan_slug": "trial",
                                  "p_features": {"nope_key": "hidden"},
                                  "p_reason": "authz bad key"})
                check("0100 unknown plan-feature key is rejected",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/set_feature_state",
                            jwt=pf_admin_jwt,
                            body={"p_feature_key": "students",
                                  "p_state": "off",
                                  "p_reason": "authz bad state"})
                check("0100 unknown global state is rejected",
                      s >= 400, f"got {s} {str(b)[:120]}")
                # (18) حدود الخطة عبر RPC تنعكس في الاستحقاقات.
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/set_plan_limits",
                            jwt=pf_admin_jwt,
                            body={"p_plan_slug": "trial",
                                  "p_limits": {"max_students": 60},
                                  "p_reason": "authz fixture"})
                check("0100 admin sets plan limits on trial",
                      s == 200 and isinstance(b, dict)
                      and int(b.get("max_students", -1)) == 60,
                      f"got {s} {str(b)[:120]}")
                ent = pf_states(demo_jwt, demo_teacher)
                check("0100 the new plan limit reaches entitlements",
                      int((ent.get("limits") or {}).get("max_students", -1))
                      == 60,
                      f"got {str(ent.get('limits'))[:120]}")
                # (19) التدقيق: الأفعال الثلاثة الجديدة مسجلة للأدمن.
                audit = sql(ref, "select action, count(*) as c "
                                 "from platform_audit_log "
                                 f"where admin_user_id = '{pf_admin_uid}' "
                                 "and action in ('plan_features_set', "
                                 "'plan_limits_set', 'feature_state_set') "
                                 "group by action order by action")
                acts = {r["action"]: int(r["c"]) for r in (audit or [])}
                check("0100 all three writes left audit rows",
                      acts.get("plan_features_set", 0) >= 1
                      and acts.get("plan_limits_set", 0) >= 1
                      and acts.get("feature_state_set", 0) >= 1,
                      f"got {acts}")
            finally:
                # استعادة كاملة: قيم الخطط المحفوظة حرفياً، اشتراك
                # other لحالته، حذف الصفوف العالمية والتجاوزات وسجل
                # تدقيق الأدمن المؤقت، ثم حذف الأدمن نفسه.
                def pf_lit(obj):
                    return "'" + json.dumps(obj).replace("'", "''") + "'::jsonb"

                sql(ref, "update plans set "
                         f"features = {pf_lit(trial_f0)}, "
                         f"limits = {pf_lit(trial_l0)} "
                         "where slug = 'trial'")
                sql(ref, "update plans set "
                         f"features = {pf_lit(pro_f0)}, "
                         f"limits = {pf_lit(pro_l0)} "
                         "where slug = 'pro'")
                if other_had_sub:
                    r0 = other_sub0[0]
                    sql(ref, "update subscriptions set "
                             f"plan_slug = '{r0['plan_slug']}', "
                             f"status = '{r0['status']}' "
                             f"where teacher_id = '{other_teacher_id}'")
                else:
                    sql(ref, "delete from subscriptions "
                             f"where teacher_id = '{other_teacher_id}'")
                sql(ref, "delete from feature_states")
                sql(ref, "delete from account_overrides "
                         f"where teacher_id in ('{demo_teacher}', "
                         f"'{other_teacher_id}')")
                sql(ref, "delete from platform_audit_log "
                         f"where admin_user_id = '{pf_admin_uid}'")
                sql(ref, "delete from auth.users "
                         f"where id = '{pf_admin_uid}'")
                left = sql(ref, "select "
                                "(select count(*) from feature_states) as fs, "
                                "(select count(*) from account_overrides "
                                f" where teacher_id = '{demo_teacher}') as ov, "
                                "(select features from plans "
                                " where slug = 'trial') as tf, "
                                "(select count(*) from platform_admins "
                                f" where user_id = '{pf_admin_uid}') as pa")
                check("0100 fixtures cleaned",
                      left and int(left[0]["fs"]) == 0
                      and int(left[0]["ov"]) == 0
                      and pf_json(left[0]["tf"]) == trial_f0
                      and int(left[0]["pa"]) == 0,
                      f"got {left}")
        # ---------- WEB VITALS (0098 — قياسات أداء الويب الحية، PR-08) ----------
        # ⚠️ المهاجرة 0098 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز: التطبيق عند بوابة تجميد فيز 2 + QA
        # فقط (وهي مُطبّقة على الديمو للتحقق الحي). القسم يفحص وجود
        # الجدول أولاً: إن غاب يطبع تخطياً موثقاً (لا فشل)، وبعد التطبيق
        # يشتغل كاملاً. النموذج: نمط 0053 حرفياً — استقبال عبر RPC
        # security definer وحده يعمل أيضاً قبل تسجيل الدخول، وسياق
        # المدرس لا يُنتحل، والقراءة للمالك فقط على صفوف حسابه.
        print("WEB VITALS (0098):")
        wv_probe = sql(ref, "select to_regclass('public.web_vitals') as t")
        if not wv_probe or not wv_probe[0].get("t"):
            print("  SKIP 0098 live section — migration 0098 is written but NOT "
                  "applied (phase-freeze rule: application deferred to the "
                  "Phase-2 freeze + QA gate)")
        else:
            try:
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/report_web_vital",
                            body={"p_teacher_id": None,
                                  "p_metric": "LCP",
                                  "p_value": 2500.0,
                                  "p_rating": "good",
                                  "p_route": "/login",
                                  "p_app_version": "authz-0098"})
                check("0098 anonymous pre-login vital intake works (no context)",
                      s == 200 and isinstance(b, dict) and b.get("id"),
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/report_web_vital",
                            body={"p_teacher_id": demo_teacher,
                                  "p_metric": "LCP",
                                  "p_value": 2500.0,
                                  "p_rating": "good",
                                  "p_route": "/login",
                                  "p_app_version": "authz-0098"})
                check("0098 anonymous report cannot claim a teacher context",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/report_web_vital",
                            jwt=other_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_metric": "LCP",
                                  "p_value": 2500.0,
                                  "p_rating": "good",
                                  "p_route": "/",
                                  "p_app_version": "authz-0098"})
                check("0098 a stranger cannot report under demo's teacher context",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/report_web_vital",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_metric": "BOGUS",
                                  "p_value": 2500.0,
                                  "p_rating": "good",
                                  "p_route": "/",
                                  "p_app_version": "authz-0098"})
                check("0098 invalid metric is rejected by the intake RPC",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/report_web_vital",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_metric": "LCP",
                                  "p_value": 2500.0,
                                  "p_rating": "bogus",
                                  "p_route": "/",
                                  "p_app_version": "authz-0098"})
                check("0098 invalid rating is rejected by the intake RPC",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/report_web_vital",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_metric": "LCP",
                                  "p_value": -1,
                                  "p_rating": "good",
                                  "p_route": "/",
                                  "p_app_version": "authz-0098"})
                check("0098 out-of-range value is rejected by the intake RPC",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/report_web_vital",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_metric": "CLS",
                                  "p_value": 0.05,
                                  "p_rating": "good",
                                  "p_route": "/" + "x" * 400,
                                  "p_app_version": "authz-0098"})
                check("0098 owner reports a vital under his own context",
                      s == 200 and isinstance(b, dict) and b.get("id"),
                      f"got {s} {str(b)[:120]}")
                wv_len = sql(ref, "select char_length(route) as n "
                                  "from web_vitals "
                                  "where app_version = 'authz-0098' "
                                  f"and teacher_id = '{demo_teacher}'")
                check("0098 server truncates stored route to 300 chars",
                      wv_len and int(wv_len[0]["n"]) == 300, f"got {wv_len}")
                s, b = rest(url, anon, "GET",
                            "/rest/v1/web_vitals?select=id"
                            "&app_version=eq.authz-0098",
                            jwt=demo_jwt)
                rows = b if isinstance(b, list) else []
                check("0098 owner reads exactly his own context's vitals",
                      s == 200 and len(rows) == 1, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "GET", "/rest/v1/web_vitals?select=id",
                            jwt=asst_jwt)
                check("0098 assistant reads no web vitals (owner-only RLS)",
                      s == 200 and b == [], f"got {s} {str(b)[:80]}")
                s, b = rest(url, anon, "GET", "/rest/v1/web_vitals?select=id")
                check("0098 anon reads no web vitals (no grant)",
                      s in (401, 403) or (s == 200 and b == []), f"got {s}")
                s, b = rest(url, anon, "POST", "/rest/v1/web_vitals",
                            jwt=demo_jwt,
                            body={"teacher_id": demo_teacher,
                                  "metric": "LCP",
                                  "value": 1,
                                  "rating": "good"})
                check("0098 even the owner cannot insert vital rows directly (RPC only)",
                      s >= 400, f"got {s} {str(b)[:120]}")
                wv_priv = sql(ref, "select "
                                   "has_function_privilege('anon', "
                                   "'public.report_web_vital(uuid, text, "
                                   "double precision, text, text, text)', "
                                   "'EXECUTE') as anon_exec, "
                                   "has_table_privilege('anon', "
                                   "'public.web_vitals', 'SELECT') as anon_sel, "
                                   "has_table_privilege('authenticated', "
                                   "'public.web_vitals', 'SELECT') as auth_sel, "
                                   "has_table_privilege('authenticated', "
                                   "'public.web_vitals', 'INSERT') as auth_ins")
                check("0098 grant shape: anon executes the intake RPC only",
                      wv_priv and wv_priv[0]["anon_exec"] in (True, 1)
                      and wv_priv[0]["anon_sel"] in (False, 0)
                      and wv_priv[0]["auth_sel"] in (True, 1)
                      and wv_priv[0]["auth_ins"] in (False, 0),
                      f"got {wv_priv}")
            finally:
                sql(ref, "delete from web_vitals "
                         "where app_version = 'authz-0098'")
                left = sql(ref, "select count(*) as c from web_vitals "
                                "where app_version = 'authz-0098'")
                check("0098 fixtures cleaned",
                      left and int(left[0]["c"]) == 0, f"got {left}")

        # ---------- PGOS OWNER UID (0102 — MR-D2) ----------
        # ⚠️ المهاجرة 0102 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز: التطبيق عند بوابة تجميد فيز 2 + QA
        # فقط (وهي تُطبَّق على الديمو بعد الدمج للتحقق الحي). القسم يفحص
        # المنح أولاً: إن كانت الدالة غائبة أو كان anon ما زال يملك EXECUTE
        # فالمهاجرة لم تُطبَّق بعد فيطبع تخطياً موثقاً (لا فشل)، وبعد التطبيق
        # يشتغل كاملاً. الغرض: الدالة pgos_owner_uid() — SECURITY DEFINER —
        # تقرأ UUID مالك اوس من pgos_settings؛ منح anon من مهاجرة اوس
        # 20261125000006 كان يتيح لأي متصل بلا جلسة الحصول عليه (MR-D2 —
        # N18: 200 في 1.47ث — قرار مدير #260: anon بس). السحب لا يمس
        # السياسات (الدالة تُنفَّذ بصلاحيات مالكها داخل سياسات RLS) ولا أي
        # منادٍ مباشر (لا الـUI ولا المزامنة ولا أي كود يناديها — متحقق).
        # القسم قراءة فقط: بلا fixtures وبلا كتابة — فلا تنظيف.
        print("PGOS OWNER UID (0102):")
        fn0102 = sql(ref, "select to_regprocedure('public.pgos_owner_uid()') as f")
        if not fn0102 or not fn0102[0].get("f"):
            print("  SKIP 0102 live section — pgos_owner_uid is absent on this "
                  "database (the demo is the mixed project; production has no "
                  "pgos functions)")
        else:
            priv0102 = sql(ref, "select has_function_privilege('anon', "
                                 "'public.pgos_owner_uid()', 'EXECUTE') as anon_exec")
            if not priv0102 or priv0102[0].get("anon_exec"):
                print("  SKIP 0102 live section — migration 0102 is written but NOT "
                      "applied (phase-freeze rule: application deferred to the "
                      "Phase-2 freeze + QA gate)")
            else:
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/pgos_owner_uid",
                            body={})
                check("0102 anon cannot call pgos_owner_uid",
                      s in (401, 403, 404)
                      and "13fb7434-3bcb-4be7-a106-0c4431e799e1" not in str(b),
                      f"got {s} {str(b)[:120]}")
                anon_exec0102 = sql(ref, "select has_function_privilege('anon', "
                                         "'public.pgos_owner_uid()', 'EXECUTE') as v")
                check("0102 anon has no EXECUTE on pgos_owner_uid",
                      anon_exec0102 and anon_exec0102[0].get("v") in (False, 0),
                      f"got {anon_exec0102}")
                svc_exec0102 = sql(ref, "select has_function_privilege('service_role', "
                                         "'public.pgos_owner_uid()', 'EXECUTE') as v")
                check("0102 service_role keeps EXECUTE on pgos_owner_uid",
                      svc_exec0102 and svc_exec0102[0].get("v") in (True, 1),
                      f"got {svc_exec0102}")
                def0102 = sql(ref, "select prosecdef as d from pg_proc "
                                    "where proname = 'pgos_owner_uid' "
                                    "and pronamespace = 'public'::regnamespace")
                check("0102 pgos_owner_uid still exists and is SECURITY DEFINER",
                      def0102 and def0102[0].get("d") in (True, 1),
                      f"got {def0102}")
                pol0102 = sql(ref, "select count(*) as n from pg_policy p "
                                    "join pg_class c on c.oid = p.polrelid "
                                    "where pg_get_expr(p.polqual, p.polrelid) "
                                    "like '%pgos_owner_uid%'")
                check("0102 owner RLS policies still reference pgos_owner_uid",
                      pol0102 and int(pol0102[0].get("n") or 0) >= 1,
                      f"got {pol0102}")

        # ---------- ACCOUNT BY HANDLE (0104 — بند مالك 2026-12-01) ----------
        # «معرّف حسابي» بقى اسم المستخدم (@handle) نفسه: الدالة
        # find_account_by_handle بتحلّ الاسم لحساب صاحبه عشان إضافة
        # المساعد للفريق تعتمد اليوزرنيم بدل الـUUID. نفس نمط 0102:
        # القسم يفحص المنح أولاً — الدالة غائبة أو anon لسه يقدر
        # ينفّذها ⇒ المهاجرة مش مطبّقة ⇒ تخطٍّ موثّق (لا فشل).
        # القسم قراءة فقط: بيحلّ اسم مدرس الديمو نفسه واسماً وهمياً.
        print("ACCOUNT BY HANDLE (0104):")
        fn0104 = sql(ref, "select to_regprocedure("
                          "'public.find_account_by_handle(text)') as f")
        if not fn0104 or not fn0104[0].get("f"):
            print("  SKIP 0104 live section — find_account_by_handle is "
                  "absent on this database (migration not applied yet)")
        else:
            priv0104 = sql(ref, "select has_function_privilege('anon', "
                                 "'public.find_account_by_handle(text)', "
                                 "'EXECUTE') as anon_exec")
            if not priv0104 or priv0104[0].get("anon_exec"):
                print("  SKIP 0104 live section — migration 0104 is written "
                      "but NOT applied (phase-freeze rule: application "
                      "deferred to the Phase-2 freeze + QA gate)")
            else:
                hrow = sql(ref, "select handle from teachers "
                                f"where id = '{demo_teacher}'")
                demo_handle = hrow[0]["handle"] if hrow else None
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/find_account_by_handle",
                            body={"p_handle": demo_handle})
                check("0104 anon cannot call find_account_by_handle",
                      s in (401, 403, 404) and demo_teacher not in str(b),
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/find_account_by_handle",
                            jwt=demo_jwt, body={"p_handle": demo_handle})
                check("0104 authenticated resolves a known handle to "
                      "its account",
                      s == 200 and isinstance(b, dict)
                      and b.get("found") is True
                      and b.get("account_id") == demo_teacher
                      and b.get("handle") == demo_handle,
                      f"got {s} {str(b)[:160]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/find_account_by_handle",
                            jwt=demo_jwt,
                            body={"p_handle": "@" + (demo_handle or "").upper()})
                check("0104 @-prefixed upper-case input resolves the same",
                      s == 200 and isinstance(b, dict)
                      and b.get("found") is True
                      and b.get("account_id") == demo_teacher,
                      f"got {s} {str(b)[:160]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/find_account_by_handle",
                            jwt=demo_jwt,
                            body={"p_handle": "authz_no_such_handle_0104"})
                check("0104 unknown handle returns found=false, no error",
                      s == 200 and isinstance(b, dict)
                      and b.get("found") is False,
                      f"got {s} {str(b)[:160]}")
                meta0104 = sql(ref, "select p.prosecdef as d, "
                                    "has_function_privilege('authenticated', "
                                    "'public.find_account_by_handle(text)', "
                                    "'EXECUTE') as auth_exec "
                                    "from pg_proc p where p.proname = "
                                    "'find_account_by_handle' and "
                                    "p.pronamespace = 'public'::regnamespace")
                check("0104 function is SECURITY DEFINER and "
                      "authenticated keeps EXECUTE",
                      meta0104 and meta0104[0].get("d") in (True, 1)
                      and meta0104[0].get("auth_exec") in (True, 1),
                      f"got {meta0104}")
        # ---------- PERSONAL PAGE STATUS (0106 — MR-D71) ----------
        # صفحة إدارة الصفحة الشخصية كانت بتقدّم المحرّر والرابط
        # الجاهز لمدرّس غير مستحق أصلًا فبيشارك رابطًا ميتًا.
        # my_personal_page_status هي نافذة المالك على حالته هو بس.
        # نفس نمط 0102/0104: غياب الدالة أو بقاء تنفيذ anon ⇒ تخطٍّ.
        print("PERSONAL PAGE STATUS (0106):")
        fn0106 = sql(ref, "select to_regprocedure("
                          "'public.my_personal_page_status(uuid)') as f")
        if not fn0106 or not fn0106[0].get("f"):
            print("  SKIP 0106 live section — my_personal_page_status is "
                  "absent on this database (migration not applied yet)")
        else:
            priv0106 = sql(ref, "select has_function_privilege('anon', "
                                 "'public.my_personal_page_status(uuid)', "
                                 "'EXECUTE') as anon_exec")
            if not priv0106 or priv0106[0].get("anon_exec"):
                print("  SKIP 0106 live section — migration 0106 is written "
                      "but NOT applied (phase-freeze rule: application "
                      "deferred to the Phase-2 freeze + QA gate)")
            else:
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/my_personal_page_status",
                            body={"p_teacher_id": demo_teacher})
                check("0106 anon cannot call my_personal_page_status",
                      s in (401, 403, 404) and "entitled" not in str(b),
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/my_personal_page_status",
                            jwt=demo_jwt, body={"p_teacher_id": demo_teacher})
                check("0106 owner reads his own page status shape",
                      s == 200 and isinstance(b, dict)
                      and isinstance(b.get("entitled"), bool)
                      and isinstance(b.get("has_profile"), bool)
                      and isinstance(b.get("is_public"), bool),
                      f"got {s} {str(b)[:160]}")
                other0106 = sql(ref, "select id from teachers "
                                     f"where id <> '{demo_teacher}' "
                                     "and deleted_at is null limit 1")
                other_id = other0106[0]["id"] if other0106 else None
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/my_personal_page_status",
                            jwt=demo_jwt, body={"p_teacher_id": other_id})
                check("0106 a foreign teacher id reads all-false, no leak",
                      s == 200 and isinstance(b, dict)
                      and b.get("entitled") is False
                      and b.get("has_profile") is False
                      and b.get("is_public") is False
                      and b.get("slug") is None,
                      f"got {s} {str(b)[:160]}")
        # ---------- BOOKING LINK RETRIEVAL (0111 — owner item 27) ----------
        # رابط الحجز كان بيظهر مرة واحدة بس (بصمة فقط). 0111 بيضيف
        # ‏token_plain لاسترجاع المالك — والضمانات: الجدول RLS مالك
        # فقط، والزائر ما يقدرش يقرأ الجدول مباشرة، والدالة العامة
        # ما بترجعش أي حقل رمز (لا خام ولا بصمة) في أي شكل رد.
        # غياب العمود ⇒ المهاجرة مش مطبقة ⇒ تخطٍّ موثّق.
        print("BOOKING LINK RETRIEVAL (0111):")
        col0111 = sql(ref, "select count(*) as n from "
                           "information_schema.columns where "
                           "table_schema = 'public' and "
                           "table_name = 'enrolment_links' and "
                           "column_name = 'token_plain'")
        if not col0111 or not col0111[0].get("n"):
            print("  SKIP 0111 live section — token_plain is absent "
                  "on this database (migration not applied yet)")
        else:
            rls0111 = sql(ref, "select relrowsecurity as rls from "
                               "pg_class where relname = "
                               "'enrolment_links' and relnamespace = "
                               "'public'::regnamespace")
            check("0111 enrolment_links keeps RLS enabled (owner-only "
                  "retrieval surface)",
                  rls0111 and rls0111[0].get("rls") in (True, 1),
                  f"got {rls0111}")
            s, b = rest(url, anon, "GET",
                        "/rest/v1/enrolment_links?select=teacher_id,token_plain")
            check("0111 anon cannot read enrolment_links directly "
                  "(no token leak)",
                  (s in (401, 403) or b == []) and "token_plain" not in str(b),
                  f"got {s} {str(b)[:120]}")
            s, b = rest(url, anon, "POST",
                        "/rest/v1/rpc/enrolment_page_by_token",
                        body={"p_token": "authz-bogus-token-0111"})
            check("0111 the public page RPC never returns token fields",
                  "token_plain" not in str(b) and "token_hash" not in str(b),
                  f"got {s} {str(b)[:160]}")
            # استرجاع فعلي + عزل + حلّ عام (بند المالك 27 — تأكيد المالك
            # 2026-12-03 بعد معاينة حية رأى فيها روابط قديمة بلا نص):
            # إنشاء بكتابة تحمل الخام (نفس كتابة العميل الوحيدة) ثم:
            # المالك يقرأ الخام راجعاً، ومدرّس آخر لا يراه، والرابط
            # المنشأ يحلّ على الصفحة العامة، والرابط القديم
            # (token_plain = null) يفضل يحلّ — فالبصمة وحدها هي
            # الاعتماد العام دايماً والخام طبقة عرض للمالك فقط.
            # اشتراك other يُرفع لـpro داخل المقطع فقط (بوابة إنشاء
            # 0112 ترفض المقفول) ويُرجع في finally، وصف الرابط
            # الأصلي — إن وُجد — يُحفظ ويُرجع كما كان.
            raw0111 = "authz-0111-retrieval-token"
            hash0111 = hashlib.sha256(raw0111.encode()).hexdigest()
            saved_sub0111 = sql(ref, "select plan_slug, status, "
                                     "trial_ends_at from subscriptions "
                                     f"where teacher_id = "
                                     f"'{other_teacher_id}'")
            saved_link0111 = sql(ref, "select token_hash, token_plain, "
                                      "enabled from enrolment_links "
                                      f"where teacher_id = "
                                      f"'{other_teacher_id}'")
            try:
                sql(ref, "insert into subscriptions (teacher_id, "
                         "plan_slug, status, trial_ends_at) values "
                         f"('{other_teacher_id}', 'pro', 'active', NULL) "
                         "on conflict (teacher_id) do update set "
                         "plan_slug = 'pro', status = 'active', "
                         "trial_ends_at = NULL")
                sql(ref, "delete from enrolment_links where "
                         f"teacher_id = '{other_teacher_id}'")
                s, b = rest(url, anon, "POST", "/rest/v1/enrolment_links",
                            jwt=other_jwt,
                            body={"teacher_id": other_teacher_id,
                                  "token_hash": hash0111,
                                  "token_plain": raw0111,
                                  "enabled": True})
                check("0111 creation stores token_plain alongside the "
                      "hash",
                      s in (200, 201) and isinstance(b, list)
                      and len(b) == 1
                      and b[0].get("token_plain") == raw0111,
                      f"got {s} {str(b)[:160]}")
                s, b = rest(url, anon, "GET",
                            "/rest/v1/enrolment_links?select=token_plain"
                            f"&teacher_id=eq.{other_teacher_id}",
                            jwt=other_jwt)
                check("0111 the owner reads back the stored token_plain",
                      s == 200 and isinstance(b, list) and len(b) == 1
                      and b[0].get("token_plain") == raw0111,
                      f"got {s} {str(b)[:160]}")
                s, b = rest(url, anon, "GET",
                            "/rest/v1/enrolment_links?select=token_plain"
                            f"&teacher_id=eq.{other_teacher_id}",
                            jwt=demo_jwt)
                check("0111 another teacher cannot read the stored "
                      "plain",
                      s == 200 and b == [],
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/enrolment_page_by_token",
                            body={"p_token": raw0111})
                check("0111 a stored link resolves on the public page",
                      s == 200 and isinstance(b, dict) and "brand" in b
                      and "token_plain" not in str(b)
                      and "token_hash" not in str(b),
                      f"got {s} {str(b)[:160]}")
                sql(ref, "update enrolment_links set token_plain = null "
                         f"where teacher_id = '{other_teacher_id}'")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/enrolment_page_by_token",
                            body={"p_token": raw0111})
                check("0111 a legacy link (no stored plain) still "
                      "resolves publicly",
                      s == 200 and isinstance(b, dict) and "brand" in b,
                      f"got {s} {str(b)[:160]}")
            finally:
                sql(ref, "delete from enrolment_links where "
                         f"teacher_id = '{other_teacher_id}'")
                if saved_link0111:
                    r0 = saved_link0111[0]
                    tp0 = ("NULL" if r0.get("token_plain") is None
                           else f"'{r0['token_plain']}'")
                    sql(ref, "insert into enrolment_links (teacher_id, "
                             "token_hash, token_plain, enabled) values "
                             f"('{other_teacher_id}', "
                             f"'{r0['token_hash']}', {tp0}, "
                             f"{bool(r0['enabled'])})")
                if saved_sub0111:
                    r0 = saved_sub0111[0]
                    te0 = ("NULL" if not r0.get("trial_ends_at")
                           else f"'{r0['trial_ends_at']}'")
                    sql(ref, "insert into subscriptions (teacher_id, "
                             "plan_slug, status, trial_ends_at) values "
                             f"('{other_teacher_id}', "
                             f"'{r0['plan_slug']}', '{r0['status']}', "
                             f"{te0}) on conflict (teacher_id) do update "
                             f"set plan_slug = '{r0['plan_slug']}', "
                             f"status = '{r0['status']}', "
                             f"trial_ends_at = {te0}")
                else:
                    sql(ref, "delete from subscriptions where "
                             f"teacher_id = '{other_teacher_id}'")

        # ---------- ACCOUNT BY PHONE (0109 — بند مالك 2026-12-01) ----------
        # إضافة العضو للفريق بقت بثلاث طرق: بريد/يوزرنيم (0104)/
        # تليفون (0109). ‏find_account_by_phone مرآة 0104 بالعقد
        # نفسه — الحلّ داخلي والـUUID لا يظهر في أي واجهة.
        # نفس نمط 0104: غياب الدالة أو بقاء تنفيذ anon ⇒ تخطٍّ.
        # القسم قراءة فقط: بيحلّ تليفون مدرس الديمو نفسه ورقماً وهمياً.
        print("ACCOUNT BY PHONE (0109):")
        fn0109 = sql(ref, "select to_regprocedure("
                          "'public.find_account_by_phone(text)') as f")
        if not fn0109 or not fn0109[0].get("f"):
            print("  SKIP 0109 live section — find_account_by_phone is "
                  "absent on this database (migration not applied yet)")
        else:
            priv0109 = sql(ref, "select has_function_privilege('anon', "
                                 "'public.find_account_by_phone(text)', "
                                 "'EXECUTE') as anon_exec")
            prow = sql(ref, "select phone from teachers "
                            f"where id = '{demo_teacher}'")
            demo_phone = prow[0]["phone"] if prow else None
            if not priv0109 or priv0109[0].get("anon_exec"):
                print("  SKIP 0109 live section — migration 0109 is written "
                      "but NOT applied (phase-freeze rule: application "
                      "deferred to the Phase-2 freeze + QA gate)")
            elif not demo_phone:
                print("  SKIP 0109 live section — the demo teacher has "
                      "no phone on file to resolve")
            else:
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/find_account_by_phone",
                            body={"p_phone": demo_phone})
                check("0109 anon cannot call find_account_by_phone",
                      s in (401, 403, 404) and demo_teacher not in str(b),
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/find_account_by_phone",
                            jwt=demo_jwt,
                            body={"p_phone": demo_phone})
                check("0109 authenticated resolves a known phone to "
                      "its account",
                      s == 200 and isinstance(b, dict)
                      and b.get("found") is True
                      and b.get("account_id") == demo_teacher,
                      f"got {s} {str(b)[:160]}")
                intl0109 = "+20" + demo_phone.lstrip("0")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/find_account_by_phone",
                            jwt=demo_jwt,
                            body={"p_phone": intl0109})
                check("0109 international-format input resolves the same",
                      s == 200 and isinstance(b, dict)
                      and b.get("found") is True
                      and b.get("account_id") == demo_teacher,
                      f"got {s} {str(b)[:160]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/find_account_by_phone",
                            jwt=demo_jwt,
                            body={"p_phone": "01000000000"})
                check("0109 unknown phone returns found=false, no error",
                      s == 200 and isinstance(b, dict)
                      and b.get("found") is False,
                      f"got {s} {str(b)[:160]}")
                # رقم مخزّن دولي (CR 7328130508 — العيب (أ)): مدرّس
                # رقمه مخزّن بصيغة دولية لازم يتلاقى بإدخال وطني،
                # وحسابان بنفس الرقم بصيغتين مختلفتين = found:false
                # (لا اختيار صامت). صفوف مؤقتة تُمسح في finally
                # الخاص بالمقطع — بلا أثر على خط الأساس.
                intl_uid = dup_uid = None
                try:
                    intl_uid = create_user_sql(
                        ref, "authz-0109-intl@teacher-app.test", pw_other)
                    sql(ref, "insert into teachers (owner_user_id, "
                             "display_name, phone) values "
                             f"('{intl_uid}', 'authz 0109 intl', "
                             "'+201111111111')")
                    s, b = rest(url, anon, "POST",
                                "/rest/v1/rpc/find_account_by_phone",
                                jwt=demo_jwt,
                                body={"p_phone": "01111111111"})
                    check("0109 stored international number resolves "
                          "by national input",
                          s == 200 and isinstance(b, dict)
                          and b.get("found") is True
                          and b.get("account_id") == intl_uid,
                          f"got {s} {str(b)[:160]}")
                    dup_uid = create_user_sql(
                        ref, "authz-0109-dup@teacher-app.test", pw_other)
                    sql(ref, "insert into teachers (owner_user_id, "
                             "display_name, phone) values "
                             f"('{dup_uid}', 'authz 0109 dup', "
                             "'01111111111')")
                    s, b = rest(url, anon, "POST",
                                "/rest/v1/rpc/find_account_by_phone",
                                jwt=demo_jwt,
                                body={"p_phone": "01111111111"})
                    check("0109 same number in two formats returns "
                          "found=false",
                          s == 200 and isinstance(b, dict)
                          and b.get("found") is False,
                          f"got {s} {str(b)[:160]}")
                finally:
                    for u in (intl_uid, dup_uid):
                        if u:
                            sql(ref, "delete from teachers where "
                                     f"owner_user_id = '{u}'")
                            sql(ref, "delete from auth.users where "
                                     f"id = '{u}'")
                meta0109 = sql(ref, "select p.prosecdef as d, "
                                    "has_function_privilege('authenticated', "
                                    "'public.find_account_by_phone(text)', "
                                    "'EXECUTE') as auth_exec "
                                    "from pg_proc p where p.proname = "
                                    "'find_account_by_phone' and "
                                    "p.pronamespace = 'public'::regnamespace")
                check("0109 function is SECURITY DEFINER and "
                      "authenticated keeps EXECUTE",
                      meta0109 and meta0109[0].get("d") in (True, 1)
                      and meta0109[0].get("auth_exec") in (True, 1),
                      f"got {meta0109}")
        # ---------- PROFILE LESSONS (0113 — بند المالك 13ب، قرار #295) ----------
        # ⚠️ المهاجرة 0113 مكتوبة في الـPR لكنها **غير مطبّقة على
        # الديمو/الإنتاج** بعدُ (تُطبَّق عند البوابة بقاعدة تجميد
        # الفيز). القسم يفحص وجود الجدول أولاً: إن غاب يطبع تخطياً
        # موثقاً (لا فشل — الغياب هو الحالة المتوقعة حتى التطبيق)،
        # وبعد التطبيق يشتغل كاملاً تلقائياً في نفس التشغيلة.
        # الغرض: الدروس مالك-فقط قراءةً وكتابةً مباشرة (مرآة جدول
        # المحتوى الأب)، والمجهول لا يراها إلا منشورةً داخل حمولة
        # الصفحة العامة ومسودّاتها لا تتسرب أبداً، وحارس نوع الأب
        # يمنع درساً تحت كتاب/مقال ودرساً غير فيديو تحت قائمة تشغيل.
        print("PROFILE LESSONS (0113):")
        p113_probe = sql(ref, "select to_regclass("
                              "'public.teacher_profile_lessons') as t")
        if not p113_probe or not p113_probe[0].get("t"):
            print("  SKIP 0113 live section — migration 0113 is written "
                  "but NOT applied yet (application at the gate; "
                  "docs/REFERENCE-FEATURES.md)")
        else:
            other_teacher113 = sql(
                ref, "select id from teachers where owner_user_id = "
                     f"'{other_uid}'")[0]["id"]
            snap113_profiles = []
            snap113_ov = []
            try:
                # حفظ حالة الديمو الحقيقية (نمط 0074/MR-D71 حرفياً):
                # صفحة الديمو الحقيقية وتجاوزه الدائم يُحفظان هنا
                # ويُستعادان في الـfinally — الفيكستشر بسلاج خاص.
                snap113_profiles = sql(
                    ref, "select teacher_id, slug, headline, bio, "
                         "cover_image_url, is_public from teacher_profiles "
                         f"where teacher_id = '{demo_teacher}'")
                snap113_ov = sql(
                    ref, "select id, teacher_id, value::text as val "
                         "from account_overrides where "
                         f"teacher_id = '{demo_teacher}' and kind = 'feature' "
                         "and key = 'personal_page'")
                sql(ref, "delete from teacher_profiles where "
                         f"teacher_id = '{demo_teacher}'")
                sql(ref, "insert into teacher_profiles (teacher_id, slug, "
                         "is_public) values "
                         f"('{demo_teacher}', 'authz_lessons', true)")
                if not any(ov["teacher_id"] == demo_teacher
                           for ov in snap113_ov):
                    sql(ref, "insert into account_overrides (teacher_id, "
                             "kind, key, value, reason) values "
                             f"('{demo_teacher}', 'feature', 'personal_page', "
                             "'true', 'authz 0113 lessons probe')")
                # فيكستشر بنطاق العناوين: كورس منشور + قائمة منشورة +
                # كتاب منشور (أب ممنوع) ودروس بأنواعها.
                sql(ref, "insert into teacher_profile_content (teacher_id, "
                         "kind, title, external_url, is_published) values "
                         f"('{demo_teacher}', 'course', 'authz 0113 course', "
                         "'https://youtube.com/watch?v=authz113x', true), "
                         f"('{demo_teacher}', 'playlist', 'authz 0113 list', "
                         "'https://youtube.com/playlist?list=authz113', true), "
                         f"('{demo_teacher}', 'book', 'authz 0113 book', "
                         "'https://example.com/authz113.pdf', true)")
                ids113 = sql(
                    ref, "select id, kind from teacher_profile_content "
                         f"where teacher_id = '{demo_teacher}' and title in "
                         "('authz 0113 course', 'authz 0113 list', "
                         "'authz 0113 book')")
                by_kind113 = {r["kind"]: r["id"] for r in ids113}
                course113 = by_kind113["course"]
                list113 = by_kind113["playlist"]
                book113 = by_kind113["book"]
                sql(ref, "insert into teacher_profile_lessons (teacher_id, "
                         "course_id, title, lesson_kind, external_url, "
                         "is_published, sort_order) values "
                         f"('{demo_teacher}', '{course113}', "
                         "'authz 0113 published lesson', 'video', "
                         "'https://youtube.com/watch?v=authz113a', true, 1), "
                         f"('{demo_teacher}', '{course113}', "
                         "'authz 0113 draft lesson', 'video', "
                         "'https://youtube.com/watch?v=authz113b', false, 2)")

                # الجدول مغلق على المجهول إطلاقاً: قراءة وكتابة.
                s, b = rest(url, anon, "GET",
                            "/rest/v1/teacher_profile_lessons?select=id")
                check("0113: anon reads no lessons rows",
                      s in (401, 403) or (s == 200 and b == []), f"got {s}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/teacher_profile_lessons",
                            body={"teacher_id": demo_teacher,
                                  "course_id": course113,
                                  "title": "authz 0113 anon insert",
                                  "lesson_kind": "video",
                                  "external_url":
                                      "https://youtube.com/watch?v=authz113c"})
                check("0113: anon cannot insert a lesson",
                      s in (401, 403), f"got {s}")
                # مدرّس أجنبي: لا يقرأ دروس غيره ولا يكتب تحت كورس غيره.
                s, b = rest(url, anon, "GET",
                            "/rest/v1/teacher_profile_lessons?select=id",
                            jwt=other_jwt)
                check("0113: a foreign teacher reads no lessons",
                      s in (401, 403) or (s == 200 and b == []), f"got {s}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/teacher_profile_lessons",
                            jwt=other_jwt,
                            body={"teacher_id": demo_teacher,
                                  "course_id": course113,
                                  "title": "authz 0113 foreign insert",
                                  "lesson_kind": "video",
                                  "external_url":
                                      "https://youtube.com/watch?v=authz113d"})
                foreign113 = sql(
                    ref, "select count(*) as c from "
                         "teacher_profile_lessons where title = "
                         "'authz 0113 foreign insert'")
                # تشخيص موثّق (تحقق حي على الديمو بعد تطبيق 0113):
                # حارس نوع الأب ليس SECURITY DEFINER، فبحثه عن الأب
                # يعمل تحت رؤية RLS للمتصل — المدرّس الأجنبي لا يرى
                # كورس غيره أصلًا، فيرفع الحارس P0001 «lesson parent
                # not found» ويرد PostgREST بـ400 قبل أن يظهر رفض
                # الـRLS (401/403). السلوك آمن: الأب الأجنبي لا يتميّز
                # عن غير الموجود، والثابت الحقيقي هو صفر صفوف هبطت
                # (يُفحص أسفله) — لا قبول عام لأي 4xx.
                guard400 = (
                    s == 400 and isinstance(b, dict)
                    and b.get("code") == "P0001"
                    and "lesson parent not found" in str(b.get("message", "")))
                check("0113: a foreign teacher cannot add a lesson",
                      (s in (401, 403) or guard400)
                      and int(foreign113[0]["c"]) == 0,
                      f"got {s} {str(b)[:120]} rows={foreign113}")
                # المالك يكتب درسه ويقرأ دروسه.
                s, b = rest(url, anon, "POST",
                            "/rest/v1/teacher_profile_lessons",
                            jwt=demo_jwt,
                            body={"teacher_id": demo_teacher,
                                  "course_id": course113,
                                  "title": "authz 0113 owner insert",
                                  "lesson_kind": "article",
                                  "body": "authz lesson body",
                                  "is_published": False})
                check("0113: the owner inserts his own lesson",
                      s in (200, 201), f"got {s}")
                s, b = rest(url, anon, "GET",
                            "/rest/v1/teacher_profile_lessons?select=title"
                            f"&course_id=eq.{course113}",
                            jwt=demo_jwt)
                check("0113: the owner reads his course lessons",
                      s == 200 and isinstance(b, list) and len(b) == 3,
                      f"got {s} {str(b)[:120]}")
                # حارس نوع الأب (SQL مباشر — الـtrigger يرفع):
                guard113_book = False
                try:
                    sql(ref, "insert into teacher_profile_lessons "
                             "(teacher_id, course_id, title, lesson_kind, "
                             "external_url) values "
                             f"('{demo_teacher}', '{book113}', "
                             "'authz 0113 under book', 'video', "
                             "'https://youtube.com/watch?v=authz113e')")
                except Exception:
                    guard113_book = True
                check("0113: a lesson under a book is refused",
                      guard113_book)
                guard113_list = False
                try:
                    sql(ref, "insert into teacher_profile_lessons "
                             "(teacher_id, course_id, title, lesson_kind, "
                             "external_url) values "
                             f"('{demo_teacher}', '{list113}', "
                             "'authz 0113 pdf under list', 'pdf', "
                             "'https://example.com/authz113.pdf')")
                except Exception:
                    guard113_list = True
                check("0113: a non-video lesson under a playlist "
                      "is refused", guard113_list)
                # الحمولة العامة: المنشور يظهر متداخلاً في كورسه،
                # والمسودّة لا تتسرب، ودروس المالك المُدخلة عبر REST
                # (مسودّة) لا تظهر كذلك.
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/public_teacher_profile",
                            body={"p_slug": "authz_lessons"})
                payload113 = json.dumps(b, ensure_ascii=False) \
                    if isinstance(b, dict) else ""
                check("0113: public payload nests published lessons only",
                      s == 200 and "authz 0113 published lesson" in payload113
                      and "authz 0113 draft lesson" not in payload113
                      and "authz 0113 owner insert" not in payload113,
                      f"got {s} {payload113[:160]}")
            except Exception as exc:
                # انهيار إعداد/تنظيف القسم يُسجَّل فشلاً باسمه (نمط 0074)
                check("0113 section crashed", False, f"{exc}")
            finally:
                # تنظيف بنطاق الفيكستشر + استعادة حالة الديمو الحقيقية
                sql(ref, "delete from teacher_profile_lessons where "
                         f"teacher_id = '{demo_teacher}' and title like "
                         "'authz 0113%'")
                sql(ref, "delete from teacher_profile_content where "
                         f"teacher_id = '{demo_teacher}' and title in "
                         "('authz 0113 course', 'authz 0113 list', "
                         "'authz 0113 book')")
                sql(ref, "delete from teacher_profiles where "
                         "slug = 'authz_lessons'")
                sql(ref, "delete from account_overrides where "
                         f"teacher_id = '{demo_teacher}' "
                         "and key = 'personal_page' "
                         "and reason = 'authz 0113 lessons probe'")
                def q113(v):
                    return ("null" if v is None else
                            "'" + str(v).replace("'", "''") + "'")
                for p113snap in snap113_profiles:
                    sql(ref, "insert into teacher_profiles (teacher_id, "
                             "slug, headline, bio, cover_image_url, "
                             "is_public) values ("
                             f"'{p113snap['teacher_id']}', "
                             f"{q113(p113snap['slug'])}, "
                             f"{q113(p113snap['headline'])}, "
                             f"{q113(p113snap['bio'])}, "
                             f"{q113(p113snap['cover_image_url'])}, "
                             f"{'true' if p113snap['is_public'] else 'false'}) "
                             "on conflict (teacher_id) do update set "
                             "slug = excluded.slug, "
                             "headline = excluded.headline, "
                             "bio = excluded.bio, "
                             "cover_image_url = excluded.cover_image_url, "
                             "is_public = excluded.is_public")
                left113 = sql(
                    ref, "select "
                         "(select count(*) from teacher_profile_lessons "
                         f"where teacher_id = '{demo_teacher}' and title "
                         "like 'authz 0113%') as ls, "
                         "(select count(*) from teacher_profile_content "
                         f"where teacher_id = '{demo_teacher}' and title "
                         "like 'authz 0113%') as ct, "
                         "(select count(*) from teacher_profiles "
                         f"where teacher_id = '{demo_teacher}') as restored")
                check("0113 fixtures cleaned",
                      left113 and int(left113[0]["ls"]) == 0
                      and int(left113[0]["ct"]) == 0
                      and int(left113[0]["restored"]) == len(snap113_profiles),
                      f"got {left113}")


        # ---------- TEAM DIRECTORY (0108 — owner item 23) ----------
        # صفوف الفريق كانت بتعرض ‏shortId خام للعضو اللي من غير بريد
        # دعوة. ‏my_team_directory هي نافذة صاحب الفريق على أسماء/
        # هاندلات فريقه هو بس — أجنبي بيرجع قائمة فاضية.
        # نفس نمط 0106: غياب الدالة أو بقاء تنفيذ anon ⇒ تخطٍّ.
        print("TEAM DIRECTORY (0108):")
        fn0108 = sql(ref, "select to_regprocedure("
                          "'public.my_team_directory(uuid)') as f")
        if not fn0108 or not fn0108[0].get("f"):
            print("  SKIP 0108 live section — my_team_directory is "
                  "absent on this database (migration not applied yet)")
        else:
            priv0108 = sql(ref, "select has_function_privilege('anon', "
                                 "'public.my_team_directory(uuid)', "
                                 "'EXECUTE') as anon_exec")
            if not priv0108 or priv0108[0].get("anon_exec"):
                print("  SKIP 0108 live section — migration 0108 is written "
                      "but NOT applied (phase-freeze rule: application "
                      "deferred to the Phase-2 freeze + QA gate)")
            else:
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/my_team_directory",
                            body={"p_teacher_id": demo_teacher})
                check("0108 anon cannot call my_team_directory",
                      s in (401, 403, 404) and "display_name" not in str(b),
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/my_team_directory",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher})
                check("0108 owner reads his team directory as a list",
                      s == 200 and isinstance(b, list),
                      f"got {s} {str(b)[:160]}")
                other0108 = sql(ref, "select id from teachers "
                                     f"where id <> '{demo_teacher}' "
                                     "and deleted_at is null limit 1")
                other_id0108 = other0108[0]["id"] if other0108 else None
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/my_team_directory",
                            jwt=demo_jwt,
                            body={"p_teacher_id": other_id0108})
                check("0108 a foreign teacher id reads an empty list, no leak",
                      s == 200 and b == [],
                      f"got {s} {str(b)[:160]}")

        # ---------- PLAN GATES CONTENT (0112 — owner item 35, decision #311) ----------
        # المصفوفة المعتمدة للمجاني (6 مفاتيح plan_locked فقط) + السنتر
        # مستحق للصفحة الشخصية + انتهاء trial يُحسَب + بوابة إنشاء
        # روابط الحجز خادمياً (INSERT فقط — الروابط المنشورة تعمل كما
        # هي). البذرة على free/trial هي الكاشف: غيابها ⇒ المهاجرة لم
        # تُطبَّق ⇒ تخطٍّ موثّق. اشتراك other يُبدَّل بين الخطط داخل
        # القسم ويُرجع لحالته في finally؛ روابط التجهيز تُحذف.
        print("PLAN GATES CONTENT (0112):")
        seed0112 = sql(ref, "select features from plans where slug = 'free'")
        def g12_json(v):
            if isinstance(v, str):
                try:
                    return json.loads(v)
                except Exception:
                    return {}
            return v or {}

        def g12_states(jwt, tid):
            s, b = rest(url, anon, "POST",
                        "/rest/v1/rpc/effective_entitlements",
                        jwt=jwt, body={"p_teacher_id": tid})
            if s == 200 and isinstance(b, dict):
                return b
            return {}

        def g12_set_plan(slug, status="active", trial_ends=None):
            te = ("NULL" if trial_ends is None
                  else f"'{trial_ends}'")
            sql(ref, "insert into subscriptions "
                     "(teacher_id, plan_slug, status, trial_ends_at) values "
                     f"('{other_teacher_id}', '{slug}', '{status}', {te}) "
                     "on conflict (teacher_id) do update "
                     f"set plan_slug = '{slug}', status = '{status}', "
                     f"trial_ends_at = {te}")

        def g12_personal_page(tid):
            r = sql(ref, "select public.teacher_has_personal_page("
                         f"'{tid}') as e")
            return bool(r and r[0].get("e"))

        free_f = g12_json((seed0112 or [{}])[0].get("features"))
        if free_f.get("booking_page") != "plan_locked":
            print("  SKIP 0112 live section — free plan seed is absent "
                  "on this database (migration not applied yet)")
        else:
            other_sub0112 = sql(ref, "select plan_slug, status, "
                                     "trial_ends_at from subscriptions "
                                     f"where teacher_id = '{other_teacher_id}'")
            other_had0112 = bool(other_sub0112)
            raw_free = "authz-0112-free-token"
            raw_pro = "authz-0112-pro-token"
            hash_free = hashlib.sha256(raw_free.encode()).hexdigest()
            hash_pro = hashlib.sha256(raw_pro.encode()).hexdigest()
            try:
                # (1-3) المجاني: الستة مقفولة، والأساسيات والحدّية شغالة.
                g12_set_plan("free")
                ent = g12_states(other_jwt, other_teacher_id)
                st = ent.get("states") or {}
                check("0112 free states: the six keys resolve plan_locked",
                      all(st.get(k) == "plan_locked" for k in
                          ("personal_page", "booking_page", "analytics",
                           "at_risk", "export", "multi_centre")),
                      f"got {str(st)[:200]}")
                check("0112 free basics stay working",
                      all(st.get(k) == "working" for k in
                          ("home", "students", "groups", "schedule")),
                      f"got {str(st)[:160]}")
                check("0112 borderline keys stay open for free",
                      st.get("ai_assistant") == "working"
                      and st.get("team_accounts") == "working"
                      and st.get("announcements") == "working",
                      f"got ai={st.get('ai_assistant')} "
                      f"team={st.get('team_accounts')} "
                      f"ann={st.get('announcements')}")
                # (4) صفحة القفل تسمّي باقة الترقية الصحيحة.
                un = ent.get("unlock_plans") or {}
                check("0112 unlock plans name pro (center for multi_centre)",
                      all(un.get(k) == "pro" for k in
                          ("personal_page", "booking_page", "analytics",
                           "at_risk", "export"))
                      and un.get("multi_centre") == "center",
                      f"got {str(un)[:160]}")
                # (5) trial القديمة مرآة للمجاني.
                g12_set_plan("trial")
                st_t = (g12_states(other_jwt, other_teacher_id)
                        .get("states") or {})
                check("0112 legacy trial mirrors free (six plan_locked)",
                      all(st_t.get(k) == "plan_locked" for k in
                          ("personal_page", "booking_page", "analytics",
                           "at_risk", "export", "multi_centre")),
                      f"got {str(st_t)[:200]}")
                # (6) برو لا يمسّه القفل.
                g12_set_plan("pro")
                st_p = (g12_states(other_jwt, other_teacher_id)
                        .get("states") or {})
                check("0112 pro is unaffected (six working)",
                      all(st_p.get(k) == "working" for k in
                          ("personal_page", "booking_page", "analytics",
                           "at_risk", "export", "multi_centre")),
                      f"got {str(st_p)[:200]}")
                # (7) السنتر مستحق للصفحة الشخصية، والمجاني لا.
                g12_set_plan("center")
                check("0112 center IS entitled to the personal page",
                      g12_personal_page(other_teacher_id),
                      "got False")
                g12_set_plan("free")
                check("0112 free is NOT entitled to the personal page",
                      not g12_personal_page(other_teacher_id),
                      "got True")
                # (8) انتهاء trial يُحسَب: منتهٍ يفقد، وسارٍ يحتفظ.
                g12_set_plan("pro", "trial", "2000-01-01T00:00:00+00:00")
                check("0112 an expired trial loses the personal page",
                      not g12_personal_page(other_teacher_id),
                      "got True")
                g12_set_plan("pro", "trial", "2999-01-01T00:00:00+00:00")
                check("0112 a live trial keeps the personal page",
                      g12_personal_page(other_teacher_id),
                      "got False")
                # (9) بوابة الإنشاء: المجاني لا ينشئ رابط حجز جديداً.
                g12_set_plan("free")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/enrolment_links",
                            jwt=other_jwt,
                            body={"teacher_id": other_teacher_id,
                                  "token_hash": hash_free,
                                  "enabled": True})
                check("0112 a free teacher cannot create a booking link",
                      s >= 400 and "booking page" in str(b),
                      f"got {s} {str(b)[:120]}")
                # (10) الرابط المنشور أصلاً يخدم والـ UPDATE يمر وهو مجاني.
                g12_set_plan("pro")
                sql(ref, "insert into enrolment_links (teacher_id, "
                         "token_hash, token_plain, enabled) values "
                         f"('{other_teacher_id}', '{hash_pro}', "
                         f"'{raw_pro}', true)")
                g12_set_plan("free")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/enrolment_page_by_token",
                            body={"p_token": raw_pro})
                check("0112 a published link keeps serving after the "
                      "plan drops to free",
                      s == 200 and isinstance(b, dict) and "groups" in b,
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "PATCH",
                            "/rest/v1/enrolment_links"
                            f"?teacher_id=eq.{other_teacher_id}",
                            jwt=other_jwt, body={"enabled": False})
                check("0112 updates to an existing link pass while free",
                      s == 200, f"got {s} {str(b)[:120]}")
                sql(ref, "delete from enrolment_links where "
                         f"teacher_id = '{other_teacher_id}'")
                # (11) برو ينشئ رابطاً جديداً من العميل نفسه.
                g12_set_plan("pro")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/enrolment_links",
                            jwt=other_jwt,
                            body={"teacher_id": other_teacher_id,
                                  "token_hash": hash_pro,
                                  "enabled": True})
                check("0112 a pro teacher CAN create a booking link",
                      s in (200, 201), f"got {s} {str(b)[:120]}")
            finally:
                sql(ref, "delete from enrolment_links where "
                         f"teacher_id = '{other_teacher_id}'")
                if other_had0112:
                    r0 = other_sub0112[0]
                    te0 = ("NULL" if r0.get("trial_ends_at") is None
                           else f"'{r0['trial_ends_at']}'")
                    sql(ref, "update subscriptions set "
                             f"plan_slug = '{r0['plan_slug']}', "
                             f"status = '{r0['status']}', "
                             f"trial_ends_at = {te0} "
                             f"where teacher_id = '{other_teacher_id}'")
                else:
                    sql(ref, "delete from subscriptions where "
                             f"teacher_id = '{other_teacher_id}'")
        # ---------- SUBSCRIPTION BOOTSTRAP GUARANTEE (0114 — جرد الأدمن 2026-12-02) ----------
        # فجوة الاشتراكات: تعبئة 0058 الرجعية كانت لقطة لمرة واحدة،
        # ومسارات إنشاء المدرّس (RPC التسجيل الذاتي + إدراج العميل
        # المباشر الاحتياطي) لم تُنشئ صف اشتراك قط — فكل مدرّس سجّل
        # بعد 0058 بلا باقة (على الديمو: 8 اشتراكات مقابل 20 مدرّساً).
        # 0114 تضمن الصف بتريجر AFTER INSERT على teachers (مرآة عقد
        # 0058: trial/active/بلا نهاية تجربة، وon conflict do nothing
        # فلا يُمسّ صف قائم) + تعبئة رجعية بنفس العقد.
        # ⚠️ المهاجرة مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة** بعد
        # بقاعدة تجميد الفيز (أمر مالك 2026-11-25): القسم يفحص وجود
        # التريجر أولاً — إن غاب يطبع تخطياً موثقاً (لا فشل — الغياب
        # هو الحالة المتوقعة حتى البوابة)، وبعد التطبيق يشتغل كاملاً
        # تلقائياً في نفس التشغيلة.
        print("SUBSCRIPTION BOOTSTRAP GUARANTEE (0114):")
        trg0114 = sql(ref, "select count(*) as c from pg_trigger "
                           "where tgname = "
                           "'teachers_subscription_bootstrap_trg' "
                           "and not tgisinternal")
        if not trg0114 or int(trg0114[0]["c"]) == 0:
            print("  SKIP 0114 live section — migration 0114 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate)")
        else:
            uid0114 = uid0114b = uid0114c = None
            try:
                # المسار ١: إدراج مباشر بـSQL (مسار العميل الاحتياطي
                # وإدراجات مفتاح الخدمة) — التريجر يزرع الصف فوراً.
                uid0114 = create_user_sql(
                    ref, "authz-0114@teacher-app.test", pw_other)
                sql(ref, "insert into teachers (id, owner_user_id, "
                         "display_name) values "
                         f"('{uid0114}', '{uid0114}', 'authz 0114 direct')")
                sub0114 = sql(ref, "select plan_slug, status, "
                                   "trial_ends_at from subscriptions "
                                   f"where teacher_id = '{uid0114}'")
                check("0114: direct-insert teacher is born with a "
                      "trial/active subscription",
                      bool(sub0114) and sub0114[0]["plan_slug"] == "trial"
                      and sub0114[0]["status"] == "active"
                      and sub0114[0]["trial_ends_at"] is None,
                      f"got {sub0114}")

                # صف قائم لا يُمسّ: رقِّ باقة الأول ثم أنشئ مدرّساً
                # ثانياً — اشتراك الأول يبقى كما رقّاه الأدمن.
                sql(ref, "update subscriptions set plan_slug = 'pro' "
                         f"where teacher_id = '{uid0114}'")
                uid0114b = create_user_sql(
                    ref, "authz-0114-b@teacher-app.test", pw_other)
                sql(ref, "insert into teachers (id, owner_user_id, "
                         "display_name) values "
                         f"('{uid0114b}', '{uid0114b}', 'authz 0114 second')")
                sub0114b = sql(ref, "select plan_slug from subscriptions "
                                    f"where teacher_id = '{uid0114}'")
                check("0114: an existing (admin-changed) subscription "
                      "is never overwritten",
                      bool(sub0114b) and sub0114b[0]["plan_slug"] == "pro",
                      f"got {sub0114b}")

                # المسار ٢: RPC التسجيل الذاتي بجلسة حقيقية — المدرّس
                # يولد باشتراكه في نفس المعاملة. يُتخطى فرعياً فقط إن
                # كان تسجيل القاعدة مغلقاً (بوابة 0057 قرار تشغيل).
                reg0114 = sql(ref, "select (value)::text as v from "
                                   "platform_settings where key = "
                                   "'registration_open'")
                if reg0114 and reg0114[0]["v"] != "true":
                    print("  SKIP 0114 RPC sub-check — registration_open "
                          "is false on this database (0057 gate)")
                else:
                    uid0114c = create_user_sql(
                        ref, "authz-0114-c@teacher-app.test", pw_other)
                    jwt0114, _ = sign_in(url, anon,
                                         "authz-0114-c@teacher-app.test",
                                         pw_other)
                    s, b = rest(url, anon, "POST",
                                "/rest/v1/rpc/"
                                "create_teacher_profile_for_self",
                                jwt=jwt0114,
                                body={"p_display_name": "authz 0114 rpc",
                                      "p_phone": "01000000114"})
                    sub0114c = sql(ref, "select plan_slug, status from "
                                        "subscriptions where teacher_id "
                                        f"= '{uid0114c}'")
                    check("0114: RPC self-signup teacher is born with "
                          "a trial/active subscription",
                          s == 200 and bool(sub0114c)
                          and sub0114c[0]["plan_slug"] == "trial"
                          and sub0114c[0]["status"] == "active",
                          f"got {s} {str(b)[:120]} subs={sub0114c}")
            finally:
                for u in (uid0114, uid0114b, uid0114c):
                    if u:
                        sql(ref, "delete from teachers where "
                                 f"owner_user_id = '{u}'")
                        sql(ref, "delete from auth.users where "
                                 f"id = '{u}'")
            meta0114 = sql(ref, "select prosecdef as d from pg_proc "
                                "where proname = "
                                "'bootstrap_teacher_subscription' and "
                                "pronamespace = "
                                "'public'::regnamespace")
            check("0114 bootstrap function is SECURITY DEFINER",
                  bool(meta0114) and meta0114[0].get("d") in (True, 1),
                  f"got {meta0114}")
        # ---------- BACKUP STAMP SETTER (0116 — بند جرد 2026-12-02) ----------
        # ختم آخر نسخة ليلية: دالة كتابة ‏platform_settings.last_backup_at
        # الوحيدة — التنفيذ service_role وحده (بوابة التنفيذ هي الحارس،
        # نمط 0026): لا authenticated ولا anon ولا حتى جلسة أدمن منصة
        # تقدر تختم. غياب الدالة ⇒ المهاجرة مش مطبقة ⇒ تخطٍّ موثّق.
        print("BACKUP STAMP SETTER (0116):")
        fn0116 = sql(ref, "select to_regprocedure("
                          "'public.platform_set_backup_stamp(timestamptz)') as f")
        if not fn0116 or not fn0116[0].get("f"):
            print("  SKIP 0116 live section — platform_set_backup_stamp is "
                  "absent on this database (migration not applied yet)")
        else:
            meta0116 = sql(ref, "select p.prosecdef as d, "
                                "has_function_privilege('service_role', "
                                "'public.platform_set_backup_stamp(timestamptz)', "
                                "'EXECUTE') as svc_exec, "
                                "has_function_privilege('authenticated', "
                                "'public.platform_set_backup_stamp(timestamptz)', "
                                "'EXECUTE') as auth_exec, "
                                "has_function_privilege('anon', "
                                "'public.platform_set_backup_stamp(timestamptz)', "
                                "'EXECUTE') as anon_exec "
                                "from pg_proc p where p.proname = "
                                "'platform_set_backup_stamp' and "
                                "p.pronamespace = 'public'::regnamespace")
            check("0116 function is SECURITY DEFINER, service_role only",
                  meta0116 and meta0116[0].get("d") in (True, 1)
                  and meta0116[0].get("svc_exec") in (True, 1)
                  and meta0116[0].get("auth_exec") in (False, 0)
                  and meta0116[0].get("anon_exec") in (False, 0),
                  f"got {meta0116}")
            # لا جلسة عميل تقدر تستدعيها فعلياً (لا مدرس ولا أدمن):
            s, _b = rest(url, anon, "POST",
                         "/rest/v1/rpc/platform_set_backup_stamp",
                         jwt=demo_jwt, body={})
            check("0116 teacher JWT cannot call the stamp setter",
                  s in (401, 403, 404),
                  f"got {s}")
            pw_bk_admin = secrets.token_urlsafe(18)
            bk_admin_uid = create_user_sql(
                ref, "authz-bkadmin@teacher-app.test", pw_bk_admin)
            try:
                bk_admin_jwt, _ = sign_in(
                    url, anon, "authz-bkadmin@teacher-app.test",
                    pw_bk_admin)
                sql(ref, "insert into platform_admins (user_id, note) "
                         f"values ('{bk_admin_uid}', 'authz fixture 0116')")
                s, _b = rest(url, anon, "POST",
                             "/rest/v1/rpc/platform_set_backup_stamp",
                             jwt=bk_admin_jwt, body={})
                check("0116 platform-admin JWT cannot call the stamp "
                      "setter (service_role only)",
                      s in (401, 403, 404),
                      f"got {s}")
            finally:
                if bk_admin_uid:
                    sql(ref, "delete from teachers where "
                             f"owner_user_id = '{bk_admin_uid}'")
                    sql(ref, "delete from auth.users where "
                             f"id = '{bk_admin_uid}'")

        # ---------- PLATFORM ADMIN TEAM (0120 — فجوة الجرد #6) ----------
        # ⚠️ المهاجرة 0120 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود الدوال أولاً: إن
        # غابت يطبع تخطياً موثقاً (لا فشل — الغياب هو الحالة المتوقعة حتى
        # البوابة)، وبعد التطبيق يشتغل كاملاً تلقائياً في نفس التشغيلة.
        # الغرض: منح/سحب صفة الأدمن من اللوحة عبر RPCs موثّقة فقط —
        # غير الأدمن لا يقرأ الفريق ولا يمنح ولا يسحب، والجدول نفسه
        # يبقى بلا أي سياسة عميل (0055)، وكل فعل يترك سطر تدقيق.
        # حارس «الأدمن الأخير» لا يُمارَس هنا عمداً: ممارسته تتطلب حذف
        # أدمن حقيقيين من قاعدة الديمو (ممنوع) — إثباته في التحقق
        # الدلالي على PostgreSQL مؤقت داخل الـPR نفسه.
        print("PLATFORM ADMIN TEAM (0120):")
        team_probe = sql(ref, "select to_regprocedure("
                              "'public.platform_admin_team()') as f")
        if not team_probe or not team_probe[0].get("f"):
            print("  SKIP 0120 live section — migration 0120 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate)")
        else:
            pw_team_admin = secrets.token_urlsafe(18)
            pw_team_user = secrets.token_urlsafe(18)
            team_admin_uid = create_user_sql(
                ref, "authz-team-admin@teacher-app.test", pw_team_admin)
            team_user_uid = create_user_sql(
                ref, "authz-team-user@teacher-app.test", pw_team_user)
            try:
                team_admin_jwt, _ = sign_in(
                    url, anon, "authz-team-admin@teacher-app.test", pw_team_admin)
                sql(ref, "insert into platform_admins (user_id, note) values "
                         f"('{team_admin_uid}', 'authz team fixture')")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_admin_team",
                            body={})
                check("0120 anon cannot list the admin team",
                      s in (401, 403, 404), f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_admin_team",
                            jwt=other_jwt, body={})
                check("0120 a teacher cannot list the admin team",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_admin_grant",
                            jwt=other_jwt,
                            body={"p_email_or_user_id":
                                  "authz-team-user@teacher-app.test"})
                check("0120 a teacher cannot grant admin",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_admin_revoke",
                            jwt=other_jwt,
                            body={"p_user_id": team_admin_uid})
                check("0120 a teacher cannot revoke admin",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "GET",
                            "/rest/v1/platform_admins?select=user_id",
                            jwt=other_jwt)
                check("0120 platform_admins stays unreadable directly "
                      "(zero client policies)",
                      s == 200 and b == [], f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_admin_team",
                            jwt=team_admin_jwt, body={})
                check("0120 admin lists the team with emails",
                      s == 200 and isinstance(b, list)
                      and any(r.get("user_id") == team_admin_uid
                              and r.get("email")
                              == "authz-team-admin@teacher-app.test"
                              for r in b),
                      f"got {s} {str(b)[:160]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_admin_grant",
                            jwt=team_admin_jwt,
                            body={"p_email_or_user_id":
                                  "authz-team-user@teacher-app.test",
                                  "p_note": "authz fixture"})
                check("0120 admin grants by email via the audited RPC",
                      s == 200 and b == team_user_uid,
                      f"got {s} {str(b)[:120]}")
                audit = sql(ref, "select count(*) as c "
                                 "from platform_audit_log "
                                 "where action = 'admin_granted' "
                                 "and details ->> 'target_user_id' = "
                                 f"'{team_user_uid}'")
                check("0120 the grant wrote one audit row",
                      audit and int(audit[0]["c"]) == 1, f"got {audit}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_admin_grant",
                            jwt=team_admin_jwt,
                            body={"p_email_or_user_id":
                                  "authz-team-user@teacher-app.test"})
                check("0120 granting an existing admin is refused",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_admin_grant",
                            jwt=team_admin_jwt,
                            body={"p_email_or_user_id":
                                  "authz-team-ghost@teacher-app.test"})
                check("0120 granting an unknown account is refused",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_admin_revoke",
                            jwt=team_admin_jwt,
                            body={"p_user_id": team_user_uid})
                check("0120 admin revokes the granted user",
                      s == 200 and b == team_user_uid,
                      f"got {s} {str(b)[:120]}")
                audit = sql(ref, "select count(*) as c "
                                 "from platform_audit_log "
                                 "where action = 'admin_revoked' "
                                 "and details ->> 'target_user_id' = "
                                 f"'{team_user_uid}'")
                check("0120 the revoke wrote one audit row",
                      audit and int(audit[0]["c"]) == 1, f"got {audit}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_admin_revoke",
                            jwt=team_admin_jwt,
                            body={"p_user_id": team_user_uid})
                check("0120 revoking a non-admin is refused",
                      s >= 400, f"got {s} {str(b)[:120]}")
            finally:
                sql(ref, "delete from platform_audit_log "
                         "where action in ('admin_granted', 'admin_revoked') "
                         "and details ->> 'email' like 'authz-team-%'")
                sql(ref, "delete from auth.users "
                         f"where id in ('{team_admin_uid}', "
                         f"'{team_user_uid}')")
                left = sql(ref, "select "
                                "(select count(*) from platform_admins "
                                f"where user_id in ('{team_admin_uid}', "
                                f"'{team_user_uid}')) as pa, "
                                "(select count(*) from platform_audit_log "
                                "where action in ('admin_granted', "
                                "'admin_revoked') and details ->> 'email' "
                                "like 'authz-team-%') as al")
                check("0120 fixtures cleaned",
                      left and int(left[0]["pa"]) == 0
                      and int(left[0]["al"]) == 0, f"got {left}")
        # ---------- PLATFORM WHATSAPP SECTION (0119) ----------
        # ⚠️ المهاجرة 0119 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود الدالة أولاً: إن
        # غابت يطبع تخطياً موثقاً (لا فشل — الغياب هو الحالة المتوقعة
        # حتى البوابة)، وبعد التطبيق يشتغل كاملاً تلقائياً في نفس
        # التشغيلة.
        # الغرض: طبقة إدارة واتساب المنصة أدمن-فقط — لا مدرّس ولا مجهول
        # يقرأ الـoverview أو يغيّر الرقم/السنتر، وقاعدة الزوج (رقم
        # العرض + معرّف Meta معاً أو يُمسحان معاً) تُرفض عند كسرها،
        # وكل كتابة أدمن تترك سطرها في platform_audit_log
        # (whatsapp_number_changed / whatsapp_centre_settings_changed).
        # كل ما يُكتب هنا يُستعاد/يُنظَّف في finally: صف الإعدادات
        # الوحيد يرجع لقيمه المحفوظة حرفياً، وسنتر الاختبار المؤقت
        # وأسطر التدقيق والأدمن المؤقت يُحذفون.
        print("PLATFORM WHATSAPP SECTION (0119):")
        wa_probe = sql(ref, "select to_regprocedure("
                            "'public.platform_whatsapp_overview()') as f")
        if not wa_probe or not wa_probe[0].get("f"):
            print("  SKIP 0119 live section — migration 0119 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate — docs/PLATFORM-ADMIN-WHATSAPP.md)")
        else:
            pw_wa_admin = secrets.token_urlsafe(18)
            wa_admin_uid = create_user_sql(
                ref, "authz-wa-admin@teacher-app.test", pw_wa_admin)
            wa_teacher_uid = create_user_sql(
                ref, "authz-wa-centre@teacher-app.test", pw_other)
            wa_teacher_id = None
            saved_wa = sql(ref, "select display_number, phone_number_id, "
                                "waba_id, channel_enabled "
                                "from platform_whatsapp_settings where id = 1")
            saved_wa = saved_wa[0] if saved_wa else None
            try:
                wa_admin_jwt, _ = sign_in(
                    url, anon, "authz-wa-admin@teacher-app.test", pw_wa_admin)
                sql(ref, "insert into platform_admins (user_id, note) values "
                         f"('{wa_admin_uid}', 'authz whatsapp fixture')")
                sql(ref, "insert into teachers (owner_user_id, display_name) "
                         f"values ('{wa_teacher_uid}', 'authz 0119 centre')")
                wa_teacher_id = sql(
                    ref, "select id from teachers where "
                         f"owner_user_id = '{wa_teacher_uid}'")[0]["id"]
                # سلبيات: المدرّس والمجهول خارج القسم كلياً
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_whatsapp_overview",
                            jwt=demo_jwt)
                check("a teacher cannot read the whatsapp overview",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_whatsapp_overview")
                check("anon cannot read the whatsapp overview",
                      s in (401, 403, 404), f"got {s}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_whatsapp_set_number",
                            jwt=demo_jwt,
                            body={"p_display_number": "+200000000114",
                                  "p_phone_number_id": "0000000000114",
                                  "p_waba_id": None,
                                  "p_channel_enabled": False})
                check("a teacher cannot set the platform number",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_whatsapp_set_centre",
                            jwt=demo_jwt,
                            body={"p_teacher_id": wa_teacher_id,
                                  "p_channel_enabled": True,
                                  "p_monthly_cap": 100})
                check("a teacher cannot set centre whatsapp settings",
                      s >= 400, f"got {s} {str(b)[:120]}")
                # قاعدة الزوج: رقم عرض بلا معرّف Meta يُرفض من الخادم
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_whatsapp_set_number",
                            jwt=wa_admin_jwt,
                            body={"p_display_number": "+200000000114",
                                  "p_phone_number_id": None,
                                  "p_waba_id": None,
                                  "p_channel_enabled": False})
                check("half a number pair is rejected",
                      s >= 400, f"got {s} {str(b)[:120]}")
                # إيجابيات: تسجيل الرقم ثم ظهوره في الـoverview
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_whatsapp_set_number",
                            jwt=wa_admin_jwt,
                            body={"p_display_number": "+200000000114",
                                  "p_phone_number_id": "0000000000114",
                                  "p_waba_id": "0000000000114",
                                  "p_channel_enabled": True})
                check("admin registers the platform number",
                      s == 200 and isinstance(b, dict)
                      and b.get("registered") is True,
                      f"got {s} {str(b)[:160]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_whatsapp_overview",
                            jwt=wa_admin_jwt)
                wa_settings = b.get("settings") if isinstance(b, dict) else {}
                wa_centres = b.get("centres") if isinstance(b, dict) else []
                check("overview shows the registered number + centres",
                      s == 200 and wa_settings.get("registered") is True
                      and wa_settings.get("display_number") == "+200000000114"
                      and isinstance(wa_centres, list)
                      and any(c.get("teacher_id") == wa_teacher_id
                              for c in wa_centres),
                      f"got {s} {str(b)[:160]}")
                # ضبط قناة/سقف سنتر الاختبار ثم التحقق من رجوع القيم
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_whatsapp_set_centre",
                            jwt=wa_admin_jwt,
                            body={"p_teacher_id": wa_teacher_id,
                                  "p_channel_enabled": False,
                                  "p_monthly_cap": 114})
                check("admin sets the centre cap + disables its channel",
                      s == 200 and isinstance(b, dict)
                      and b.get("monthly_cap") == 114
                      and b.get("channel_enabled") is False,
                      f"got {s} {str(b)[:160]}")
                # التدقيق: فعلا الكتابة تركا سطريهما في سجل تدقيق المنصة
                audit = sql(ref, "select action, count(*) as c "
                                 "from platform_audit_log "
                                 "where action in ('whatsapp_number_changed', "
                                 "'whatsapp_centre_settings_changed') "
                                 f"and admin_user_id = '{wa_admin_uid}' "
                                 "group by action")
                audit_map = {r["action"]: int(r["c"]) for r in (audit or [])}
                check("both whatsapp writes are audit-logged",
                      audit_map.get("whatsapp_number_changed", 0) >= 1
                      and audit_map.get("whatsapp_centre_settings_changed", 0) >= 1,
                      f"got {audit}")
            finally:
                if wa_teacher_id:
                    sql(ref, "delete from platform_whatsapp_centre_settings "
                             f"where teacher_id = '{wa_teacher_id}'")
                    sql(ref, "delete from teachers "
                             f"where id = '{wa_teacher_id}'")
                sql(ref, "delete from platform_audit_log "
                         f"where admin_user_id = '{wa_admin_uid}' "
                         "and action in ('whatsapp_number_changed', "
                         "'whatsapp_centre_settings_changed')")
                if saved_wa is not None:
                    def wa_sql_text(v):
                        if v is None:
                            return "null"
                        return "'" + str(v).replace("'", "''") + "'"
                    sql(ref, "update platform_whatsapp_settings set "
                             "display_number = "
                             f"{wa_sql_text(saved_wa.get('display_number'))}, "
                             "phone_number_id = "
                             f"{wa_sql_text(saved_wa.get('phone_number_id'))}, "
                             "waba_id = "
                             f"{wa_sql_text(saved_wa.get('waba_id'))}, "
                             "channel_enabled = "
                             f"{str(bool(saved_wa.get('channel_enabled'))).lower()} "
                             "where id = 1")
                sql(ref, "delete from platform_admins "
                         f"where user_id = '{wa_admin_uid}'")
                sql(ref, "delete from auth.users "
                         f"where id in ('{wa_admin_uid}', '{wa_teacher_uid}')")
                left = sql(ref, "select "
                                "(select count(*) from platform_admins "
                                f"where user_id = '{wa_admin_uid}') as pa, "
                                "(select count(*) from platform_audit_log "
                                f"where admin_user_id = '{wa_admin_uid}') as au")
                check("0119 fixtures cleaned",
                      left and int(left[0]["pa"]) == 0
                      and int(left[0]["au"]) == 0, f"got {left}")

        # ---------- EXAM ACCOUNT LOGIN (0121 — قرار المالك 2026-12-03) ----------
        # بدء محاولة الامتحان بحساب الطالب نفسه (جلسة بوابة الطالب)
        # بدل الكود وحده: exam_start_attempt_account تتحقق من الجلسة
        # داخلياً (portal_resolve_session_account) ثم تفوّض إلى
        # exam_start_attempt بكود الطالب صاحب الجلسة — فكل قواعد
        # مسار الكود (نشر/نافذة/خنق/إيقاف/مجموعة/حد محاولات) تنطبق
        # حرفياً، والمحاولة تتربط بصف الطالب صاحب الحساب. رفض
        # الجمهور مصمم {error} بلا أي محتوى وبلا محاولة تُنشأ.
        # نفس نمط 0113: غياب الدالة ⇒ تخطٍّ ذاتي.
        print("EXAM ACCOUNT LOGIN (0121):")
        fn121 = sql(ref, "select to_regprocedure("
                         "'public.exam_start_attempt_account(text,text)') as f")
        if not fn121 or not fn121[0].get("f"):
            print("  SKIP 0121 live section — exam_start_attempt_account "
                  "is absent on this database (migration not applied yet)")
        else:
            import hashlib as _hl121
            pw121 = "Authz121!student"
            pw121x = "Authz121!other"
            pw121g = "Authz121!guardian"
            grp121 = stu121_id = stu121_code = None
            asmt121 = q121 = exam121 = None
            stu121x_id = grd121 = other_teacher121 = None
            att121 = None
            try:
                grp121 = sql(ref, "insert into groups (teacher_id, name, "
                                  "start_time) values "
                                  f"('{demo_teacher}', 'authz-0121', '10:00') "
                                  "returning id")[0]["id"]
                stu121 = sql(ref, "insert into students (teacher_id, name) "
                                  f"values ('{demo_teacher}', 'authz-0121') "
                                  "returning id, public_code")[0]
                stu121_id, stu121_code = stu121["id"], stu121["public_code"]
                sql(ref, "insert into enrollments (teacher_id, student_id, "
                         f"group_id) values ('{demo_teacher}', "
                         f"'{stu121_id}', '{grp121}')")
                asmt121 = sql(ref, "insert into assessments (teacher_id, "
                                   "group_id, title, max_score) values "
                                   f"('{demo_teacher}', '{grp121}', "
                                   "'authz-0121 exam', 5) returning id")[0]["id"]
                q121 = sql(ref, "insert into assessment_questions "
                                "(teacher_id, assessment_id, type, text, "
                                "options, correct_answer, points) values "
                                f"('{demo_teacher}', '{asmt121}', 'mcq', "
                                "'authz-0121 q1', "
                                "'[\"authz121-yes\", \"authz121-no\"]'::jsonb, "
                                "'authz121-yes', 5) returning id")[0]["id"]
                exam121 = sql(ref, "insert into online_exams (teacher_id, "
                                   "assessment_id, group_id, status, "
                                   "max_attempts) values "
                                   f"('{demo_teacher}', '{asmt121}', "
                                   f"'{grp121}', 'published', 3) "
                                   "returning id")[0]["id"]
                raw121 = "authz121-raw-token"
                hash121 = _hl121.sha256(raw121.encode()).hexdigest()
                sql(ref, "insert into online_exam_tokens (teacher_id, "
                         "exam_id, token_hash, expires_at) values "
                         f"('{demo_teacher}', '{exam121}', '{hash121}', "
                         "now() + interval '1 day')")
                # حساب الطالب وجلسته عبر مسار البوابة الحقيقي نفسه
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/portal_account_upsert",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_role": "student",
                                  "p_target_id": stu121_id,
                                  "p_password": pw121})
                check("0121 fixture: student portal account created",
                      s == 200, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_login",
                            body={"p_username": stu121_code,
                                  "p_password": pw121})
                sess121 = b.get("session_token") if isinstance(b, dict) else None
                check("0121 fixture: student login issues a session",
                      s == 200 and bool(sess121), f"got {s} {str(b)[:120]}")
                # (1) البدء بالحساب ينجح للطالب المسجّل في مجموعة الامتحان
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/exam_start_attempt_account",
                            body={"p_token": raw121,
                                  "p_session_token": sess121})
                check("0121 account start succeeds for the enrolled student",
                      s == 200 and isinstance(b, dict)
                      and bool(b.get("attempt_id"))
                      and (b.get("student") or {}).get("name") == "authz-0121",
                      f"got {s} {str(b)[:160]}")
                att121 = b.get("attempt_id") if isinstance(b, dict) else None
                bound121 = sql(ref, "select student_id from exam_attempts "
                                    f"where id = '{att121}'") if att121 else []
                check("0121 attempt is bound to the session's own student row",
                      bool(bound121)
                      and bound121[0]["student_id"] == stu121_id,
                      f"got {bound121}")
                pres121 = (json.dumps(b.get("presentation"))
                           if isinstance(b, dict) else "")
                check("0121 presentation carries options but no correct answers",
                      "correct_answer" not in pres121
                      and "authz121-yes" in pres121,
                      f"got {pres121[:160]}")
                # (2) مسار الكود كما هو: يستأنف المحاولة نفسها
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/exam_start_attempt",
                            body={"p_token": raw121,
                                  "p_student_code": stu121_code})
                check("0121 code path still resumes the same attempt",
                      s == 200 and isinstance(b, dict)
                      and b.get("attempt_id") == att121,
                      f"got {s} {str(b)[:160]}")
                # (3) التسليم من محاولة بدأت بالحساب يُصحَّح ويتربط
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/exam_submit_attempt",
                            body={"p_token": raw121,
                                  "p_attempt_id": att121,
                                  "p_answers": {q121: "authz121-yes"}})
                check("0121 account-started attempt submits with full marks",
                      s == 200 and isinstance(b, dict)
                      and float(b.get("score", -1)) == 5.0,
                      f"got {s} {str(b)[:160]}")
                # (4) طالب مدرّس آخر (حساب وجلسة حقيقيان): رفض مصمم
                # ولا محاولة تُنشأ على امتحان مش امتحانه
                other_teacher121 = sql(
                    ref, "select id from teachers where "
                         f"owner_user_id = '{other_uid}'")[0]["id"]
                stu121x = sql(ref, "insert into students (teacher_id, name) "
                                   f"values ('{other_teacher121}', "
                                   "'authz-0121-x') returning id, "
                                   "public_code")[0]
                stu121x_id = stu121x["id"]
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/portal_account_upsert",
                            jwt=other_jwt,
                            body={"p_teacher_id": other_teacher121,
                                  "p_role": "student",
                                  "p_target_id": stu121x_id,
                                  "p_password": pw121x})
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_login",
                            body={"p_username": stu121x["public_code"],
                                  "p_password": pw121x})
                sess121x = (b.get("session_token")
                            if isinstance(b, dict) else None)
                before121x = sql(ref, "select count(*) as c from "
                                      "exam_attempts where "
                                      f"exam_id = '{exam121}'")[0]["c"]
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/exam_start_attempt_account",
                            body={"p_token": raw121,
                                  "p_session_token": sess121x})
                after121x = sql(ref, "select count(*) as c from "
                                     "exam_attempts where "
                                     f"exam_id = '{exam121}'")[0]["c"]
                check("0121 a student of another teacher is denied, "
                      "no attempt created",
                      s == 200 and isinstance(b, dict)
                      and b.get("error") == "student not in exam group"
                      and int(after121x) == int(before121x),
                      f"got {s} {str(b)[:160]}")
                # (5) جلسة ولي أمر: الامتحان لحساب الطالب نفسه فقط
                grd121 = sql(ref, "insert into guardians (teacher_id, "
                                   "display_name, phone) values "
                                   f"('{demo_teacher}', 'authz-0121-g', "
                                   "'01012101210') returning id")[0]["id"]
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/portal_account_upsert",
                            jwt=demo_jwt,
                            body={"p_teacher_id": demo_teacher,
                                  "p_role": "guardian",
                                  "p_target_id": grd121,
                                  "p_password": pw121g})
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_login",
                            body={"p_username": "01012101210",
                                  "p_password": pw121g})
                sess121g = (b.get("session_token")
                            if isinstance(b, dict) else None)
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/exam_start_attempt_account",
                            body={"p_token": raw121,
                                  "p_session_token": sess121g})
                check("0121 a guardian session is refused "
                      "(student account required)",
                      s == 200 and isinstance(b, dict)
                      and b.get("error") == "student account required",
                      f"got {s} {str(b)[:160]}")
                # (6) توكن جلسة وهمي: رفض جلسة مصمم، لا خطأ خام
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/exam_start_attempt_account",
                            body={"p_token": raw121,
                                  "p_session_token": "bogus-session-121"})
                check("0121 a bogus session token is refused as invalid",
                      s == 200 and isinstance(b, dict)
                      and b.get("error") == "portal session invalid",
                      f"got {s} {str(b)[:160]}")
            except Exception as exc:
                # انهيار إعداد/تنظيف القسم يُسجَّل فشلاً باسمه (نمط 0074)
                check("0121 section crashed", False, f"{exc}")
            finally:
                # تنظيف بنطاق الفيكستشر (الجلسات تتسلسل من الحسابات)
                if exam121:
                    sql(ref, "delete from exam_attempts where "
                             f"exam_id = '{exam121}'")
                    sql(ref, "delete from exam_start_throttle where "
                             f"exam_id = '{exam121}'")
                    sql(ref, "delete from online_exam_tokens where "
                             f"exam_id = '{exam121}'")
                    sql(ref, "delete from online_exams where "
                             f"id = '{exam121}'")
                if asmt121:
                    sql(ref, "delete from assessment_questions where "
                             f"assessment_id = '{asmt121}'")
                    sql(ref, "delete from assessments where "
                             f"id = '{asmt121}'")
                for sid121 in (stu121_id, stu121x_id):
                    if sid121:
                        sql(ref, "delete from portal_accounts where "
                                 f"student_id = '{sid121}'")
                if grd121:
                    sql(ref, "delete from portal_accounts where "
                             f"guardian_id = '{grd121}'")
                    sql(ref, "delete from guardians where "
                             f"id = '{grd121}'")
                if grp121:
                    sql(ref, "delete from enrollments where "
                             f"group_id = '{grp121}'")
                    sql(ref, "delete from groups where "
                             f"id = '{grp121}'")
                for sid121 in (stu121_id, stu121x_id):
                    if sid121:
                        sql(ref, "delete from students where "
                                 f"id = '{sid121}'")
                left121 = sql(
                    ref, "select "
                         "(select count(*) from exam_attempts where "
                         f"exam_id = '{exam121}') as atts, "
                         "(select count(*) from portal_accounts where "
                         "student_id in ('" + str(stu121_id) + "', '"
                         + str(stu121x_id) + "')) as accts, "
                         "(select count(*) from groups where "
                         f"id = '{grp121}') as grps")
                check("0121 fixtures cleaned",
                      left121 and int(left121[0]["atts"]) == 0
                      and int(left121[0]["accts"]) == 0
                      and int(left121[0]["grps"]) == 0,
                      f"got {left121}")

        # ---------- UNIFIED PORTAL IDENTITY (0122 — الحساب الموحّد) ----------
        # خطة UNIFIED-STUDENT-ACCOUNT (قرار المالك 2026-12-01): هوية
        # واحدة عبر السناتر فوق حسابات 0040 القائمة — دخول v2 بمعرّف
        # واحد (يوزرنيم أو موبايل، بأرقام عربية-هندية كمان)، تجميع
        # تلقائي حتمي للمتشاركين في (الدور + الهاتف + بصمة كلمة السر)،
        # ادعاء سنتر آخر باعتماده مرة واحدة (منتقي 0099 عند التعدد)،
        # وحمولة موحدة لا ترى إلا روابط الهوية نفسها. نفس نمط 0117/
        # 0121: غياب الدالة ⇒ تخطٍّ ذاتي موثّق حتى تطبيق 0122 عند
        # بوابة التجميد. التجميع دالة داخلية مسحوبة من العملاء —
        # القسم يناديها عبر SQL الإدارة (مسار الخادم) على فيكستشراته.
        print("UNIFIED PORTAL IDENTITY (0122):")
        fn122 = sql(ref, "select to_regprocedure("
                         "'public.portal_login_v2(text,text)') as f")
        if not fn122 or not fn122[0].get("f"):
            print("  SKIP 0122 live section — portal_login_v2 is absent "
                  "on this database (migration 0122 not applied yet)")
        else:
            pw122_group = "Authz122!group"
            pw122_a = "Authz122!alpha"
            pw122_b = "Authz122!beta"
            pw122_c = "Authz122!claim"
            pw122_choice = "Authz122!choice"
            pw122_x = "Authz122!xray"
            pw122_guard = "Authz122!guard"
            pw122_lock = "Authz122!lock"
            pw122_owner_c = secrets.token_urlsafe(18)
            uid122_c = None
            t122_c = None
            stu122_ids = []
            grd122_ids = []
            lock122_id = None
            try:
                t122_b = sql(ref, "select id from teachers where "
                                  f"owner_user_id = '{other_uid}'")[0]["id"]
                uid122_c = create_user_sql(
                    ref, "authz-122-c@teacher-app.test", pw122_owner_c)
                sql(ref, "insert into teachers (owner_user_id, "
                         "display_name) values "
                         f"('{uid122_c}', 'Authz122 Centre C')")
                t122_c = sql(ref, "select id from teachers where "
                                  f"owner_user_id = '{uid122_c}'")[0]["id"]
                jwt122_c, _ = sign_in(url, anon,
                                      "authz-122-c@teacher-app.test",
                                      pw122_owner_c)

                # --- التجميع التلقائي: حسابان بنفس الهاتف والبصمة ---
                gst122_1 = sql(
                    ref, "insert into students (teacher_id, name, phone) "
                         f"values ('{demo_teacher}', 'authz-0122 group a', "
                         "'01012220007') returning id, public_code")[0]
                gst122_2 = sql(
                    ref, "insert into students (teacher_id, name, phone) "
                         f"values ('{t122_b}', 'authz-0122 group b', "
                         "'01012220007') returning id, public_code")[0]
                stu122_ids += [gst122_1["id"], gst122_2["id"]]
                hash122 = sql(
                    ref, "select crypt('" + pw122_group + "', "
                         "gen_salt('bf', 10)) as h")[0]["h"]
                sql(ref, "insert into portal_accounts (teacher_id, "
                         "student_id, role, username, password_hash) "
                         f"values ('{demo_teacher}', '{gst122_1['id']}', "
                         f"'student', '{gst122_1['public_code']}', "
                         f"'{hash122}')")
                sql(ref, "insert into portal_accounts (teacher_id, "
                         "student_id, role, username, password_hash) "
                         f"values ('{t122_b}', '{gst122_2['id']}', "
                         f"'student', '{gst122_2['public_code']}', "
                         f"'{hash122}')")
                twin122 = sql(
                    ref, "select count(*) as c, count(distinct "
                         "password_hash) as h from portal_accounts where "
                         f"student_id in ('{gst122_1['id']}', "
                         f"'{gst122_2['id']}')")[0]
                check("0122 fixture: twin accounts share one fingerprint",
                      int(twin122["c"]) == 2 and int(twin122["h"]) == 1,
                      f"got {twin122}")
                sql(ref, "select public.portal_identity_group_existing() "
                         "as n")
                grp122 = sql(
                    ref, "select identity_id, count(*) as c from "
                         "portal_identity_links where student_id in "
                         f"('{gst122_1['id']}', '{gst122_2['id']}') "
                         "group by identity_id")
                check("0122 grouping merges same phone + fingerprint "
                      "into one identity",
                      len(grp122) == 1 and int(grp122[0]["c"]) == 2,
                      f"got {grp122}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/portal_login_v2",
                            body={"p_identifier": "01012220007",
                                  "p_password": pw122_group})
                grp122_sess = (b.get("session_token")
                               if isinstance(b, dict) else None)
                grp122_centres = (b.get("centres")
                                  if isinstance(b, dict) else None)
                check("0122 grouped identity logs in by phone, "
                      "both centres listed",
                      s == 200 and bool(grp122_sess)
                      and isinstance(grp122_centres, list)
                      and len(grp122_centres) == 2,
                      f"got {s} {str(b)[:160]}")
                again122 = sql(
                    ref, "select public.portal_identity_group_existing() "
                         "as n")[0]["n"]
                grp122_after = sql(
                    ref, "select count(distinct identity_id) as ids, "
                         "count(*) as links from portal_identity_links "
                         f"where student_id in ('{gst122_1['id']}', "
                         f"'{gst122_2['id']}')")[0]
                check("0122 grouping is idempotent on re-run",
                      int(again122) == 0
                      and int(grp122_after["ids"]) == 1
                      and int(grp122_after["links"]) == 2,
                      f"got again={again122} after={grp122_after}")

                # --- حسابا سنترين منفصلين + ضبط اليوزرنيم عند أول ادعاء ---
                stu122_a = sql(
                    ref, "insert into students (teacher_id, name, phone) "
                         f"values ('{demo_teacher}', 'authz-0122 a', "
                         "'01012220001') returning id, public_code")[0]
                stu122_b = sql(
                    ref, "insert into students (teacher_id, name, phone) "
                         f"values ('{t122_b}', 'authz-0122 b', "
                         "'01012220002') returning id, public_code")[0]
                stu122_ids += [stu122_a["id"], stu122_b["id"]]
                s, ba = rest(url, anon, "POST",
                             "/rest/v1/rpc/portal_account_upsert",
                             jwt=demo_jwt,
                             body={"p_teacher_id": demo_teacher,
                                   "p_role": "student",
                                   "p_target_id": stu122_a["id"],
                                   "p_password": pw122_a})
                s2, bb = rest(url, anon, "POST",
                              "/rest/v1/rpc/portal_account_upsert",
                              jwt=other_jwt,
                              body={"p_teacher_id": t122_b,
                                    "p_role": "student",
                                    "p_target_id": stu122_b["id"],
                                    "p_password": pw122_b})
                check("0122 fixture: portal accounts created "
                      "for two centres",
                      s == 200 and isinstance(ba, dict)
                      and bool(ba.get("account_id"))
                      and s2 == 200 and isinstance(bb, dict)
                      and bool(bb.get("account_id")),
                      f"got {s} {str(ba)[:100]} / {s2} {str(bb)[:100]}")
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_login",
                            body={"p_username": stu122_a["public_code"],
                                  "p_password": pw122_a})
                sess122_legacy = (b.get("session_token")
                                  if isinstance(b, dict) else None)
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/portal_identity_set_username",
                            body={"p_session_token": sess122_legacy,
                                  "p_new_username": "authz122.student"})
                check("0122 first claim sets the global username "
                      "from a legacy session",
                      s == 200 and isinstance(b, dict)
                      and b.get("username") == "authz122.student",
                      f"got {s} {str(b)[:140]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/portal_login_v2",
                            body={"p_identifier": "authz122.student",
                                  "p_password": pw122_a})
                sess122_a = (b.get("session_token")
                             if isinstance(b, dict) else None)
                ident122_a = (b.get("identity_id")
                              if isinstance(b, dict) else None)
                centres122_a = (b.get("centres")
                                if isinstance(b, dict) else None)
                check("0122 login by username returns the identity session",
                      s == 200 and bool(sess122_a) and bool(ident122_a)
                      and isinstance(centres122_a, list)
                      and len(centres122_a) == 1
                      and centres122_a[0].get("teacher_id") == demo_teacher,
                      f"got {s} {str(b)[:160]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/portal_login_v2",
                            body={"p_identifier": "01012220001",
                                  "p_password": pw122_a})
                check("0122 login by phone resolves the same identity",
                      s == 200 and isinstance(b, dict)
                      and b.get("identity_id") == ident122_a,
                      f"got {s} {str(b)[:140]}")
                arab122 = "".join(chr(0x660 + int(ch))
                                  for ch in "01012220001")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/portal_login_v2",
                            body={"p_identifier": arab122,
                                  "p_password": pw122_a})
                check("0122 login accepts Arabic-Indic digits",
                      s == 200 and isinstance(b, dict)
                      and b.get("identity_id") == ident122_a,
                      f"got {s} {str(b)[:140]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/portal_login_v2",
                            body={"p_identifier": "AUTHZ122.STUDENT",
                                  "p_password": pw122_a})
                check("0122 username login is case-insensitive",
                      s == 200 and isinstance(b, dict)
                      and b.get("identity_id") == ident122_a,
                      f"got {s} {str(b)[:140]}")
                s, b_wrong122 = rest(url, anon, "POST",
                                     "/rest/v1/rpc/portal_login_v2",
                                     body={"p_identifier":
                                           "authz122.student",
                                           "p_password": "wrong-password"})
                s2, b_unknown122 = rest(url, anon, "POST",
                                        "/rest/v1/rpc/portal_login_v2",
                                        body={"p_identifier":
                                              "authz122.nobody",
                                              "p_password": "wrong-password"})
                check("0122 unknown identifier and wrong password "
                      "share one generic error",
                      s == 200 and s2 == 200
                      and b_wrong122 == {"error": "invalid credentials"}
                      and b_unknown122 == b_wrong122,
                      f"got {b_wrong122} / {b_unknown122}")

                # --- ادعاء السنتر الثاني باعتماده + الحمولة الموحدة ---
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/portal_identity_claim_centre",
                            body={"p_session_token": sess122_a,
                                  "p_target_identifier": "01012220002",
                                  "p_target_password": pw122_b})
                check("0122 claim links a second centre by its credential",
                      s == 200 and isinstance(b, dict)
                      and b.get("linked") is True
                      and b.get("teacher_id") == t122_b,
                      f"got {s} {str(b)[:160]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/portal_identity_overview",
                            body={"p_session_token": sess122_a})
                centres122_ov = (b.get("centres")
                                 if isinstance(b, dict) else None)
                check("0122 unified overview returns both linked centres",
                      s == 200 and isinstance(centres122_ov, list)
                      and len(centres122_ov) == 2
                      and {c.get("student_id") for c in centres122_ov}
                      == {stu122_a["id"], stu122_b["id"]},
                      f"got {s} {str(b)[:200]}")

                # --- ادعاء باعتماد خاطئ: رفض عام ولا رابط يُنشأ ---
                stu122_c = sql(
                    ref, "insert into students (teacher_id, name, phone) "
                         f"values ('{t122_b}', 'authz-0122 c', "
                         "'01012220003') returning id, public_code")[0]
                stu122_ids.append(stu122_c["id"])
                rest(url, anon, "POST", "/rest/v1/rpc/portal_account_upsert",
                     jwt=other_jwt,
                     body={"p_teacher_id": t122_b, "p_role": "student",
                           "p_target_id": stu122_c["id"],
                           "p_password": pw122_c})
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/portal_identity_claim_centre",
                            body={"p_session_token": sess122_a,
                                  "p_target_identifier": "01012220003",
                                  "p_target_password": "wrong-password"})
                links122_c = sql(
                    ref, "select count(*) as c from portal_identity_links "
                         f"where student_id = '{stu122_c['id']}'")[0]["c"]
                check("0122 wrong-credential claim is rejected "
                      "and links nothing",
                      s == 200 and b == {"error": "invalid credentials"}
                      and int(links122_c) == 0,
                      f"got {s} {str(b)[:120]} links={links122_c}")

                # --- تعدد المطابقات بنفس الاعتماد: منتقي ثم اختيار ---
                stu122_d = sql(
                    ref, "insert into students (teacher_id, name, phone) "
                         f"values ('{t122_b}', 'authz-0122 d', "
                         "'01012220005') returning id, public_code")[0]
                stu122_e = sql(
                    ref, "insert into students (teacher_id, name, phone) "
                         f"values ('{t122_c}', 'authz-0122 e', "
                         "'01012220005') returning id, public_code")[0]
                stu122_ids += [stu122_d["id"], stu122_e["id"]]
                rest(url, anon, "POST", "/rest/v1/rpc/portal_account_upsert",
                     jwt=other_jwt,
                     body={"p_teacher_id": t122_b, "p_role": "student",
                           "p_target_id": stu122_d["id"],
                           "p_password": pw122_choice})
                s, be122 = rest(url, anon, "POST",
                                "/rest/v1/rpc/portal_account_upsert",
                                jwt=jwt122_c,
                                body={"p_teacher_id": t122_c,
                                      "p_role": "student",
                                      "p_target_id": stu122_e["id"],
                                      "p_password": pw122_choice})
                acc122_e = (be122.get("account_id")
                            if isinstance(be122, dict) else None)
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/portal_identity_claim_centre",
                            body={"p_session_token": sess122_a,
                                  "p_target_identifier": "01012220005",
                                  "p_target_password": pw122_choice})
                choices122 = (b.get("choices")
                              if isinstance(b, dict) else None)
                check("0122 claim with two credential matches "
                      "returns the centre picker",
                      s == 200 and isinstance(b, dict)
                      and b.get("needs_choice") is True
                      and isinstance(choices122, list)
                      and len(choices122) == 2
                      and {c.get("teacher_id") for c in choices122}
                      == {t122_b, t122_c},
                      f"got {s} {str(b)[:200]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/portal_identity_claim_centre",
                            body={"p_session_token": sess122_a,
                                  "p_target_identifier": "01012220005",
                                  "p_target_password": pw122_choice,
                                  "p_target_account_id": acc122_e})
                links122_d = sql(
                    ref, "select count(*) as c from portal_identity_links "
                         f"where student_id = '{stu122_d['id']}'")[0]["c"]
                check("0122 claim choice links only the chosen centre",
                      s == 200 and isinstance(b, dict)
                      and b.get("linked") is True
                      and b.get("teacher_id") == t122_c
                      and int(links122_d) == 0,
                      f"got {s} {str(b)[:160]} links_d={links122_d}")

                # --- عزل الهويات: هوية ثانية لا ترى إلا سنترها ---
                stu122_x = sql(
                    ref, "insert into students (teacher_id, name, phone) "
                         f"values ('{demo_teacher}', 'authz-0122 x', "
                         "'01012220009') returning id, public_code")[0]
                stu122_ids.append(stu122_x["id"])
                rest(url, anon, "POST", "/rest/v1/rpc/portal_account_upsert",
                     jwt=demo_jwt,
                     body={"p_teacher_id": demo_teacher, "p_role": "student",
                           "p_target_id": stu122_x["id"],
                           "p_password": pw122_x})
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_login",
                            body={"p_username": stu122_x["public_code"],
                                  "p_password": pw122_x})
                sess122_x_legacy = (b.get("session_token")
                                    if isinstance(b, dict) else None)
                rest(url, anon, "POST",
                     "/rest/v1/rpc/portal_identity_set_username",
                     body={"p_session_token": sess122_x_legacy,
                           "p_new_username": "authz122.xray"})
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/portal_login_v2",
                            body={"p_identifier": "authz122.xray",
                                  "p_password": pw122_x})
                sess122_x = (b.get("session_token")
                             if isinstance(b, dict) else None)
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/portal_identity_overview",
                            body={"p_session_token": sess122_x})
                centres122_x = (b.get("centres")
                                if isinstance(b, dict) else None)
                check("0122 a second identity sees only its own centre",
                      s == 200 and isinstance(centres122_x, list)
                      and len(centres122_x) == 1
                      and centres122_x[0].get("student_id")
                      == stu122_x["id"],
                      f"got {s} {str(b)[:200]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/portal_identity_overview",
                            body={"p_session_token": sess122_a})
                check("0122 overview never includes an unlinked account",
                      s == 200 and isinstance(b, dict)
                      and stu122_x["id"] not in json.dumps(b),
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/portal_identity_claim_centre",
                            body={"p_session_token": sess122_a,
                                  "p_target_identifier": "01012220009",
                                  "p_target_password": pw122_x})
                check("0122 claiming another identity's account "
                      "gives the same generic error",
                      s == 200 and b == {"error": "invalid credentials"},
                      f"got {s} {str(b)[:120]}")

                # --- قواعد اليوزرنيم: محجوز / صيغة فاسدة ---
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/portal_identity_set_username",
                            body={"p_session_token": grp122_sess,
                                  "p_new_username": "authz122.student"})
                check("0122 a taken username is refused",
                      s == 200 and isinstance(b, dict)
                      and b.get("error") == "username taken",
                      f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/portal_identity_set_username",
                            body={"p_session_token": grp122_sess,
                                  "p_new_username": "9bad"})
                check("0122 an invalid username format is refused",
                      s == 200 and isinstance(b, dict)
                      and b.get("error") == "invalid username",
                      f"got {s} {str(b)[:120]}")

                # --- ولي الأمر: أولاد × مدرسون في حمولة واحدة ---
                grd122_a = sql(
                    ref, "insert into guardians (teacher_id, display_name, "
                         "phone) values "
                         f"('{demo_teacher}', 'authz-0122 guardian a', "
                         "'01012220006') returning id")[0]["id"]
                grd122_b = sql(
                    ref, "insert into guardians (teacher_id, display_name, "
                         "phone) values "
                         f"('{t122_b}', 'authz-0122 guardian b', "
                         "'01012220006') returning id")[0]["id"]
                grd122_ids += [grd122_a, grd122_b]
                sql(ref, "insert into guardian_students (teacher_id, "
                         "guardian_id, student_id) values "
                         f"('{demo_teacher}', '{grd122_a}', "
                         f"'{stu122_a['id']}')")
                sql(ref, "insert into guardian_students (teacher_id, "
                         "guardian_id, student_id) values "
                         f"('{t122_b}', '{grd122_b}', '{stu122_b['id']}')")
                s, bg122 = rest(url, anon, "POST",
                                "/rest/v1/rpc/portal_account_upsert",
                                jwt=demo_jwt,
                                body={"p_teacher_id": demo_teacher,
                                      "p_role": "guardian",
                                      "p_target_id": grd122_a,
                                      "p_password": pw122_guard})
                acc122_ga = (bg122.get("account_id")
                             if isinstance(bg122, dict) else None)
                s, bg122 = rest(url, anon, "POST",
                                "/rest/v1/rpc/portal_account_upsert",
                                jwt=other_jwt,
                                body={"p_teacher_id": t122_b,
                                      "p_role": "guardian",
                                      "p_target_id": grd122_b,
                                      "p_password": pw122_guard})
                acc122_gb = (bg122.get("account_id")
                             if isinstance(bg122, dict) else None)
                s, b = rest(url, anon, "POST", "/rest/v1/rpc/portal_login",
                            body={"p_username": "01012220006",
                                  "p_password": pw122_guard})
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/portal_login_choose",
                            body={"p_username": "01012220006",
                                  "p_password": pw122_guard,
                                  "p_account_id": acc122_ga})
                sess122_g = (b.get("session_token")
                             if isinstance(b, dict) else None)
                rest(url, anon, "POST",
                     "/rest/v1/rpc/portal_identity_claim_centre",
                     body={"p_session_token": sess122_g,
                           "p_target_identifier": "01012220006",
                           "p_target_password": pw122_guard})
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/portal_identity_claim_centre",
                            body={"p_session_token": sess122_g,
                                  "p_target_identifier": "01012220006",
                                  "p_target_password": pw122_guard,
                                  "p_target_account_id": acc122_gb})
                check("0122 guardian claim links the second teacher",
                      s == 200 and isinstance(b, dict)
                      and b.get("linked") is True
                      and b.get("teacher_id") == t122_b,
                      f"got {s} {str(b)[:160]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/portal_login_v2",
                            body={"p_identifier": "01012220006",
                                  "p_password": pw122_guard})
                sess122_g2 = (b.get("session_token")
                              if isinstance(b, dict) else None)
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/portal_identity_overview",
                            body={"p_session_token": sess122_g2})
                centres122_g = (b.get("centres")
                                if isinstance(b, dict) else None)
                check("0122 guardian overview spans children "
                      "across teachers",
                      s == 200 and isinstance(b, dict)
                      and b.get("role") == "guardian"
                      and isinstance(centres122_g, list)
                      and len(centres122_g) == 2
                      and stu122_a["id"] in json.dumps(b)
                      and stu122_b["id"] in json.dumps(b),
                      f"got {s} {str(b)[:200]}")

                # --- قفل الهوية بسياسة 0043: 8 فشلات ← قفل 15 دقيقة ---
                hash122_lock = sql(
                    ref, "select crypt('" + pw122_lock + "', "
                         "gen_salt('bf', 10)) as h")[0]["h"]
                lock122_id = sql(
                    ref, "insert into portal_identities (username, phone, "
                         "password_hash, display_name, role) values "
                         "('authz122lock', '01012220008', "
                         f"'{hash122_lock}', 'authz-0122 lock', 'student') "
                         "returning id")[0]["id"]
                for _ in range(8):
                    rest(url, anon, "POST", "/rest/v1/rpc/portal_login_v2",
                         body={"p_identifier": "authz122lock",
                               "p_password": "wrong-password"})
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/portal_login_v2",
                            body={"p_identifier": "authz122lock",
                                  "p_password": pw122_lock})
                lock122_row = sql(
                    ref, "select failed_attempts, locked_until from "
                         "portal_identities where "
                         f"id = '{lock122_id}'")[0]
                check("0122 identity locks after 8 failures "
                      "(correct password still rejected)",
                      s == 200 and b == {"error": "invalid credentials"}
                      and int(lock122_row["failed_attempts"]) >= 8
                      and lock122_row["locked_until"] is not None,
                      f"got {s} {str(b)[:120]} row={lock122_row}")

                # --- الزائر: لا قراءة هويات ولا نداء دالة التجميع ---
                s, b = rest(url, anon, "GET",
                            "/rest/v1/portal_identities?select=id")
                check("0122 anon reads no identity rows",
                      (s == 200 and b == []) or s in (401, 403),
                      f"got {s} {str(b)[:80]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/portal_identity_group_existing",
                            body={})
                check("0122 anon cannot call the grouping function",
                      s in (401, 403, 404), f"got {s}")
            except Exception as exc:
                # انهيار إعداد/تنظيف القسم يُسجَّل فشلاً باسمه (نمط 0113)
                check("0122 section crashed", False, f"{exc}")
            finally:
                stu122_in = ",".join(f"'{i}'" for i in stu122_ids) or \
                    "'00000000-0000-0000-0000-000000000000'"
                grd122_in = ",".join(f"'{i}'" for i in grd122_ids) or \
                    "'00000000-0000-0000-0000-000000000000'"
                sql(ref, "delete from portal_accounts where "
                         f"student_id in ({stu122_in}) or "
                         f"guardian_id in ({grd122_in})")
                sql(ref, "delete from portal_identity_links where "
                         f"student_id in ({stu122_in}) or "
                         f"guardian_id in ({grd122_in})")
                sql(ref, "delete from portal_identities where "
                         "phone like '0101222%' or "
                         "username like 'authz122%'")
                sql(ref, "delete from guardian_students where "
                         f"guardian_id in ({grd122_in})")
                sql(ref, f"delete from guardians where id in ({grd122_in})")
                sql(ref, f"delete from students where id in ({stu122_in})")
                if t122_c:
                    sql(ref, f"delete from teachers where id = '{t122_c}'")
                if uid122_c:
                    sql(ref, "delete from auth.users where "
                             f"id = '{uid122_c}'")
                left122 = sql(
                    ref, "select "
                         "(select count(*) from portal_accounts where "
                         f"student_id in ({stu122_in}) or "
                         f"guardian_id in ({grd122_in})) as accts, "
                         "(select count(*) from portal_identities where "
                         "phone like '0101222%' or username like "
                         "'authz122%') as idents, "
                         "(select count(*) from students where "
                         f"id in ({stu122_in})) as stus, "
                         "(select count(*) from teachers where id = '"
                         + str(t122_c) + "') as teas")
                check("0122 fixtures cleaned",
                      left122 and int(left122[0]["accts"]) == 0
                      and int(left122[0]["idents"]) == 0
                      and int(left122[0]["stus"]) == 0
                      and int(left122[0]["teas"]) == 0,
                      f"got {left122}")


        # ---------- CENTRE EXCEL (0117 — تصدير مركز + استيراد طلاب الأدمن) --
        # ⚠️ المهاجرة 0117 مكتوبة ومراجعة في الـPR لكنها **غير مطبّقة على
        # الإنتاج** بقاعدة تجميد الفيز (أمر مالك 2026-11-25): التطبيق عند
        # بوابة تجميد فيز 2 + QA فقط. القسم يفحص وجود الدالة أولاً: إن
        # غابت يطبع تخطياً موثقاً (لا فشل — الغياب هو الحالة المتوقعة حتى
        # البوابة)، وبعد التطبيق يشتغل كاملاً تلقائياً في نفس التشغيلة.
        # الغرض: تصدير المركز للأدمن وحده مع سطر تدقيق، استيراد الأدمن
        # عبر نقطة دخوله الموثّقة، بقاء نقطة دخول المدرس بحارسها الأصلي
        # (مالك/عضو فقط — الأدمن نفسه مرفوض منها)، ومحرك الأساس بلا أي
        # منحة تنفيذ لأدوار العميل. كل تركيبات القسم تُنظَّف في finally.
        print("CENTRE EXCEL (0117):")
        ce_probe = sql(ref, "select to_regprocedure("
                            "'public.platform_centre_export(uuid)') as f")
        if not ce_probe or not ce_probe[0].get("f"):
            print("  SKIP 0117 live section — migration 0117 is written but NOT "
                  "applied (phase-freeze rule 2026-11-25: application deferred "
                  "to the Phase-2 freeze + QA gate)")
        else:
            pw_ce_admin = secrets.token_urlsafe(18)
            pw_ce_owner = secrets.token_urlsafe(18)
            ce_admin_uid = create_user_sql(
                ref, "authz-ce-admin@teacher-app.test", pw_ce_admin)
            ce_owner_uid = create_user_sql(
                ref, "authz-ce-owner@teacher-app.test", pw_ce_owner)
            try:
                ce_admin_jwt, _ = sign_in(
                    url, anon, "authz-ce-admin@teacher-app.test", pw_ce_admin)
                ce_owner_jwt, _ = sign_in(
                    url, anon, "authz-ce-owner@teacher-app.test", pw_ce_owner)
                sql(ref, "insert into platform_admins (user_id, note) values "
                         f"('{ce_admin_uid}', 'authz 0117 fixture')")
                ce_teacher_id = sql(
                    ref, "insert into teachers (owner_user_id, display_name) "
                         f"values ('{ce_owner_uid}', 'authz 0117 centre') "
                         "returning id")[0]["id"]
                ce_row = {
                    "row_number": 2,
                    "student": {
                        "name": "طالب تدقيق 0117",
                        "grade": None, "school": None, "phone": None,
                        "guardian_name": "ولي أمر طالب تدقيق 0117",
                        "guardian_phone": None, "level_note": None,
                        "paused": False,
                    },
                    "enrollments": [], "public_code": None,
                }
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_centre_export",
                            jwt=ce_owner_jwt,
                            body={"p_teacher_id": ce_teacher_id})
                check("0117 a teacher cannot export a centre (even his own)",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_centre_export",
                            body={"p_teacher_id": ce_teacher_id})
                check("0117 anon cannot call platform_centre_export (no grant)",
                      s in (401, 403, 404), f"got {s}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_centre_export",
                            jwt=ce_admin_jwt,
                            body={"p_teacher_id": ce_teacher_id})
                check("0117 admin export returns the nine-key snapshot",
                      s == 200 and isinstance(b, dict)
                      and isinstance(b.get("students"), list)
                      and isinstance(b.get("invoices"), list)
                      and isinstance(b.get("invoice_balances"), list)
                      and isinstance(b.get("expenses"), list),
                      f"got {s} {str(b)[:160]}")
                ce_audit = sql(
                    ref, "select count(*) as c from platform_audit_log "
                         "where action = 'centre_exported' "
                         f"and admin_user_id = '{ce_admin_uid}' "
                         f"and target_teacher_id = '{ce_teacher_id}'")
                check("0117 admin export writes a centre_exported audit row",
                      ce_audit and int(ce_audit[0]["c"]) >= 1,
                      f"got {ce_audit}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_import_students_bulk",
                            jwt=ce_owner_jwt,
                            body={"p_teacher_id": ce_teacher_id,
                                  "p_rows": [ce_row]})
                check("0117 a teacher cannot use the admin import entry",
                      s >= 400, f"got {s} {str(b)[:120]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/platform_import_students_bulk",
                            jwt=ce_admin_jwt,
                            body={"p_teacher_id": ce_teacher_id,
                                  "p_rows": [ce_row]})
                ce_results = (b.get("results") if isinstance(b, dict)
                              else None) or []
                check("0117 admin import creates the student via the engine",
                      s == 200 and len(ce_results) == 1
                      and ce_results[0].get("ok") is True,
                      f"got {s} {str(b)[:160]}")
                ce_students = sql(
                    ref, "select count(*) as c from students "
                         f"where teacher_id = '{ce_teacher_id}'")
                check("0117 imported student landed under the target centre",
                      ce_students and int(ce_students[0]["c"]) == 1,
                      f"got {ce_students}")
                ce_audit2 = sql(
                    ref, "select count(*) as c from platform_audit_log "
                         "where action = 'students_imported' "
                         f"and admin_user_id = '{ce_admin_uid}' "
                         f"and target_teacher_id = '{ce_teacher_id}'")
                check("0117 admin import writes a students_imported audit row",
                      ce_audit2 and int(ce_audit2[0]["c"]) >= 1,
                      f"got {ce_audit2}")
                ce_row2 = dict(ce_row, row_number=3)
                ce_row2["student"] = dict(
                    ce_row["student"], name="طالب تدقيق 0117 الثاني")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/import_students_bulk",
                            jwt=ce_owner_jwt,
                            body={"p_teacher_id": ce_teacher_id,
                                  "p_rows": [ce_row2]})
                ce_results2 = (b.get("results") if isinstance(b, dict)
                               else None) or []
                check("0117 teacher entry still works for the owner (wrapper)",
                      s == 200 and len(ce_results2) == 1
                      and ce_results2[0].get("ok") is True,
                      f"got {s} {str(b)[:160]}")
                s, b = rest(url, anon, "POST",
                            "/rest/v1/rpc/import_students_bulk",
                            jwt=ce_admin_jwt,
                            body={"p_teacher_id": ce_teacher_id,
                                  "p_rows": [ce_row]})
                check("0117 an admin is rejected by the teacher import entry",
                      s >= 400, f"got {s} {str(b)[:120]}")
                ce_meta = sql(
                    ref, "select p.proname as n, p.prosecdef as d, "
                         "has_function_privilege('authenticated', "
                         "p.oid::regprocedure::text, 'EXECUTE') as auth_exec, "
                         "has_function_privilege('anon', "
                         "p.oid::regprocedure::text, 'EXECUTE') as anon_exec "
                         "from pg_proc p where p.pronamespace = "
                         "'public'::regnamespace and p.proname in "
                         "('platform_centre_export', "
                         "'platform_import_students_bulk', "
                         "'import_students_bulk', "
                         "'import_students_bulk_core')")
                ce_by_name = {r["n"]: r for r in (ce_meta or [])}
                ce_core = ce_by_name.get("import_students_bulk_core") or {}
                check("0117 core engine is DEFINER with NO client EXECUTE",
                      ce_core.get("d") in (True, 1)
                      and ce_core.get("auth_exec") in (False, 0)
                      and ce_core.get("anon_exec") in (False, 0),
                      f"got {ce_meta}")
                check("0117 entry points are DEFINER + authenticated EXECUTE",
                      all((ce_by_name.get(n) or {}).get("d") in (True, 1)
                          and (ce_by_name.get(n) or {}).get("auth_exec")
                          in (True, 1)
                          for n in ("platform_centre_export",
                                    "platform_import_students_bulk",
                                    "import_students_bulk")),
                      f"got {ce_meta}")
            finally:
                sql(ref, "delete from students where "
                         "teacher_id in (select id from teachers where "
                         f"owner_user_id = '{ce_owner_uid}')")
                sql(ref, "delete from platform_audit_log where "
                         f"admin_user_id = '{ce_admin_uid}'")
                sql(ref, "delete from platform_admins where "
                         f"user_id = '{ce_admin_uid}'")
                sql(ref, "delete from teachers where "
                         f"owner_user_id = '{ce_owner_uid}'")
                sql(ref, "delete from auth.users where "
                         f"id in ('{ce_admin_uid}', '{ce_owner_uid}')")
    finally:
        # ---------- cleanup ----------
        ids = [u for u in (other_uid, asst_uid, self_uid) if u]
        if ids:
            in_list = ",".join(f"'{u}'" for u in ids)
            sql(ref, f"delete from teacher_members where user_id in ({in_list})")
            sql(ref, f"delete from teachers where owner_user_id in ({in_list})")
            sql(ref, f"delete from auth.users where id in ({in_list})")
        base1 = baseline(ref)
        print(f"cleanup baseline: {base1}")
        check("baseline restored after cleanup", base1 == base0,
              f"{base0} -> {base1}")

    print(f"\nauthz tests: {CHECKS - len(FAILURES)}/{CHECKS} passed")
    if FAILURES:
        print("FAILED:", ", ".join(FAILURES))
        sys.exit(1)


if __name__ == "__main__":
    main()
