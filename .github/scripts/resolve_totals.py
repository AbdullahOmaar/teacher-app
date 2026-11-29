#!/usr/bin/env python3
"""Resolve / verify the §6.23 totals table in docs/REFERENCE-TESTING.md
as a strict union of three clean versions.

  resolve --base B --main M --branch R --file F
      Repair the conflicted REFERENCE-TESTING.md (F) using the three clean
      versions (fork-point B, origin/main M, old-head branch R): every
      conflict block covering §6.23 rows is replaced with the strict-union
      rows; the result is verified by row-sum before writing.
  verify --base B --main M --branch R --file F
      Check F's §6.23 rows equal the strict union and its totals row equals
      the row-sum. No writes.

Union rule (per section §6.N): new = main + (branch - base), per column
(files, named, runs). Totals row = sum of the section rows.

Anything unrecognised (unknown conflict block, inconsistent input table,
row-sum mismatch) fails loudly — never guess.
"""
import argparse
import re
import sys

ROW_RE = re.compile(
    r"\|\s*وحدات[^|]*\(§(6\.\d+)\)\s*\|\s*(\d+)[^|]*\|\s*(\d+)"
    r"(?:\s*مسمّاة\s*\+\s*(\d+)\s*صف it\.each\s*=\s*(\d+)\s*تشغيلاً)?"
)
TOTALS_RE = re.compile(
    r"\|\s*\*\*مجموع الوحدات\*\*\s*\|\s*\*\*(\d+)[^|]*\*\*\s*\|\s*\*\*(\d+)\s*مسمّاة\s*/\s*(\d+)\s*تشغيلاً\*\*"
)
BLOCK_RE = re.compile(
    r"^<<<<<<<[^\n]*\n(.*?)^=======\n(.*?)^>>>>>>>[^\n]*\n",
    re.M | re.S,
)


def parse_section(text, label):
    """Return ({sec: (files, named, runs)}, totals) for the §6.23 table."""
    if "### 6.23" not in text:
        raise SystemExit(f"{label}: §6.23 header not found")
    sec = text.split("### 6.23", 1)[1]
    sec = sec.split("\n### ", 1)[0]
    rows, totals = {}, None
    for line in sec.splitlines():
        m = ROW_RE.match(line)
        if m:
            files, named = int(m.group(2)), int(m.group(3))
            runs = int(m.group(5)) if m.group(5) else named
            rows[m.group(1)] = (files, named, runs)
        m2 = TOTALS_RE.match(line)
        if m2:
            totals = tuple(int(g) for g in m2.groups())
    if not rows:
        raise SystemExit(f"{label}: no §6.23 section rows parsed")
    if totals is None:
        raise SystemExit(f"{label}: no §6.23 totals row parsed")
    s = tuple(sum(v[i] for v in rows.values()) for i in range(3))
    if s != totals:
        raise SystemExit(f"{label}: row-sum {s} != totals row {totals} (input inconsistent)")
    return rows, totals


def parse_lines(text, label):
    """Return {sec: row line} and the totals row line from a clean version."""
    if "### 6.23" not in text:
        raise SystemExit(f"{label}: §6.23 header not found")
    sec = text.split("### 6.23", 1)[1].split("\n### ", 1)[0]
    lines, totals_line = {}, None
    for line in sec.splitlines():
        m = ROW_RE.match(line)
        if m:
            lines[m.group(1)] = line
        if TOTALS_RE.match(line):
            totals_line = line
    return lines, totals_line


def union_rows(base, main, branch):
    secs = sorted(set(base) | set(main) | set(branch), key=lambda s: float(s))
    out = {}
    for sec in secs:
        b = base.get(sec, (0, 0, 0))
        m = main.get(sec, (0, 0, 0))
        r = branch.get(sec, (0, 0, 0))
        out[sec] = tuple(m[i] + (r[i] - b[i]) for i in range(3))
    totals = tuple(sum(v[i] for v in out.values()) for i in range(3))
    return out, totals


def sub_row(line, files, named, runs):
    parts = line.split("|")
    if len(parts) < 4:
        raise SystemExit(f"cannot substitute numbers in row: {line!r}")
    parts[2] = f" {files} "
    if runs == named:
        parts[3] = f" {named} "
    else:
        parts[3] = f" {named} مسمّاة + {runs - named} صف it.each = {runs} تشغيلاً "
    return "|".join(parts)


def sub_totals(line, files, named, runs):
    parts = line.split("|")
    if len(parts) < 4:
        raise SystemExit(f"cannot substitute numbers in totals row: {line!r}")
    parts[2] = f" **{files} ملفاً** "
    parts[3] = f" **{named} مسمّاة / {runs} تشغيلاً** "
    return "|".join(parts)


def load(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def compute(args):
    base_rows, _ = parse_section(load(args.base), "base")
    main_rows, _ = parse_section(load(args.main), "main")
    branch_rows, _ = parse_section(load(args.branch), "branch")
    return union_rows(base_rows, main_rows, branch_rows)


def do_resolve(args):
    union, totals = compute(args)
    main_lines, main_totals_line = parse_lines(load(args.main), "main")
    branch_lines, branch_totals_line = parse_lines(load(args.branch), "branch")
    text = load(args.file)
    if "<<<<<<<" not in text:
        raise SystemExit("no conflict markers in file — nothing to resolve")

    def replacement(block_text):
        secs = sorted(
            {m.group(1) for m in ROW_RE.finditer(block_text)},
            key=lambda s: float(s),
        )
        has_totals = "مجموع الوحدات" in block_text
        if not secs and not has_totals:
            raise SystemExit(f"conflict block covers no §6.23 row:\n{block_text}")
        lines = []
        for sec in secs:
            template = main_lines.get(sec) or branch_lines.get(sec)
            if template is None:
                raise SystemExit(f"no template row for §{sec}")
            f, n, r = union[sec]
            lines.append(sub_row(template, f, n, r))
        if has_totals:
            template = main_totals_line or branch_totals_line
            if template is None:
                raise SystemExit("no template totals row")
            lines.append(sub_totals(template, *totals))
        return "\n".join(lines) + "\n"

    def repl(m):
        return replacement(m.group(1) + m.group(2))

    new_text, n = BLOCK_RE.subn(repl, text)
    if n == 0:
        raise SystemExit("no conflict block matched")
    if "<<<<<<<" in new_text or ">>>>>>>" in new_text or "=======" in new_text:
        raise SystemExit("conflict markers remain after repair")
    # Verify the repaired file against the computed union.
    rows, tot = parse_section(new_text, "repaired")
    if rows != union:
        raise SystemExit(f"repaired rows {rows} != union {union}")
    if tot != totals:
        raise SystemExit(f"repaired totals {tot} != union totals {totals}")
    with open(args.file, "w", encoding="utf-8") as f:
        f.write(new_text)
    print(f"OK: §6.23 resolved to {totals[0]}/{totals[1]}/{totals[2]}, row-sum verified, no markers left.")


def do_verify(args):
    union, totals = compute(args)
    rows, tot = parse_section(load(args.file), "file")
    if rows != union:
        bad = {s: (rows.get(s), union[s]) for s in union if rows.get(s) != union[s]}
        raise SystemExit(f"file rows != union: {bad}")
    if tot != totals:
        raise SystemExit(f"file totals {tot} != union totals {totals}")
    print(f"OK: §6.23 = {totals[0]}/{totals[1]}/{totals[2]}, row-sum verified.")


def main():
    p = argparse.ArgumentParser()
    p.add_argument("mode", choices=["resolve", "verify"])
    p.add_argument("--base", required=True)
    p.add_argument("--main", required=True)
    p.add_argument("--branch", required=True)
    p.add_argument("--file", required=True)
    args = p.parse_args()
    if args.mode == "resolve":
        do_resolve(args)
    else:
        do_verify(args)


if __name__ == "__main__":
    main()
