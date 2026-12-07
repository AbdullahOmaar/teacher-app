# Roles — the bot serves every role, not just the teacher

Owner decision 2026-12-03: the Mister bot is for **all roles** — teacher,
student and guardian — on both channels (WhatsApp and Telegram), behind the
same phone-identity gate.

## Identity model (`mister/roles.ts`)

A phone number resolves to a **person** and their **roles**:

| Concept | Meaning |
|---|---|
| `PersonProfile` | `id`, `name`, canonical `phone`, plus role links: `teacherId?`, `studentId?`, `childrenIds[]` |
| `Role` | `'teacher' | 'student' | 'guardian'` — derived from the links (`rolesOf`) |
| `PersonDirectory` | Injected interface (`findByPhone`) — same injection pattern as the teacher directory; `DemoPersonDirectory` is the demo implementation |
| `RoleIdentity` | Session verification with the established discipline: dictated failures count toward the 3-attempt lock; platform-verified sender checks do not count; bad Telegram cards count via `registerFailure` |

Resolution order: person directory first, then the **teacher directory as a
fallback** (a match there synthesizes a teacher-only profile). With no
person directory injected, behavior is exactly the pre-roles teacher-only
build — every pre-roles test passes unchanged.

After verification:

- **Single-role person** → lands directly on that role's menu.
- **Multi-role person** (e.g. a teacher whose child studies at the center)
  → first picks a role by button tap (`role:pick:<role>`). Nothing
  role-scoped is shown before the pick, and a forged tap for a role the
  person does not hold changes nothing.
- **Role switching**: multi-role menus carry a «🔄 تبديل الدور»
  (`role:switch`) button that re-opens the picker. Switching clears any
  in-progress teacher flow and the selected guardian child.

Demo persons (all invented, `DEMO_PERSONS`): the demo teacher (t1), two
students (s1, s5), a one-child guardian (of s1), a two-child guardian (of
s5, s6), and one multi-role teacher+guardian (t2, guardian of s2).

## Capabilities per role

### Teacher (unchanged — `mister/guide.ts`)
Full read guide (late payers, absence, schedules, counts, capacity,
ask-about-student) **plus writes after verification**: add student / add
group guided flows, every write behind an explicit confirmation tap.

### Student — read-only, own record only (`mister/audience.ts`)
Menu (`stu:*`): **مجموعتي ومواعيدي** (his group, day, time) ·
**حضوري وغيابي** (attendance summary) · **درجاتي** (grades) ·
**اللي عليّا دفع** (outstanding balance) · **واجباتي** (group homework
with his submission status).

Scoping is by construction: the session is bound to the student's id at
verification and student callbacks carry **no student id at all** — there
is nothing a tap can point at outside his own record.

### Guardian — read-only, own children only (`mister/audience.ts`)
Entry: a **child picker** (`child:<id>`) when the guardian has more than
one child; the single child's menu directly when exactly one. Per child
(`grd:*:<childId>`): **حضوره** · **درجاته** · **مدفوعاته** · **واجباته** ·
**مجموعته ومواعيدها**.

**Isolation rule (test-enforced):** every per-child handler re-validates
the tapped child id against the verified session's `childrenIds` **before
reading a single row**. A forged tap for a student who is not the
guardian's child returns a refusal with **no data — not even the student's
name**.

### Text on the student/guardian side
Free text **never** reaches the teacher bot (which searches students by
name across the whole dataset). Text only re-opens the role's own menu.
Typed text is for names inside teacher write flows only — the owner's rule
is unchanged.

## Data additions (`mister/data.ts`)
Grades, homework and submissions joined the demo dataset (and the
`MisterData` interface): `Grade{studentId,title,score,max,date}`,
`Homework{id,groupId,title,due}`, `Submission{homeworkId,studentId,status}`.
`ImportedMisterData` validates them when present (optional CSVs
`grades.csv` / `homework.csv` / `submissions.csv`); `SupabaseMisterData`
fetches them when the optional table maps are configured.

## What is NOT done — before live use
- The person directory must be backed by the real app tables (persons +
role links), read through the same `PersonDirectory` interface, scoped per
center — the demo directory stays demo-only.
- A guardian link is only as trustworthy as the phone on file: enrollment
must verify guardian/student phones at registration time (app-side flow,
not a bot concern).
- Everything in `docs/WHATSAPP.md` / `docs/TELEGRAM.md` about platform
setup (dedicated number, Meta app, BotFather token from the vault) is
unchanged and still owner-side.
