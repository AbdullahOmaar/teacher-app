#!/usr/bin/env python3
"""Resolve / verify the §6.23 totals table in docs/REFERENCE-TESTING.md
as a strict union of three clean versions. (v2.5 — opaque rows preserved;
same-value union; totals-row dedupe; both-changed opaque rows merged by
clause segments; catalog-entry union for conflict blocks OUTSIDE §6.23;
same-key catalog-entry count recomputed from the merged src file;
REFERENCE-FEATURES.md both-changed rows merged by disjoint clause spans.)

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
    (v2.3: if BOTH sides changed the row, merge it by clause segments —
    each side must only have ADDED «...» clauses (no removals, no other
    edits); the merged line is the base line plus both sides' added
    segments, and the leading `N قسماً` count becomes base + new clauses.
    The §6.16 authz row accumulates one clause per migration, so two PRs
    adding two migrations concurrently is the normal case — #148 run
    46284352687 refused because main's 0090 clause and the branch's 0091
    clause could not both survive a winner-pick.) Safety net: the
    repaired line must contain every «...» named clause present in ANY
    side's line for that section (a lost clause is a silent regression,
    which is exactly what v1 did to §6.13-§6.17).

v2.2 also heals a stray duplicate totals row: main (bf899d17) carries a
second, identical totals row mid-table (between §6.17 and §6.18) — a
resolver artifact from the #130 merge. It sits outside any conflict
block, so it keeps main's values while the counted rows move to the
union, and the repaired file then fails its own row-sum check. resolve
now normalizes every totals row in the section to the union totals and
keeps only the first one; parse fails loudly if totals rows in one
section ever disagree.

v2.4 adds a third sanctioned pattern for the catalog BODY (everything
outside the §6.23 table): a conflict block whose two sides are purely
`**الملف:**` catalog-entry insertions at the same anchor (the #151
case: main's SessionPickerCard entry from #157 vs the branch's
StudentRow entry from 3A-949, both inserted before the §6.4 heading).
Resolution keeps main's entries first, then the branch's. The guards
never trust the block alone: each side must parse as catalog entries
only, with keys disjoint across sides; each side must be THE unique
pure-insertion diff hunk against the fork point carrying exactly its
entries (compared modulo blank lines at the edges — git and difflib
attribute boundary blanks differently), and the two insertion points
must coincide modulo blank lines in the fork. The blank separator
between the two sides is read from main's own copy of the entry,
never guessed. verify (and resolve's self-check) additionally compare
the file's whole catalog, entry by entry, against the three-way
expectation: an entry changed by only one side takes that side's
text; an entry changed by both sides to different texts refuses.

v2.5 adds a fourth sanctioned pattern: a SAME-KEY catalog entry both
sides changed to different `(N حالة)` counts (the #121 case:
`src/features/portal/accounts.test.ts`, fork 15 / main 22 / branch
17). The merged count is NOT guessed from the two numbers — it is
counted from the merged src file in the working tree (the file git
already clean-merged): `it(`/`test(` blocks, and the arithmetic
merged = base + (main - base) + (branch - base) must hold exactly,
which also proves the counting method agrees with the authors' counts
on all three sides. The three entries must be identical except the
count, the merged file must exist and be marker-free, and any failure
refuses loudly. check_catalog applies the same recomputation, so a
hand-patched file with the wrong count fails verification too.

v2.5 also resolves docs/REFERENCE-FEATURES.md (`resolve-features` /
`verify-features` modes): a conflict block whose sides are table rows
with the same keys in the same order. Per row: one side unchanged vs
the fork takes the other side; both sides changed differently merge
by disjoint character spans — difflib opcodes on the fork row, each
side's edits spliced in, refused if spans overlap, if an insert lands
inside (or on the edge of) the other side's edited span, or if two
inserts share a position. The merged row is self-checked (exact
length, every replacement text present) and the whole file is verified
row by row against the three-way expectation afterwards. The #121
case: main rewrote the «الطلاب» row's layout sentence (fork chars
86–165) while the branch rewrote its import sentence and added the
تطبيع الإدخال clause (fork chars 347+); the «المجموعات» row was
unchanged on the branch, so main's version wins trivially.

v2.5.1 (verify-only): `check_features` admits branch-only FEATURES rows
when main added NO rows (main's key set == base's) — the #161 case: the
branch added one new row (plan-feature defaults + feature states) while
main only edited three existing rows, so git auto-merged the file with
no conflict and v2.5's verifier refused a correct merge as "out of
scope". Each branch-only row is expected verbatim, inserted immediately
after the nearest preceding row already in the expected order (a shared
row, or a previously inserted branch-only row — so adjacent new rows
keep branch order). Rows added on BOTH sides still refuse loudly: their
relative order is genuinely ambiguous. `resolve_features_block` is
unchanged: a branch-only row inside an actual conflict block still
refuses (that case needs a block-level ordering rule, not a verifier
tweak). Anything unrecognised (unknown conflict block, inconsistent
input table, row-sum mismatch, lost clause, conflicting opaque change)
fails loudly — never guess.
"""
import argparse
import difflib
import os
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
SEG_RE = re.compile(r"، وقسم (\d{4}) «([^»]+)»(.*?)(?=، وقسم \d{4} «|\s*$)",
                    re.S)
COUNT_RE = re.compile(r"(\d+) قسماً")
BLOCK_RE = re.compile(
    r"^<<<<<<<[^\n]*\n(.*?)^=======\n(.*?)^>>>>>>>[^\n]*\n",
    re.M | re.S,
)
ENTRY_RE = re.compile(r"^\*\*الملف:\*\*\s*`([^`]+)`")
# v2.5 pattern (i): the `(N حالة)` count suffix of a one-line catalog entry.
CATALOG_COUNT_RE = re.compile(r"\(\d+ حالة\)")
# v2.5 pattern (i): a named test block in a src test file.
TEST_BLOCK_RE = re.compile(r"\b(?:it|test)\s*\(")
# v2.5 pattern (ii): a data row of the REFERENCE-FEATURES.md table;
# group(1) is the feature name (first cell).
FEATURE_ROW_RE = re.compile(r"^\|\s*([^|]+?)\s*\|")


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


def _cell(line):
    parts = (line or "").split("|")
    return parts[3] if len(parts) > 3 else ""


def _segments(cell):
    """Clause segments of an opaque row's cases cell.

    Each segment starts at `، وقسم NNNN «NAME»` and runs to the next
    segment or the end of the cell. Returns [(num, «NAME», full_text)].
    """
    return [(m.group(1), "«" + m.group(2) + "»", m.group(0))
            for m in SEG_RE.finditer(cell)]


def _strip_added(line, added_segments, base_count):
    """Remove the added segments from a side's line and normalize its
    `N قسماً` count to the base count. Returns the resulting line, or
    None if a segment is not found verbatim."""
    parts = line.split("|")
    if len(parts) < 4:
        return None
    cell = parts[3]
    for seg in added_segments:
        if seg not in cell:
            return None
        cell = cell.replace(seg, "", 1)
    if base_count is not None:
        cell = COUNT_RE.sub(str(base_count) + " قسماً", cell, count=1)
    parts[3] = cell
    return "|".join(parts)


def _merge_opaque(b, m, r):
    """Merge an opaque row both sides changed, or return None to refuse.

    Safe only when each side's change vs base is purely additive: it
    added «...» clauses (and possibly bumped the leading `N قسماً`
    count) and changed nothing else. The merged line is the base line
    plus both sides' added clause segments (main's first, then the
    branch's, each in line order, deduplicated by clause name), with
    the count set to base + new clauses. Anything else returns None
    and the caller falls back to the winner-pick (which then refuses
    via check_opaque if a clause would be lost).
    """
    cb, cm, cr = clauses(b), clauses(m), clauses(r)
    if (cb - cm) or (cb - cr):
        return None  # a side removed/renamed a clause — not additive
    added_m = cm - cb
    added_r = cr - cb
    if not added_m and not added_r:
        return None
    segs_m = [s for s in _segments(_cell(m)) if s[1] in added_m]
    segs_r = [s for s in _segments(_cell(r)) if s[1] in added_r]
    if len(segs_m) != len(added_m) or len(segs_r) != len(added_r):
        return None  # an added clause has no parseable segment
    bm = COUNT_RE.search(_cell(b))
    base_count = int(bm.group(1)) if bm else None
    if _strip_added(m, [s[2] for s in segs_m], base_count) != b:
        return None
    if _strip_added(r, [s[2] for s in segs_r], base_count) != b:
        return None
    seen, extra = set(), []
    for s in segs_m + segs_r:
        if s[1] not in seen:
            seen.add(s[1])
            extra.append(s[2])
    parts = b.split("|")
    cell = parts[3].rstrip() + "".join(extra) + " "
    if base_count is not None:
        cell = COUNT_RE.sub(str(base_count + len(seen)) + " قسماً",
                            cell, count=1)
    parts[3] = cell
    return "|".join(parts)


def union_opaque(base, main, branch):
    """Return {sec: line} plus {sec: required clauses} for opaque rows."""
    secs = sorted(set(base) | set(main) | set(branch), key=lambda s: float(s))
    out, required = {}, {}
    for sec in secs:
        b, m, r = base.get(sec), main.get(sec), branch.get(sec)
        if (r is not None and r != b) and (m is not None and m != b):
            merged = _merge_opaque(b, m, r)
            if merged is not None:
                out[sec] = merged
            elif r is not None:
                out[sec] = r
            else:
                out[sec] = m
        elif r is not None and r != b:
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


def parse_block_entries(lines):
    """Parse one conflict-block side into [(key, [lines])], or None.

    A sanctioned side consists ONLY of catalog entries: every non-blank
    line belongs to an entry that starts with a `**الملف:**` header,
    and entry keys are unique within the side.
    """
    entries = []
    current = None
    for line in lines:
        m = ENTRY_RE.match(line)
        if m:
            current = (m.group(1), [line])
            entries.append(current)
        elif current is None:
            if line.strip():
                return None  # non-blank content before the first entry
        else:
            current[1].append(line)
    if not entries:
        return None
    keys = [k for k, _ in entries]
    if len(keys) != len(set(keys)):
        return None
    return entries


def strip_blanks(lines):
    i, j = 0, len(lines)
    while i < j and not lines[i].strip():
        i += 1
    while j > i and not lines[j - 1].strip():
        j -= 1
    return lines[i:j]


def anchor_insertion(base_lines, other_lines, side_lines, side_keys, label):
    """Return the fork position of THE pure-insertion hunk in
    diff(fork, other) whose inserted lines are exactly the block side's
    entries, or raise SystemExit. Comparison ignores blank lines at
    the edges: git hoists boundary blanks out of a conflict block as
    context, while difflib attributes them to the insertion."""
    sm = difflib.SequenceMatcher(a=base_lines, b=other_lines, autojunk=False)
    found = []
    for tag, i1, i2, j1, j2 in sm.get_opcodes():
        if tag != "insert":
            continue
        ins = other_lines[j1:j2]
        parsed = parse_block_entries(ins)
        if parsed is None or {k for k, _ in parsed} != side_keys:
            continue
        if strip_blanks(ins) != strip_blanks(side_lines):
            continue
        found.append(i1)
    if len(found) != 1:
        raise SystemExit(
            f"catalog block: the {label} side is not one pure insertion "
            f"of exactly its entries vs the fork (matches: {len(found)})")
    return found[0]


def catalog_entry_count(line):
    """The `(N حالة)` count of a one-line catalog entry, or None."""
    ms = CATALOG_COUNT_RE.findall(line)
    if len(ms) != 1:
        return None
    return int(re.search(r"\d+", ms[0]).group(0))


def count_test_blocks(path):
    """Named `it(`/`test(` blocks in a src test file. The file must
    exist and be marker-free (it is the file git already clean-merged
    in the working tree); anything else refuses loudly."""
    if not os.path.isfile(path):
        raise SystemExit(f"merged src file missing: {path}")
    with open(path, encoding="utf-8") as f:
        content = f.read()
    if "<<<<<<<" in content or ">>>>>>>" in content:
        raise SystemExit(f"merged src file {path} still has conflict markers")
    return len(TEST_BLOCK_RE.findall(content))


def _scenario_lines(lines):
    return [l for l in lines if l.strip().startswith("- **السيناريو:")]


def _line_insertions(base_lines, side_lines):
    """Pure-insertion diff hunks of side vs base as [(index, [lines])],
    or None. Any replace/delete (a side editing a line instead of
    adding lines) is not a sanctioned union — return None."""
    sm = difflib.SequenceMatcher(a=base_lines, b=side_lines, autojunk=False)
    out = []
    for tag, i1, i2, j1, j2 in sm.get_opcodes():
        if tag == "equal":
            continue
        if tag != "insert":
            return None
        if i1 == 0:
            return None  # an insertion before the header line
        out.append((i1, side_lines[j1:j2]))
    return out


def merged_catalog_entry(key, base_entry, main_entry, branch_entry, src_root):
    """Merge a same-key catalog entry both sides changed, or None.

    v2.5 pattern (i): sanctioned only when the three full entries are
    identical except their header `(N حالة)` count and each side only
    ADDED scenario lines (pure insertions at disjoint positions — the
    #121 case: main appended 7 scenarios, the branch inserted 2 in the
    middle). The merged count must satisfy a triple check: the union's
    scenario-line count, the merged src file's test-block count (read
    from the file git already clean-merged, never computed from the
    two numbers alone), and the arithmetic
    merged = base + (main - base) + (branch - base) must all agree —
    which also proves the counting methods agree with the authors'
    counts on all three sides. Returns the merged full entry lines,
    or None to refuse."""
    if not base_entry or not main_entry or not branch_entry:
        return None
    norm = lambda lines: [CATALOG_COUNT_RE.sub("(N حالة)", lines[0])] + lines[1:]
    nb, nm, nr = (catalog_entry_count(e[0]) for e in
                  (base_entry, main_entry, branch_entry))
    if None in (nb, nm, nr):
        return None
    bn, mn, rn = norm(base_entry), norm(main_entry), norm(branch_entry)
    ins_m = _line_insertions(bn, mn)
    ins_r = _line_insertions(bn, rn)
    if ins_m is None or ins_r is None:
        return None
    # Union the insertions: same index with identical lines dedupes;
    # same index with different lines refuses (order would be a guess).
    by_index = {}
    for idx, lines in ins_m + ins_r:
        if idx in by_index and by_index[idx] != lines:
            return None
        by_index[idx] = lines
    merged = list(bn)
    offset = 0
    for idx in sorted(by_index):
        lines = by_index[idx]
        merged[idx + offset:idx + offset] = lines
        offset += len(lines)
    merged_n = len(_scenario_lines(merged))
    blocks_n = count_test_blocks(os.path.join(src_root, key))
    if not (merged_n == blocks_n == nb + (nm - nb) + (nr - nb)):
        return None
    merged[0] = CATALOG_COUNT_RE.sub(f"({merged_n} حالة)", base_entry[0],
                                     count=1)
    return merged


def resolve_catalog(m, text, base_text, main_text, branch_text, src_root):
    """Resolve a conflict block OUTSIDE §6.23 as a union of catalog
    entries, or raise SystemExit. During a rebase the HEAD side of a
    block is the main side and the incoming side is the branch side;
    the anchor proof verifies exactly that against the clean endpoint
    diffs, so a swapped or replay-shifted side refuses instead of
    misresolving."""
    ours = m.group(1).splitlines()
    theirs = m.group(2).splitlines()
    eo = parse_block_entries(ours)
    et = parse_block_entries(theirs)
    if eo is None or et is None:
        raise SystemExit(
            "catalog block: a side is not purely catalog entries:\n"
            + m.group(0)[:400])
    ko = {k for k, _ in eo}
    kt = {k for k, _ in et}
    if len(eo) == 1 and len(et) == 1 and ko == kt:
        # v2.5 pattern (i): the same entry changed on both sides — its
        # count is recomputed from the merged src file. Each block side
        # must be exactly the one header line (no scenario lines inside
        # the block); anything else refuses.
        key = next(iter(ko))
        if len(strip_blanks(eo[0][1])) != 1 or len(strip_blanks(et[0][1])) != 1:
            raise SystemExit(
                f"catalog block: same-key entry {key} block is not a "
                "single header line per side — refusing to guess")
        merged = merged_catalog_entry(
            key, parse_entries_map(base_text, "base").get(key),
            parse_entries_map(main_text, "main").get(key),
            parse_entries_map(branch_text, "branch").get(key), src_root)
        if merged is None:
            raise SystemExit(
                f"catalog block: same-key entry {key} changed on both "
                "sides and its count cannot be recomputed from the "
                "merged src file — refusing to guess")
        return merged[0] + "\n"
    if ko & kt:
        raise SystemExit(
            f"catalog block: entry keys not disjoint: {sorted(ko & kt)}")
    base_lines = base_text.splitlines()
    p_main = anchor_insertion(base_lines, main_text.splitlines(),
                              ours, ko, "HEAD(main)")
    p_branch = anchor_insertion(base_lines, branch_text.splitlines(),
                                theirs, kt, "incoming(branch)")
    lo, hi = min(p_main, p_branch), max(p_main, p_branch)
    if any(line.strip() for line in base_lines[lo:hi]):
        raise SystemExit(
            "catalog block: the two sides insert at different anchors")
    # Separator between the sides: whatever main's own copy of the
    # block's last HEAD entry carries after the lines git left inside
    # the block (normally one blank line) — endpoint-derived.
    last_key, last_lines = eo[-1]
    expected = parse_entries_map(main_text, "main").get(last_key)
    if expected is None or expected[:len(last_lines)] != last_lines:
        raise SystemExit(
            "catalog block: HEAD side's last entry does not match "
            "main's copy of it")
    sep = expected[len(last_lines):]
    if any(line.strip() for line in sep):
        raise SystemExit(
            "catalog block: non-blank remainder inside main's entry — "
            "refusing to guess")
    return "\n".join(ours + sep + theirs) + "\n"


def parse_entries_map(text, label):
    """Map entry key -> entry lines for the catalog body (everything
    outside the §6.23 section). An entry runs from its `**الملف:**`
    header to the next header, the next `### ` heading, or EOF."""
    start = text.find("### 6.23")
    if start < 0:
        raise SystemExit(f"{label}: §6.23 header not found")
    end = text.find("\n### ", start)
    body = text[:start] + ("" if end < 0 else text[end:])
    entries = {}
    current = None
    for line in body.splitlines():
        m = ENTRY_RE.match(line)
        if m:
            key = m.group(1)
            if key in entries:
                raise SystemExit(f"{label}: duplicate catalog entry {key}")
            current = [line]
            entries[key] = current
        elif line.startswith("### "):
            current = None
        elif current is not None:
            current.append(line)
    return entries


def check_catalog(base_text, main_text, branch_text, file_text, label, src_root="."):
    """Refuse unless the file's catalog equals the three-way union:
    per entry key, the side that changed it vs the fork wins; both
    sides changing the same entry to different texts refuses — except
    a v2.5 pattern (i) same-key entry, whose count is recomputed from
    the merged src file (and a hand-patched file with the wrong count
    fails here too)."""
    b = parse_entries_map(base_text, "base")
    mn = parse_entries_map(main_text, "main")
    br = parse_entries_map(branch_text, "branch")
    expected = {}
    for key in set(b) | set(mn) | set(br):
        bv, mv, rv = b.get(key), mn.get(key), br.get(key)
        if mv != bv and rv != bv and mv != rv:
            merged = merged_catalog_entry(key, bv, mv, rv, src_root)
            if merged is None:
                raise SystemExit(
                    f"catalog entry {key}: both sides changed it "
                    "differently — refusing to guess")
            expected[key] = merged
            continue
        exp = rv if rv != bv else mv if mv != bv else bv
        if exp is not None:
            expected[key] = exp
    got = parse_entries_map(file_text, label)
    if got != expected:
        bad = sorted(k for k in set(got) | set(expected)
                     if got.get(k) != expected.get(k))
        raise SystemExit(f"{label}: catalog entries != union: {bad}")


# --- v2.5 pattern (ii): REFERENCE-FEATURES.md rows ---------------------

def parse_feature_rows(text, label):
    """Data rows of the FEATURES table as ([(key, line)] in file order,
    {key: line}). The key is the feature name (first cell). The header
    row and the `|---|---|` separator are skipped. Refuses on
    duplicate keys — a duplicated row is a data error, not a merge."""
    rows, by_key = [], {}
    for line in text.splitlines():
        m = FEATURE_ROW_RE.match(line)
        if not m:
            continue
        key = m.group(1).strip()
        if key == "الفيتشر" or key.startswith("---"):
            continue
        if key in by_key:
            raise SystemExit(f"{label}: duplicate feature row {key!r}")
        by_key[key] = line
        rows.append((key, line))
    return rows, by_key


def row_edits(fork_row, side_row):
    """A side's non-equal difflib opcodes as (start, end, replacement)
    on fork coordinates."""
    sm = difflib.SequenceMatcher(a=fork_row, b=side_row, autojunk=False)
    return [(i1, i2, side_row[j1:j2])
            for tag, i1, i2, j1, j2 in sm.get_opcodes() if tag != "equal"]


def merge_feature_row(fork_row, main_row, branch_row):
    """Merge a FEATURES row both sides changed, or None.

    Sanctioned only when the two sides' edits occupy disjoint spans
    of the fork row: no overlap, no insert landing inside (or on the
    edge of) the other side's edited span, no two inserts at the same
    position. The merged row is the fork row with both edit sets
    spliced in; its length is checked exactly and every replacement
    text must be present. Anything else returns None to refuse."""
    em = row_edits(fork_row, main_row)
    er = row_edits(fork_row, branch_row)
    for s1, e1, _ in em:
        for s2, e2, _ in er:
            if max(s1, s2) < min(e1, e2):
                return None  # overlapping spans
            if s1 == e1 and s2 <= s1 <= e2:
                return None  # main's insert inside/on edge of branch's span
            if s2 == e2 and s1 <= s2 <= e1:
                return None  # branch's insert inside/on edge of main's span
    edits = sorted(em + er, key=lambda t: (t[0], t[1]))
    out, pos = [], 0
    for s, e, repl in edits:
        out.append(fork_row[pos:s])
        out.append(repl)
        pos = e
    out.append(fork_row[pos:])
    merged = "".join(out)
    if len(merged) != len(fork_row) + sum(len(r) - (e - s)
                                          for s, e, r in edits):
        return None
    for _, _, repl in edits:
        if repl and repl not in merged:
            return None
    return merged


def parse_block_rows(lines, label):
    """Parse one conflict-block side into [(key, line)] data rows, or
    raise SystemExit. Every non-blank line must be a data row with a
    unique key; header/separator/prose lines refuse."""
    rows, seen = [], set()
    for line in lines:
        if not line.strip():
            continue
        m = FEATURE_ROW_RE.match(line)
        if not m:
            raise SystemExit(
                f"features block: {label} side has a non-row line: "
                f"{line[:120]!r}")
        key = m.group(1).strip()
        if key == "الفيتشر" or key.startswith("---") or key in seen:
            raise SystemExit(
                f"features block: {label} side has a bad/duplicate "
                f"row key {key!r}")
        seen.add(key)
        rows.append((key, line))
    if not rows:
        raise SystemExit(f"features block: {label} side has no rows")
    return rows


def resolve_features_block(m, base_text, main_text, branch_text):
    """Resolve one REFERENCE-FEATURES.md conflict block, or raise
    SystemExit. Both sides must carry the same row keys in the same
    order, each side's row must be exactly that side's clean version
    (anchor proof), and every key must exist in the fork. Per row:
    one side unchanged takes the other; both changed differently
    merge by disjoint spans (v2.5 pattern (ii))."""
    ours = m.group(1).splitlines()
    theirs = m.group(2).splitlines()
    _, base_rows = parse_feature_rows(base_text, "base")
    _, main_rows = parse_feature_rows(main_text, "main")
    _, branch_rows = parse_feature_rows(branch_text, "branch")
    o_rows = parse_block_rows(ours, "HEAD(main)")
    t_rows = parse_block_rows(theirs, "incoming(branch)")
    if [k for k, _ in o_rows] != [k for k, _ in t_rows]:
        raise SystemExit(
            "features block: sides have different row keys/order — "
            "refusing to guess")
    out = []
    for key, o_line in o_rows:
        t_line = dict(t_rows)[key]
        if o_line != main_rows.get(key) or t_line != branch_rows.get(key):
            raise SystemExit(
                f"features block: side row for {key!r} != that side's "
                "clean version — refusing to guess")
        b = base_rows.get(key)
        if b is None:
            raise SystemExit(
                f"features block: row {key!r} not in the fork — "
                "refusing to guess")
        mv, rv = main_rows[key], branch_rows[key]
        if mv == b:
            out.append(rv)
        elif rv == b:
            out.append(mv)
        elif mv == rv:
            out.append(mv)
        else:
            merged = merge_feature_row(b, mv, rv)
            if merged is None:
                raise SystemExit(
                    f"features block: row {key!r} changed on both sides "
                    "in overlapping spans — refusing to guess")
            out.append(merged)
    return "\n".join(out) + "\n"


def check_features(base_text, main_text, branch_text, file_text, label):
    """Refuse unless the file's FEATURES rows equal the three-way
    union, in main's row order. A row deleted on either side refuses.
    v2.5.1: a row added by the branch alone is admitted ONLY when main
    added no rows — it is expected verbatim, inserted immediately after
    the nearest preceding row already in the expected order (shared row
    or previously inserted branch-only row, so adjacent new rows keep
    branch order). Rows added on both sides refuse: their relative
    order is genuinely ambiguous."""
    b_rows, b_map = parse_feature_rows(base_text, "base")
    m_rows, m_map = parse_feature_rows(main_text, "main")
    r_rows, r_map = parse_feature_rows(branch_text, "branch")
    f_rows, _ = parse_feature_rows(file_text, label)
    if [k for k, _ in b_rows if k not in m_map or k not in r_map]:
        raise SystemExit(
            f"{label}: a feature row was deleted on a side — out of scope")
    branch_only = [k for k, _ in r_rows if k not in m_map]
    if branch_only and [k for k, _ in m_rows if k not in b_map]:
        raise SystemExit(
            f"{label}: rows added on both sides — out of scope")
    expected = []
    for key, mline in m_rows:
        b, r = b_map.get(key), r_map.get(key)
        if r is not None and r != b and mline != b and mline != r:
            merged = merge_feature_row(b, mline, r)
            if merged is None:
                raise SystemExit(
                    f"{label}: feature row {key!r} changed on both sides "
                    "in overlapping spans")
            expected.append((key, merged))
        elif r is not None and r != b:
            expected.append((key, r))
        else:
            expected.append((key, mline))
    for idx, (key, line) in enumerate(r_rows):
        if key in m_map:
            continue
        prev = None
        for pk, _ in reversed(r_rows[:idx]):
            if any(k == pk for k, _ in expected):
                prev = pk
                break
        if prev is None:
            expected.insert(0, (key, line))
        else:
            i = next(j for j, (k, _) in enumerate(expected) if k == prev)
            expected.insert(i + 1, (key, line))
    if [k for k, _ in f_rows] != [k for k, _ in expected]:
        raise SystemExit(
            f"{label}: feature row keys/order != union")
    bad = [k for (k, fl), (_, el) in zip(f_rows, expected) if fl != el]
    if bad:
        raise SystemExit(f"{label}: feature rows != union: {bad}")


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
    base_text = load(args.base)
    main_text = load(args.main)
    branch_text = load(args.branch)
    text = load(args.file)
    if "<<<<<<<" not in text:
        raise SystemExit("no conflict markers in file — nothing to resolve")
    s0 = text.find("### 6.23")
    s1 = text.find("\n### ", s0) if s0 >= 0 else -1
    span_end = s1 if s1 >= 0 else len(text)
    resolved = {"totals": 0, "catalog": 0}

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
        if m.end() <= s0 or m.start() >= span_end + 1:
            resolved["catalog"] += 1
            return resolve_catalog(m, text, base_text, main_text, branch_text,
                                   args.src_root)
        if m.start() >= s0 and m.end() <= span_end + 1:
            resolved["totals"] += 1
            return replacement(m.group(1) + m.group(2))
        raise SystemExit(
            "conflict block straddles the §6.23 boundary — refusing to guess")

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
    check_catalog(base_text, main_text, branch_text, new_text, "repaired",
                  args.src_root)
    with open(args.file, "w", encoding="utf-8") as f:
        f.write(new_text)
    print(f"OK: §6.23 resolved to {totals[0]}/{totals[1]}/{totals[2]}, row-sum verified, "
          f"{resolved['totals']} totals block(s) + {resolved['catalog']} catalog block(s) resolved, "
          "catalog union verified, no markers left.")


def do_resolve_features(args):
    base_text = load(args.base)
    main_text = load(args.main)
    branch_text = load(args.branch)
    text = load(args.file)
    if "<<<<<<<" not in text:
        raise SystemExit("no conflict markers in file — nothing to resolve")

    def repl(m):
        return resolve_features_block(m, base_text, main_text, branch_text)

    new_text, n = BLOCK_RE.subn(repl, text)
    if n == 0:
        raise SystemExit("no conflict block matched")
    if "<<<<<<<" in new_text or ">>>>>>>" in new_text or "=======" in new_text:
        raise SystemExit("conflict markers remain after repair")
    check_features(base_text, main_text, branch_text, new_text, "repaired")
    with open(args.file, "w", encoding="utf-8") as f:
        f.write(new_text)
    print(f"OK: FEATURES rows resolved ({n} block(s)), whole-file union "
          "verified, no markers left.")


def do_verify_features(args):
    if "<<<<<<<" in load(args.file):
        raise SystemExit("file still has conflict markers")
    check_features(load(args.base), load(args.main), load(args.branch),
                   load(args.file), "file")
    print("OK: FEATURES rows = three-way union.")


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
    check_catalog(load(args.base), load(args.main), load(args.branch),
                  load(args.file), "file", args.src_root)
    print(f"OK: §6.23 = {totals[0]}/{totals[1]}/{totals[2]}, row-sum verified, catalog union verified.")


def main():
    p = argparse.ArgumentParser()
    p.add_argument("mode", choices=["resolve", "verify",
                                    "resolve-features", "verify-features"])
    p.add_argument("--base", required=True)
    p.add_argument("--main", required=True)
    p.add_argument("--branch", required=True)
    p.add_argument("--file", required=True)
    p.add_argument("--src-root", default=".",
                   help="root under which merged src files are read "
                        "(v2.5 pattern (i); default: current directory)")
    args = p.parse_args()
    if args.mode == "resolve":
        do_resolve(args)
    elif args.mode == "verify":
        do_verify(args)
    elif args.mode == "resolve-features":
        do_resolve_features(args)
    else:
        do_verify_features(args)


if __name__ == "__main__":
    main()
