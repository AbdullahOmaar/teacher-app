#!/usr/bin/env python3
"""Resolve / verify the §6.23 totals table in docs/REFERENCE-TESTING.md
as a strict union of three clean versions. (v2.2 — opaque rows preserved;
same-value union; totals-row dedupe.)

  resolve --base B --main M --branch R --file F
      Repair the conflicted REFERENCE-TESTING.md (F) using the three clean
      versions (fork-point B, origin/main M, old-head branch R).
  verify --base B --main M --branch R --file F
      Check F's §6.23 rows equal the strict union. No writes.

Two row classes in the §6.23 table:
  * counted rows — labels starting with "وحدات" (§6.1-§6.12, §6.24):
    parsed into (files, named, runs); union rule per section, per
    component: if the branch and main AGREE on a component, that is the
    SAME change (the branch synced its table to main) — take it once;
    otherwise new = main + (branch - base). Totals row = sum of counted
    rows. (v2.2: v2 added (branch - base) blindly and double-counted a
    synced component — §6.6 79 and §6.12 120/153 on both sides became
    81 and 121/154, totals 903/936 instead of 900/933 — which is what
    broke the #132 rebase run 46277307392.)
  * opaque rows — any other §6.N row (§6.13-§6.18: contracts, rate
    limits, fault injection, live authz, live account deletion, mail
    interception): NOT counted in the totals row; carried verbatim.
    Union rule: the branch's line wins if the branch changed it vs base,
    else main's line if main changed it vs base, else base's line.
    Safety net: the repaired line must contain every «...» named clause
    present in ANY side's line for that section (the §6.16 authz row
    accumulates one clause per migration — losing one is a silent
    regression, which is exactly what v1 did to §6.13-§6.17).

v2.2 also heals a stray duplicate totals row: main (bf899d17) carries a
second, identical totals row mid-table (between §6.17 and §6.18) — a
resolver artifact from the #130 merge. It sits outside any conflict
block, so it keeps main's values while the counted rows move to the
union, and the repaired file then fails its own row-sum check. resolve
now normalizes every totals row in the section to the union totals and
keeps only the first one; parse fails loudly if totals rows in one
section ever disagree.

Anything unrecognised (unknown conflict block, inconsistent input table,
row-sum mismatch, lost clause, conflicting opaque change) fails loudly —
never guess.
"""
import argparse
import re
import sys

ROW_RE = re.compile(
    r"\|\s*وحدات[^|]*\(§(6\.\d+)\)\s*\|\s*(\d+)[^|]*\|\s*(\d+)"
    r"(?:\s*مسمّاة\s*\+\s*(\d+)\s*صف it\.each\s*=\s*(\d+)\s*تشغيلاً)?"
)
OPAQUE_RE = re.compile(r"\|\s*[^|]*\(§(6\.\d+)\)\s*\|")
TOTALS_RE = re.compile(
    r"\|\s*\*\*مجموع الوحدات\*\*\s*\|\s*\*\*(\d+)[^|]*\*\*\s*\|\s*\*\*(\d+)\s*مسمّاة\s*/\s*(\d+)\s*تشغيلاً\*\*"
)
CLAUSE_RE = re.compile(r"«[^»]+»")
BLOCK_RE = re.compile(
    r"^<<<<<<<[^\n]*\n(.*?)^=======\n(.*?)^>>>>>>>[^\n]*\n",
    re.M | re.S,
)


def section_text(text, label):
    if "### 6.23" not in text:
        raise SystemExit(f"{label}: §6.23 header not found")
    sec = text.split("### 6.23", 1)[1]
    return sec.split("\n### ", 1)[0]


def parse_section(text, label):
    """Return (counted {sec: (files, named, runs)}, opaque {sec: line}, totals)."""
    sec = section_text(text, label)
    rows, opaque, totals_seen = {}, {}, []
    for line in sec.splitlines():
        m = ROW_RE.match(line)
        if m:
            files, named = int(m.group(2)), int(m.group(3))
            runs = int(m.group(5)) if m.group(5) else named
            rows[m.group(1)] = (files, named, runs)
            continue
        m2 = OPAQUE_RE.match(line)
        if m2:
            opaque[m2.group(1)] = line
            continue
        m3 = TOTALS_RE.match(line)
        if m3:
            totals_seen.append(tuple(int(g) for g in m3.groups()))
    if not rows:
        raise SystemExit(f"{label}: no §6.23 counted rows parsed")
    if not totals_seen:
        raise SystemExit(f"{label}: no §6.23 totals row parsed")
    if len(set(totals_seen)) > 1:
        raise SystemExit(f"{label}: conflicting totals rows {sorted(set(totals_seen))}")
    totals = totals_seen[-1]
    s = tuple(sum(v[i] for v in rows.values()) for i in range(3))
    if s != totals:
        raise SystemExit(f"{label}: row-sum {s} != totals row {totals} (input inconsistent)")
    return rows, opaque, totals


def parse_lines(text, label):
    """Return ({sec: counted row line}, {sec: opaque row line}, totals line)."""
    sec = section_text(text, label)
    lines, opaque, totals_line = {}, {}, None
    for line in sec.splitlines():
        m = ROW_RE.match(line)
        if m:
            lines[m.group(1)] = line
            continue
        m2 = OPAQUE_RE.match(line)
        if m2:
            opaque[m2.group(1)] = line
            continue
        if TOTALS_RE.match(line):
            totals_line = line
    return lines, opaque, totals_line


def clauses(line):
    return set(CLAUSE_RE.findall(line or ""))


def union_rows(base, main, branch):
    secs = sorted(set(base) | set(main) | set(branch), key=lambda s: float(s))
    out = {}
    for sec in secs:
        b = base.get(sec, (0, 0, 0))
        m = main.get(sec, (0, 0, 0))
        r = branch.get(sec, (0, 0, 0))
        # v2.2: per component, if the branch and main agree, that is the
        # SAME change (the branch synced its table to main) — take it
        # once. Adding (branch - base) on top of main would double-count
        # it (broke #132: §6.6 79 and §6.12 120/153 on both sides became
        # 81 and 121/154). Otherwise new = main + (branch - base).
        out[sec] = tuple(
            m[i] if r[i] == m[i] else m[i] + (r[i] - b[i]) for i in range(3)
        )
    totals = tuple(sum(v[i] for v in out.values()) for i in range(3))
    return out, totals


def union_opaque(base, main, branch):
    """Return {sec: line} plus {sec: required clauses} for opaque rows."""
    secs = sorted(set(base) | set(main) | set(branch), key=lambda s: float(s))
    out, required = {}, {}
    for sec in secs:
        b, m, r = base.get(sec), main.get(sec), branch.get(sec)
        if r is not None and r != b:
            out[sec] = r
        elif m is not None and m != b:
            out[sec] = m
        elif b is not None:
            out[sec] = b
        elif m is not None:
            out[sec] = m
        else:
            out[sec] = r
        required[sec] = clauses(b) | clauses(m) | clauses(r)
    return out, required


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
    base_rows, base_op, _ = parse_section(load(args.base), "base")
    main_rows, main_op, _ = parse_section(load(args.main), "main")
    branch_rows, branch_op, _ = parse_section(load(args.branch), "branch")
    union, totals = union_rows(base_rows, main_rows, branch_rows)
    uop, required = union_opaque(base_op, main_op, branch_op)
    return union, totals, uop, required


def check_opaque(rows_opaque, required, label):
    for sec, need in required.items():
        got = clauses(rows_opaque.get(sec))
        missing = need - got
        if missing:
            raise SystemExit(
                f"{label}: opaque §{sec} lost clauses {sorted(missing)} — refusing to guess"
            )


def dedupe_totals(text, totals):
    """Normalize every §6.23 totals row to `totals`, keeping only one.

    A stray duplicate totals row can sit outside any conflict block (it
    then keeps main's values while the counted rows move to the union)
    — normalize the first occurrence to the union totals and drop the
    rest, so the repaired table has exactly one totals row.
    """
    start = text.find("### 6.23")
    if start < 0:
        raise SystemExit("no §6.23 header in repaired file")
    end = text.find("\n### ", start)
    sec = text[start:] if end < 0 else text[start:end]
    out_lines, seen = [], False
    for line in sec.split("\n"):
        if TOTALS_RE.match(line):
            if seen:
                continue  # stray duplicate: drop it
            out_lines.append(sub_totals(line, *totals))
            seen = True
            continue
        out_lines.append(line)
    if not seen:
        raise SystemExit("no totals row in repaired section")
    new_sec = "\n".join(out_lines)
    return text[:start] + new_sec + ("" if end < 0 else text[end:])


def do_resolve(args):
    union, totals, uop, required = compute(args)
    main_lines, main_op, main_totals_line = parse_lines(load(args.main), "main")
    branch_lines, branch_op, branch_totals_line = parse_lines(load(args.branch), "branch")
    text = load(args.file)
    if "<<<<<<<" not in text:
        raise SystemExit("no conflict markers in file — nothing to resolve")

    def replacement(block_text):
        secs = sorted(
            {m.group(1) for m in OPAQUE_RE.finditer(block_text)},
            key=lambda s: float(s),
        )
        has_totals = "مجموع الوحدات" in block_text
        if not secs and not has_totals:
            raise SystemExit(f"conflict block covers no §6.23 row:\n{block_text}")
        lines = []
        for sec in secs:
            if sec in union:
                template = main_lines.get(sec) or branch_lines.get(sec)
                if template is None:
                    raise SystemExit(f"no template row for §{sec}")
                f, n, r = union[sec]
                lines.append(sub_row(template, f, n, r))
            elif sec in uop:
                lines.append(uop[sec])
            else:
                raise SystemExit(f"no union row for §{sec}")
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
    # v2.2: heal a stray duplicate totals row (see dedupe_totals).
    new_text = dedupe_totals(new_text, totals)
    # Verify the repaired file against the computed union (counted + opaque).
    rows, rows_opaque, tot = parse_section(new_text, "repaired")
    if rows != union:
        raise SystemExit(f"repaired rows {rows} != union {union}")
    if tot != totals:
        raise SystemExit(f"repaired totals {tot} != union totals {totals}")
    if rows_opaque != uop:
        bad = {s: (rows_opaque.get(s), uop[s]) for s in uop if rows_opaque.get(s) != uop[s]}
        raise SystemExit(f"repaired opaque rows != union: {bad}")
    check_opaque(rows_opaque, required, "repaired")
    with open(args.file, "w", encoding="utf-8") as f:
        f.write(new_text)
    print(f"OK: §6.23 resolved to {totals[0]}/{totals[1]}/{totals[2]}, row-sum verified, no markers left.")


def do_verify(args):
    union, totals, uop, required = compute(args)
    rows, rows_opaque, tot = parse_section(load(args.file), "file")
    if rows != union:
        bad = {s: (rows.get(s), union[s]) for s in union if rows.get(s) != union[s]}
        raise SystemExit(f"file rows != union: {bad}")
    if tot != totals:
        raise SystemExit(f"file totals {tot} != union totals {totals}")
    if rows_opaque != uop:
        bad = {s: (rows_opaque.get(s), uop[s]) for s in uop if rows_opaque.get(s) != uop[s]}
        raise SystemExit(f"file opaque rows != union: {bad}")
    check_opaque(rows_opaque, required, "file")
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
