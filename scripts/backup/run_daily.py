#!/usr/bin/env python3
# ============================================================================
# نسخة «مستر» البرودكشن اليومية — مشغّل GitHub Actions
#
# نفس تسلسل دالة `backup-run` المنشورة (مسار pg_cron) بالحرف:
#   تصدير (scripts/backup/backup.py) → مانيفست + sha256 → فحص أسرار hits=0
#   → أرشيف .tar.gz → رفع على درايف الحسابين → تسجيل في backup_runs
#   → إشعار الشركة عبر Gmail API.
#
# الفروق الوحيدة عن دالة pg_cron (وهي مقصودة وموثقة في الوركفلو):
#   • اسم الملف فيه `-github-` بدل `-pg_cron-` (والمصدر في السجل `github`).
#   • الإشعار بيتبعت للشركة بس (MAIL_TO_COMPANY) — إشعار مستر مسؤولية pg_cron.
#   • التصدير نفسه بيتم بـ scripts/backup/backup.py (بيضيف ملفات المهاجرات
#     وكوميت الريبو، وده اللي دالة pg_cron مش بتعمله).
#
# أي خطوة تفشل = خروج بخطأ غير صفري + صف فشل في backup_runs. مفيش سر
# بيتطبع في أي log.
# ============================================================================
import base64
import hashlib
import json
import os
import subprocess
import sys
import shutil
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timezone

REF = "cxnbhixbcpjlqjejalhb"
PROJECT = "mister-production"
FOLDER_NAME = "Mister Backups"
SQL_API = f"https://api.supabase.com/v1/projects/{REF}/database/query"
TOKEN_URL = "https://oauth2.googleapis.com/token"


def env(key: str) -> str:
    value = os.environ.get(key, "").strip()
    if not value:
        raise RuntimeError(f"missing env {key}")
    return value


def now_iso() -> str:
    return datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")


def stamp() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def sql_lit(value):
    if value is None:
        return "null"
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, (int, float)):
        return str(value)
    return "'" + str(value).replace("'", "''") + "'"


def query(sql: str):
    body = json.dumps({"query": sql}).encode()
    req = urllib.request.Request(
        SQL_API,
        data=body,
        headers={
            "Authorization": f"Bearer {env('SUPABASE_ACCESS_TOKEN')}",
            "Content-Type": "application/json",
        },
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=180) as res:
        raw = res.read().decode() or "[]"
    return json.loads(raw)


def record(**fields):
    """إدراج/تحديث صف في backup_runs. الإدراج بيرجع id الصف."""
    if "id" in fields:
        row_id = fields.pop("id")
        sets = ", ".join(f"{k} = {sql_lit(v)}" for k, v in fields.items())
        query(f"update public.backup_runs set {sets} where id = {sql_lit(row_id)}")
        return row_id
    cols = ", ".join(fields.keys())
    vals = ", ".join(sql_lit(v) for v in fields.values())
    rows = query(
        f"insert into public.backup_runs ({cols}) values ({vals}) returning id"
    )
    return rows[0]["id"]


def post_json(url: str, payload: dict, headers: dict | None = None):
    data = urllib.parse.urlencode(payload).encode() if url == TOKEN_URL else json.dumps(payload).encode()
    req = urllib.request.Request(
        url,
        data=data,
        headers={"Content-Type": "application/x-www-form-urlencoded" if url == TOKEN_URL else "application/json", **(headers or {})},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=120) as res:
        return json.loads(res.read().decode())


def access_token(refresh_token: str) -> str:
    payload = {
        "client_id": env("GDRIVE_CLIENT_ID"),
        "client_secret": env("GDRIVE_CLIENT_SECRET"),
        "refresh_token": refresh_token,
        "grant_type": "refresh_token",
    }
    out = post_json(TOKEN_URL, payload)
    token = out.get("access_token")
    if not token:
        raise RuntimeError(f"google token exchange failed: {json.dumps(out)[:200]}")
    return token


def ensure_folder(token: str) -> str:
    q = urllib.parse.quote(
        f"mimeType='application/vnd.google-apps.folder' and name='{FOLDER_NAME}' and trashed=false"
    )
    url = (
        "https://www.googleapis.com/drive/v3/files"
        f"?q={q}&fields=files(id,name)&spaces=drive&pageSize=10"
    )
    req = urllib.request.Request(url, headers={"Authorization": f"Bearer {token}"})
    with urllib.request.urlopen(req, timeout=60) as res:
        listing = json.loads(res.read().decode())
    files = listing.get("files") or []
    if files:
        return files[0]["id"]
    created = post_json(
        "https://www.googleapis.com/drive/v3/files?fields=id",
        {"name": FOLDER_NAME, "mimeType": "application/vnd.google-apps.folder"},
        {"Authorization": f"Bearer {token}"},
    )
    folder_id = created.get("id")
    if not folder_id:
        raise RuntimeError("drive folder create failed")
    return folder_id


def upload(token: str, folder_id: str, name: str, payload: bytes) -> str:
    boundary = "----mister-backup-" + base64.urlsafe_b64encode(os.urandom(12)).decode()
    meta = json.dumps({"name": name, "parents": [folder_id]}).encode()
    body = b"".join(
        [
            f"--{boundary}\r\n".encode(),
            b"Content-Type: application/json; charset=UTF-8\r\n\r\n",
            meta,
            b"\r\n",
            f"--{boundary}\r\n".encode(),
            b"Content-Type: application/gzip\r\n\r\n",
            payload,
            b"\r\n",
            f"--{boundary}--\r\n".encode(),
        ]
    )
    req = urllib.request.Request(
        "https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart&fields=id",
        data=body,
        headers={
            "Authorization": f"Bearer {token}",
            "Content-Type": f"multipart/related; boundary={boundary}",
        },
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=600) as res:
        out = json.loads(res.read().decode())
    file_id = out.get("id")
    if not file_id:
        raise RuntimeError("drive upload returned no id")
    return file_id


def gmail_send(token: str, sender: str, to: str, subject: str, html: str) -> str:
    encoded_subject = base64.urlsafe_b64encode(subject.encode()).decode()
    message = "\r\n".join(
        [
            f"From: {sender}",
            f"To: {to}",
            f"Subject: =?UTF-8?B?{encoded_subject}?=",
            "MIME-Version: 1.0",
            'Content-Type: text/html; charset="UTF-8"',
            "",
            html,
        ]
    )
    raw = base64.urlsafe_b64encode(message.encode()).decode()
    out = post_json(
        "https://gmail.googleapis.com/gmail/v1/users/me/messages/send",
        {"raw": raw},
        {"Authorization": f"Bearer {token}"},
    )
    return out.get("id", "")


def sha256_file(path: str) -> str:
    digest = hashlib.sha256()
    with open(path, "rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def run_export(workdir: str) -> str:
    """يشغّل backup.py (بلا أي تعديل عليه) ويرجع مسار الأرشيف."""
    token_path = os.path.join(workdir, ".backup_token")
    with open(token_path, "w", encoding="utf-8") as handle:
        handle.write(env("SUPABASE_ACCESS_TOKEN"))
    os.chmod(token_path, 0o600)
    outdir = os.path.join(workdir, "backup-out")
    repo = os.environ.get("GITHUB_WORKSPACE") or os.getcwd()
    script = os.path.join(repo, "scripts", "backup", "backup.py")
    if not os.path.exists(script):
        raise RuntimeError(f"export script not found: {script}")
    try:
        subprocess.run(
            [sys.executable, script, token_path, repo, outdir],
            check=True,
        )
    finally:
        try:
            os.remove(token_path)
        except OSError:
            pass
    candidates = []
    for root, _dirs, files in os.walk(outdir):
        if "BACKUP.tar.gz" in files:
            candidates.append(os.path.join(root, "BACKUP.tar.gz"))
    if not candidates:
        raise RuntimeError("export produced no BACKUP.tar.gz")
    return max(candidates, key=os.path.getmtime)


def keep_copy(archive_path: str, name: str) -> str | None:
    """نسخة ثانوية في مكان دائم لو BACKUP_KEEP_DIR متظبط (مساحة عمل الـrunner).

    الأرشيف بيتعمل جوه tempfile.TemporaryDirectory فبيتمسح مع خروج السكريبت،
    وده اللي خلّى خطوة upload-artifact في الوركفلو تلاقي «No files were found»
    من أول يوم. الدالة دي بتنسخ الأرشيف + بصمته لمجلد دائم قبل أي رفع.
    """
    keep_dir = os.environ.get("BACKUP_KEEP_DIR", "").strip()
    if not keep_dir:
        return None
    target_dir = os.path.join(keep_dir, stamp())
    os.makedirs(target_dir, exist_ok=True)
    target = os.path.join(target_dir, "BACKUP.tar.gz")
    shutil.copyfile(archive_path, target)
    sha_src = archive_path + ".sha256"
    if os.path.exists(sha_src):
        shutil.copyfile(sha_src, target + ".sha256")
    print(f"kept copy: {target}")
    return target


def main() -> int:
    started = now_iso()
    row_id = record(source="github", started_at=started, status="running")
    try:
        with tempfile.TemporaryDirectory() as workdir:
            archive_path = run_export(workdir)
            digest = sha256_file(archive_path)
            sha_path = archive_path + ".sha256"
            if not os.path.exists(sha_path):
                raise RuntimeError("export wrote no BACKUP.tar.gz.sha256")
            with open(sha_path, encoding="utf-8") as handle:
                expected = handle.read().strip().split()[0]
            if expected != digest:
                raise RuntimeError("archive sha256 mismatch with export manifest")

            with open(archive_path, "rb") as handle:
                archive = handle.read()
            name = f"{PROJECT}-github-{stamp()}.tar.gz"
            keep_copy(archive_path, name)

            mister_token = access_token(env("GDRIVE_REFRESH_MISTER"))
            mister_folder = ensure_folder(mister_token)
            mister_id = upload(mister_token, mister_folder, name, archive)

            company_token = access_token(env("GDRIVE_REFRESH_COMPANY"))
            company_folder = ensure_folder(company_token)
            company_id = upload(company_token, company_folder, name, archive)

            mail_company = False
            mail_note = ""
            try:
                html = (
                    '<div dir="rtl"><p>نسخة مستر البرودكشن اتعملت وترفعت على درايف (المصدر: github).</p>'
                    f"<ul><li>الملف: {name}</li>"
                    f"<li>الحجم: {len(archive)} بايت</li>"
                    f"<li>sha256: {digest}</li>"
                    f'<li><a href="https://drive.google.com/file/d/{mister_id}/view">ملف حساب مستر</a></li>'
                    f'<li><a href="https://drive.google.com/file/d/{company_id}/view">ملف حساب الشركة</a></li></ul></div>'
                )
                gmail_send(
                    mister_token,
                    env("MAIL_TO_COMPANY"),
                    env("MAIL_TO_COMPANY"),
                    f"نسخة مستر — {started[:10]} (github)",
                    html,
                )
                mail_company = True
            except Exception as exc:  # الإشعار مش شرط لنجاح النسخة
                mail_note = str(exc)[:200]
                print(f"company notice failed: {mail_note}", file=sys.stderr)

            record(
                id=row_id,
                status="success",
                finished_at=now_iso(),
                archive_sha256=digest,
                archive_bytes=len(archive),
                drive_mister_id=mister_id,
                drive_company_id=company_id,
                mail_company_ok=mail_company,
            )
            print(
                json.dumps(
                    {
                        "status": "success",
                        "file": name,
                        "bytes": len(archive),
                        "sha256": digest,
                        "drive": {"mister": mister_id, "company": company_id},
                        "mail_company": mail_company,
                    },
                    ensure_ascii=False,
                )
            )
            return 0
    except Exception as exc:
        message = f"{type(exc).__name__}: {str(exc)[:400]}"
        print(f"backup failed: {message}", file=sys.stderr)
        try:
            record(id=row_id, status="failed", finished_at=now_iso(), error=message)
        except Exception as record_exc:
            print(f"could not record failure: {record_exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
