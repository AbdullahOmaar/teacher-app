#!/usr/bin/env python3
"""نسخة «مستر» البرودكشن اليومية — مشغّل GitHub Actions.

يستدعي سكربت التصدير المتحقَّق منه (`scripts/backup/backup.py`) بلا أي تعديل
عليه، ثم:
  1) يتحقق من بصمة الأرشيف مقابل ملف `.sha256` الذي كتبه السكربت.
  2) يرفع `BACKUP.tar.gz` إلى درايف مستر ودرايف الشركة (فولدر «Mister Backups»).
  3) يسجّل صف في `public.backup_runs` (source='github').
  4) يبعت **إشعار** على إيميل الشركة — من غير مرفق.

**التصميم (قرار المالك 2026-12-13):** درايف الحسابين هو المخزن الرسمي.
الإيميل إشعار بس (اسم الملف، الحجم، البصمة، لينك الفولدر) — فمفيش حد
أقصى للمرفقات، والإيميل مش بيبقى مخزن. مسار Supabase (`backup-run`)
بيبعت إشعار مستر، والوركفلو ده بيبعت إشعار الشركة.

الإرسال عبر **Gmail API** بصلاحية `gmail.send` بس — مفيش مزوّد خارجي،
ولا SMTP، ولا App Password، ولا صلاحية قراءة الصندوق.

كل الأسرار تأتي من GitHub Secrets — لا مفتاح في الكود ولا في اللوج:
  SUPABASE_ACCESS_TOKEN   توكن إدارة Supabase (قراءة + كتابة صف التشغيل)
  GDRIVE_CLIENT_ID        OAuth client (نوع Desktop) لمشروع جوجل
  GDRIVE_CLIENT_SECRET
  GDRIVE_REFRESH_MISTER   refresh token لحساب mister.teachers.app@gmail.com
  GDRIVE_REFRESH_COMPANY  refresh token لحساب 3aautomation.co@gmail.com
  MAIL_TO_COMPANY         مستلم إشعار الشركة (بيتبعت بـGmail API بنفس توكن درايف)

أي خطوة تفشل تُفشل التشغيل كله (exit غير صفري) — لا نجاح جزئي صامت.
"""
from __future__ import annotations

import glob
import hashlib
import json
import os
import subprocess
import sys
import tempfile
from datetime import datetime
from zoneinfo import ZoneInfo
import urllib.error
import urllib.request

SCOPES = [
    "https://www.googleapis.com/auth/drive.file",
    "https://www.googleapis.com/auth/gmail.send",
]
FOLDER_NAME = "Mister Backups"
PROJECT = "mister-production"
REF = "cxnbhixbcpjlqjejalhb"
API = f"https://api.supabase.com/v1/projects/{REF}/database/query"


def local_stamp() -> str:
    """طابع التوقيت المحلي (Africa/Cairo) — للاسم والإشعار بس.

    مجلد التصدير نفسه بيفضل UTC (backup.py)، والاسم اللي بيوصل بودي لازم
    يبقى بتوقيته. فحص الـ26 ساعة بيقرا من `backup_runs.finished_at` مش من
    الاسم، فالتغيير ده مابيمسّهوش.
    """
    return datetime.now(ZoneInfo("Africa/Cairo")).strftime("%Y-%m-%dT%H%M")


def env(name: str) -> str:
    value = os.environ.get(name, "").strip()
    if not value:
        raise SystemExit(f"missing secret: {name}")
    return value


def sql(query: str):
    """نفس مسار التصدير: Management API — بلا باسورد قاعدة في أي مكان."""
    req = urllib.request.Request(
        API,
        data=json.dumps({"query": query}).encode(),
        headers={
            "Authorization": "Bearer " + env("SUPABASE_ACCESS_TOKEN"),
            "Content-Type": "application/json",
        },
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.loads(r.read().decode())


def q(value: str) -> str:
    """اقتباس نصي لـSQL — كل قيمة هنا من عندنا (بصمة/آي دي/خطأ)، مش من مستخدم."""
    return "'" + value.replace("'", "''") + "'"


def record(**fields) -> None:
    """صف في backup_runs. لو المهاجرة 0154 لسه مش مطبقة: تحذير صريح وبس.

    (مش بنفشل النسخة عشان سجل مش موجود — النسخة على درايف هي الأصل. لكن
    السطر بيتطبع كل مرة عشان محدش يفتكر السجل شغال وهو لأ.)
    """
    cols = ", ".join(fields)
    # كل القيم جاهزة كـSQL literal من q() أو أرقام/now() — مش من أي مدخل خارجي.
    vals = ", ".join(fields.values())
    try:
        sql(f"insert into public.backup_runs ({cols}) values ({vals})")
        print("backup_runs: row written")
    except urllib.error.HTTPError as exc:
        body = exc.read().decode()[:300]
        if "42P01" in body or "does not exist" in body:
            print("backup_runs: SKIPPED — migration 0154 not applied yet", file=sys.stderr)
        else:
            print(f"backup_runs: FAILED to record — {exc.code}: {body}", file=sys.stderr)


def run_export() -> str:
    """يشغّل سكربت التصدير ويرجّع مسار BACKUP.tar.gz."""
    token = env("SUPABASE_ACCESS_TOKEN")
    outdir = "backup-out"
    fd, tokpath = tempfile.mkstemp(prefix="sb-", suffix=".token")
    try:
        with os.fdopen(fd, "w") as fh:
            fh.write(token)
        os.chmod(tokpath, 0o600)
        subprocess.run(
            [sys.executable, "scripts/backup/backup.py", tokpath, ".", outdir],
            check=True,
        )
    finally:
        if os.path.exists(tokpath):
            os.unlink(tokpath)

    stamps = sorted(p for p in glob.glob(os.path.join(outdir, "*")) if os.path.isdir(p))
    if not stamps:
        raise SystemExit("export produced no stamp directory")
    tgz = os.path.join(stamps[-1], "BACKUP.tar.gz")
    if not os.path.exists(tgz):
        raise SystemExit(f"missing archive: {tgz}")

    sha_file = tgz + ".sha256"
    if not os.path.exists(sha_file):
        # لا نجاح بلا تحقق: أرشيف بلا بصمة = نسخة غير مؤكدة، وتفشل النسخة.
        raise SystemExit(f"missing sha256 sidecar: {sha_file}")
    expected = open(sha_file, encoding="utf8").read().split()[0].strip()
    actual = hashlib.sha256(open(tgz, "rb").read()).hexdigest()
    if expected != actual:
        raise SystemExit(f"sha256 mismatch: expected {expected}, got {actual}")
    print(f"sha256 ok: {actual}")

    # المانيفست هو عقد النسخة: عدّادات مطابقة + فحص أسرار بلا إصابات.
    manifest_path = os.path.join(os.path.dirname(tgz), "manifest.json")
    if not os.path.exists(manifest_path):
        raise SystemExit(f"missing manifest: {manifest_path}")
    manifest = json.load(open(manifest_path, encoding="utf8"))
    if not manifest.get("db_counts_match"):
        raise SystemExit(f"manifest: db_counts_match is false — {manifest.get('count_mismatches')}")
    scan = manifest.get("secret_scan") or {}
    # السكربت يكتب hit_count (عدد) وhits (قاموس/قائمة الإصابات). نقرأ الاثنين.
    hit_count = scan.get("hit_count")
    if hit_count is None:
        hits = scan.get("hits")
        hit_count = len(hits) if isinstance(hits, (dict, list)) else hits
    if int(hit_count or 0) != 0:
        raise SystemExit(f"manifest: secret scan found {hit_count} hit(s) (expected 0)")
    tables = manifest.get("table_count")
    rows = manifest.get("total_rows")
    if not tables or int(tables) < 90:
        raise SystemExit(f"manifest: table_count = {tables!r} (expected >= 90)")
    print(f"manifest ok: tables={tables} rows={rows} secret_hits=0")
    return tgz


def creds_for(refresh_token: str):
    from google.oauth2.credentials import Credentials

    return Credentials(
        token=None,
        refresh_token=refresh_token,
        client_id=env("GDRIVE_CLIENT_ID"),
        client_secret=env("GDRIVE_CLIENT_SECRET"),
        token_uri="https://oauth2.googleapis.com/token",
        scopes=SCOPES,
    )


def drive_service(creds):
    from googleapiclient.discovery import build

    return build("drive", "v3", credentials=creds, cache_discovery=False)


def ensure_folder(service) -> str:
    q = (
        "mimeType='application/vnd.google-apps.folder' "
        f"and name='{FOLDER_NAME}' and trashed=false"
    )
    found = service.files().list(q=q, spaces="drive", fields="files(id,name)").execute()
    files = found.get("files", [])
    if files:
        return files[0]["id"]
    created = (
        service.files()
        .create(body={"name": FOLDER_NAME, "mimeType": "application/vnd.google-apps.folder"},
                fields="id")
        .execute()
    )
    return created["id"]


def upload(service, folder_id: str, local_path: str, name: str) -> str:
    from googleapiclient.http import MediaFileUpload

    media = MediaFileUpload(local_path, mimetype="application/gzip", resumable=False)
    created = (
        service.files()
        .create(body={"name": name, "parents": [folder_id]}, media_body=media, fields="id,size,name")
        .execute()
    )
    print(f"drive upload ok: {created.get('name')} id={created.get('id')} size={created.get('size')}")
    return created["id"]


def notice_html(tgz: str, manifest: dict, digest: str, folder_id: str, file_id: str) -> str:
    folder_url = f"https://drive.google.com/drive/folders/{folder_id}"
    file_url = f"https://drive.google.com/file/d/{file_id}/view"
    return (
        '<div dir="rtl"><p>نسخة مستر البرودكشن اتعملت وترفعت على درايف (المصدر: GitHub Actions).</p><ul>'
        f"<li>الملف: {os.path.basename(tgz)}</li>"
        f"<li>الحجم: {os.path.getsize(tgz)} بايت</li>"
        f"<li>الجداول: {manifest.get('table_count')} · الصفوف: {manifest.get('total_rows')}</li>"
        f"<li>بصمة sha256: {digest}</li>"
        "<li>فحص الأسرار: hits=0</li>"
        f'<li>الفولدر: <a href="{folder_url}">Mister Backups</a></li>'
        f'<li>الملف: <a href="{file_url}">{os.path.basename(tgz)}</a></li>'
        "</ul><p>النسخة دي ملف متحقق من اكتماله؛ الاسترجاع الفعلي لسه غير متجرب.</p></div>"
    )


def gmail_send(creds, sender: str, recipient: str, subject: str, html: str) -> None:
    """إشعار عبر Gmail API بصلاحية gmail.send بس — مفيش قراءة صندوق.

    مفيش مزوّد خارجي ولا App Password: نفس توكن الحساب اللي بيرفع على درايف.
    """
    from email.mime.text import MIMEText
    from google.auth.transport.requests import Request

    creds.refresh(Request())
    msg = MIMEText(html, "html", "utf-8")
    msg["To"] = recipient
    msg["From"] = sender
    msg["Subject"] = subject
    raw = base64.urlsafe_b64encode(msg.as_bytes()).decode()
    req = urllib.request.Request(
        "https://gmail.googleapis.com/gmail/v1/users/me/messages/send",
        data=json.dumps({"raw": raw}).encode(),
        headers={"Authorization": "Bearer " + creds.token, "Content-Type": "application/json"},
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            sent = json.loads(r.read().decode())
    except urllib.error.HTTPError as exc:
        raise SystemExit(f"gmail send {exc.code}: {exc.read().decode()[:200]}")
    print(f"notice ok: {recipient} id={sent.get('id')}")


def main() -> None:
    tgz = run_export()
    stamp = local_stamp()
    # اسم الملف بيفرّق بين المصدرين: <project>-<source>-<STAMP>.tar.gz
    name = f"{PROJECT}-github-{stamp}.tar.gz"
    digest = hashlib.sha256(open(tgz, "rb").read()).hexdigest()
    size = os.path.getsize(tgz)

    mister_creds = creds_for(env("GDRIVE_REFRESH_MISTER"))
    mister = drive_service(mister_creds)
    mister_folder = ensure_folder(mister)
    mister_id = upload(mister, mister_folder, tgz, name)

    company_creds = creds_for(env("GDRIVE_REFRESH_COMPANY"))
    company = drive_service(company_creds)
    company_folder = ensure_folder(company)
    company_id = upload(company, company_folder, tgz, name)

    manifest = json.load(open(os.path.join(os.path.dirname(tgz), "manifest.json"), encoding="utf8"))
    # إشعار الشركة بس — إشعار مستر مسؤولية مسار Supabase (backup-run)
    gmail_send(
        company_creds,
        env("MAIL_TO_COMPANY"),
        env("MAIL_TO_COMPANY"),
        f"نسخة مستر — {stamp} (GitHub)",
        notice_html(tgz, manifest, digest, company_folder, company_id),
    )

    record(
        source=q("github"),
        finished_at="now()",
        status=q("success"),
        archive_sha256=q(digest),
        archive_bytes=str(size),
        drive_mister_id=q(mister_id),
        drive_company_id=q(company_id),
        mail_company_ok="true",
        mail_mister_ok="false",
    )
    print("done")


if __name__ == "__main__":
    try:
        main()
    except SystemExit:
        raise
    except Exception as exc:  # noqa: BLE001 — أي فشل = تشغيل فاشل، بلا تفاصيل أسرار
        msg = f"{type(exc).__name__}: {str(exc)[:300]}"
        print(f"FAILED: {msg}", file=sys.stderr)
        try:
            record(
                source=q("github"),
                finished_at="now()",
                status=q("failed"),
                error=q(msg),
            )
        except Exception:  # noqa: BLE001 — السجل مايغطّيش الفشل الأصلي
            print("backup_runs: could not record the failure", file=sys.stderr)
        sys.exit(1)
