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
import shutil
import subprocess
import sys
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
        rows = query(f"update public.backup_runs set {sets} where id = {sql_lit(row_id)} returning id")
        if not rows:
            raise RuntimeError(f"backup_runs row not found for update: {row_id}")
        return rows[0]["id"]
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


def verify_drive_file(token: str, file_id: str, expected_size: int) -> dict:
    """Confirm that Drive serves the uploaded object with the expected size."""
    params = urllib.parse.urlencode({"fields": "id,name,size,trashed", "supportsAllDrives": "true"})
    url = f"https://www.googleapis.com/drive/v3/files/{urllib.parse.quote(file_id, safe='')}?{params}"
    req = urllib.request.Request(url, headers={"Authorization": f"Bearer {token}"})
    with urllib.request.urlopen(req, timeout=60) as res:
        metadata = json.loads(res.read().decode())
    if metadata.get("id") != file_id or metadata.get("trashed"):
        raise RuntimeError("Drive verification failed: file missing or trashed")
    try:
        actual_size = int(metadata["size"])
    except (KeyError, TypeError, ValueError):
        raise RuntimeError("Drive verification failed: size missing")
    if actual_size != expected_size:
        raise RuntimeError(f"Drive verification failed: size mismatch ({actual_size} != {expected_size})")
    return {"id": file_id, "name": metadata.get("name", ""), "bytes": actual_size}


def write_result(result: dict) -> None:
    """Persist machine-readable results and GitHub Actions outputs."""
    path = os.environ.get("BACKUP_RESULT_JSON", "backup-result.json")
    with open(path, "w", encoding="utf-8") as handle:
        handle.write(json.dumps(result, ensure_ascii=False, sort_keys=True) + "\n")
    output_path = os.environ.get("GITHUB_OUTPUT")
    if output_path:
        with open(output_path, "a", encoding="utf-8") as handle:
            for key in ("status", "export_ok", "drive_verified_count", "backup_run_recorded", "backup_run_id", "file", "bytes", "sha256", "drive_mister_id", "drive_company_id", "error"):
                value = result.get(key, "")
                if isinstance(value, (dict, list)):
                    value = json.dumps(value, ensure_ascii=False, sort_keys=True)
                value = str(value).replace("\r", " ").replace("\n", " ")
                if isinstance(result.get(key), bool):
                    value = value.lower()
                handle.write(f"{key}={value}\n")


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


def run_export(outdir: str) -> str:
    """Run backup.py and return its archive path; keep the token outside the repo."""
    repo = os.environ.get("GITHUB_WORKSPACE") or os.getcwd()
    script = os.path.join(repo, "scripts", "backup", "backup.py")
    if not os.path.exists(script):
        raise RuntimeError(f"export script not found: {script}")
    with tempfile.TemporaryDirectory(prefix="mister-backup-token-") as token_dir:
        token_path = os.path.join(token_dir, ".backup_token")
        with open(token_path, "w", encoding="utf-8") as handle:
            handle.write(env("SUPABASE_ACCESS_TOKEN"))
        os.chmod(token_path, 0o600)
        subprocess.run([sys.executable, script, token_path, repo, outdir], check=True)
    candidates = []
    for root, _dirs, files in os.walk(outdir):
        if "BACKUP.tar.gz" in files:
            candidates.append(os.path.join(root, "BACKUP.tar.gz"))
    if not candidates:
        raise RuntimeError("export produced no BACKUP.tar.gz")
    return max(candidates, key=os.path.getmtime)


def main() -> int:
    started = now_iso()
    result = {
        "status": "failed", "export_ok": False, "drive_verified_count": 0,
        "backup_run_recorded": False, "drive": {},
    }
    row_id = None
    exit_code = 1
    try:
        row_id = record(source="github", started_at=started, status="running")
        result["backup_run_id"] = row_id
        workspace = os.environ.get("GITHUB_WORKSPACE") or os.getcwd()
        outdir = os.path.join(workspace, "backup-out")
        # Remove old output first, so the always-run artifact step cannot publish
        # a stale archive when today's export fails.
        shutil.rmtree(outdir, ignore_errors=True)
        archive_path = run_export(outdir)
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
        archive_bytes = len(archive)
        name = f"{PROJECT}-github-{stamp()}.tar.gz"
        result.update({"export_ok": True, "file": name, "bytes": archive_bytes, "sha256": digest})

        drive_tokens = {}
        for drive_name, refresh_var in (("mister", "GDRIVE_REFRESH_MISTER"), ("company", "GDRIVE_REFRESH_COMPANY")):
            try:
                token = access_token(env(refresh_var))
                folder_id = ensure_folder(token)
                file_id = upload(token, folder_id, name, archive)
                verified = verify_drive_file(token, file_id, archive_bytes)
                result["drive"][drive_name] = {**verified, "verified": True}
                result["drive_verified_count"] += 1
                drive_tokens[drive_name] = token
                print(f"Drive {drive_name}: upload and size verification succeeded ({archive_bytes} bytes)")
            except Exception as drive_exc:
                message = f"{type(drive_exc).__name__}: {str(drive_exc)[:300]}"
                result["drive"][drive_name] = {"verified": False, "error": message}
                print(f"Drive {drive_name}: failed: {message}", file=sys.stderr)

        if result["drive_verified_count"] < 1:
            details = "; ".join(f"{key}: {result['drive'][key].get('error', 'failed')}" for key in ("mister", "company"))
            raise RuntimeError("no verified Drive copies; " + details)

        mail_company = False
        mail_note = ""
        company = result["drive"].get("company")
        mister = result["drive"].get("mister")
        if company and company.get("verified") and mister and mister.get("verified"):
            # A manual validation must not send an unreviewed user-authored email.
            # Scheduled production runs retain the established notification behavior.
            if os.environ.get("GITHUB_EVENT_NAME") == "workflow_dispatch":
                mail_note = "notice skipped for manual workflow validation"
                print(f"company notice skipped: {mail_note}")
            else:
                try:
                    html = (
                        '<div dir="rtl"><p>نسخة مستر البرودكشن اتعملت وترفعت على درايف (المصدر: github).</p>'
                        f"<ul><li>الملف: {name}</li><li>الحجم: {archive_bytes} بايت</li>"
                        f"<li>sha256: {digest}</li>"
                        f'<li><a href="https://drive.google.com/file/d/{(mister or {}).get("id", "")}/view">ملف حساب مستر</a></li>'
                        f'<li><a href="https://drive.google.com/file/d/{company["id"]}/view">ملف حساب الشركة</a></li></ul></div>'
                    )
                    gmail_send(drive_tokens["mister"], env("MAIL_TO_COMPANY"), env("MAIL_TO_COMPANY"), f"نسخة مستر — {started[:10]} (github)", html)
                    mail_company = True
                except Exception as mail_exc:
                    mail_note = str(mail_exc)[:200]
                    print(f"company notice failed: {mail_note}", file=sys.stderr)

        record(
            id=row_id, status="success", finished_at=now_iso(),
            archive_sha256=digest, archive_bytes=archive_bytes,
            drive_mister_id=(mister or {}).get("id"),
            drive_company_id=(company or {}).get("id"),
            mail_company_ok=mail_company,
        )
        result.update({
            "status": "success", "backup_run_recorded": True,
            "drive_mister_id": (mister or {}).get("id", ""),
            "drive_company_id": (company or {}).get("id", ""),
            "mail_company": mail_company, "mail_note": mail_note,
        })
        exit_code = 0
    except Exception as exc:
        message = f"{type(exc).__name__}: {str(exc)[:400]}"
        result["error"] = message
        print(f"backup failed: {message}", file=sys.stderr)
        if row_id is not None:
            try:
                record(id=row_id, status="failed", finished_at=now_iso(), error=message)
                result["backup_run_recorded"] = True
            except Exception as record_exc:
                result["record_error"] = str(record_exc)[:300]
                print(f"could not record failure: {record_exc}", file=sys.stderr)
        result["status"] = "failed"
    finally:
        try:
            write_result(result)
        except Exception as output_exc:
            print(f"could not write backup result outputs: {output_exc}", file=sys.stderr)
            exit_code = 1
    print(json.dumps(result, ensure_ascii=False))
    return exit_code


if __name__ == "__main__":
    sys.exit(main())
