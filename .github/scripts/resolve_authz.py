#!/usr/bin/env python3
"""Resolve a scripts/authz_tests.py rebase conflict when BOTH sides only
appended a new authz section at the same anchor (the append-only pattern
of this file: one section per migration, added near the end).

  resolve_authz.py --base B --main M --branch R --file F

B = fork-point version, M = origin/main version, R = old-head branch
version, F = the conflicted working-tree file (overwritten with the merge).

The merge is mechanical ONLY if each side's diff vs base is exactly ONE
pure insertion at the SAME base position. Anything else (a modification,
a deletion, two insertion points, different positions) fails loudly with
exit 1 — a human must resolve it. The result is base + main's block +
branch's block (migration order preserved: main's older section first),
then verified: valid Python, both sides present as subsequences, no
duplicate `def test_...` names between the two blocks.
"""
import argparse
import difflib
import py_compile
import re
import sys


def load(path):
    with open(path, encoding="utf-8") as fh:
        return fh.read().splitlines()


def inserted_lines(base, other):
    """Return (position, lines) if other's diff vs base is exactly one
    pure insertion; else None."""
    sm = difflib.SequenceMatcher(a=base, b=other, autojunk=False)
    changes = [(t, i1, i2, j1, j2)
               for t, i1, i2, j1, j2 in sm.get_opcodes() if t != "equal"]
    if len(changes) != 1:
        return None
    t, i1, i2, j1, j2 = changes[0]
    if t != "insert" or i1 != i2:
        return None
    return (i1, other[j1:j2])


def is_subseq(sub, full):
    it = iter(full)
    return all(any(x == y for y in it) for x in sub)


def test_names(lines):
    return set(re.findall(r"def (test_\w+)", "\n".join(lines)))


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--base", required=True)
    p.add_argument("--main", required=True)
    p.add_argument("--branch", required=True)
    p.add_argument("--file", required=True)
    args = p.parse_args()

    base = load(args.base)
    main = load(args.main)
    branch = load(args.branch)

    mi = inserted_lines(base, main)
    bi = inserted_lines(base, branch)
    if mi is None:
        print("REFUSE: main's diff vs base is not a single pure insertion",
              file=sys.stderr)
        sys.exit(1)
    if bi is None:
        print("REFUSE: branch's diff vs base is not a single pure "
              "insertion", file=sys.stderr)
        sys.exit(1)
    if mi[0] != bi[0]:
        print(f"REFUSE: insertion positions differ (main {mi[0]} vs "
              f"branch {bi[0]}) — not the same-anchor pattern",
              file=sys.stderr)
        sys.exit(1)
    overlap = test_names(mi[1]) & test_names(bi[1])
    if overlap:
        print(f"REFUSE: duplicate test names in the two blocks: "
              f"{sorted(overlap)}", file=sys.stderr)
        sys.exit(1)

    pos = mi[0]
    merged = base[:pos] + mi[1] + bi[1] + base[pos:]
    text = "\n".join(merged) + "\n"
    with open("/tmp/authz-merged-check.py", "w", encoding="utf-8") as fh:
        fh.write(text)
    try:
        py_compile.compile("/tmp/authz-merged-check.py", doraise=True)
    except Exception as exc:
        print(f"REFUSE: merged file is not valid Python: {exc}",
              file=sys.stderr)
        sys.exit(1)
    if not is_subseq(main, merged) or not is_subseq(branch, merged):
        print("REFUSE: merged file lost lines from one side",
              file=sys.stderr)
        sys.exit(1)
    with open(args.file, "w", encoding="utf-8") as fh:
        fh.write(text)
    print(f"OK: authz_tests.py resolved — base {len(base)} + main "
          f"+{len(mi[1])} @ {pos} + branch +{len(bi[1])} = "
          f"{len(merged)} lines, valid Python, both sides intact.")


if __name__ == "__main__":
    main()
