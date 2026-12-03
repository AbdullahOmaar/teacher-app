# All roles — teacher, student, guardian (2026-12-03)

Owner decision: «البوت مش للمدرس بس المفروض لكله» — the Mister bots serve
**everyone**, not just the teacher. Built on top of the parity build
(PR #303): same neutral flow engine, same phone-identity gate, same
channels (WhatsApp + Telegram at parity). Demo data only.

## Identity: one number → one person → their roles

`mister/people.ts` — a phone number resolves to ONE **person**, and a
person holds one or more **roles**:

| Role | Bound by | Enters into |
|---|---|---|
| `teacher` | the person's directory record | the full guide (reads + writes) |
| `student` | `person.studentId` | read-only views of their OWN record |
| `guardian` | `person.childrenIds` | read-only views of their OWN children |

- Verification mechanics are unchanged from the teacher gate
  (`whatsapp/identity.ts`): sender-number match on WhatsApp, dictated
  number as fallback, verified own contact card on Telegram
  (`contact.user_id === sender id`; a typed number is never proof there),
  3 failed attempts lock the session, an unknown number gets nothing and
  learns nothing. `PeopleIdentity` mirrors those rules and binds
  person + roles instead of just a teacher.
- A single-role person lands directly in that role. A multi-role person
  first gets the **role picker** (buttons `role:teacher` / `role:student`
  / `role:guardian`, only for roles they actually hold — a tap for a role
  they do not hold is rejected) and can switch any time via the
  «🔄 بدّل الدور» button or by typing «بدل الدور».

## Capabilities per role (`mister/roles-guide.ts`)

**Teacher** — delegated unchanged to `MisterGuide`: late payers, absence,
schedule, counts, capacity, ask-about-student, plus add student / add
group writes behind a confirmation tap (verified sessions only).

**Student** (buttons `stu:*`) — all read-only, all computed for the
verified person's own `studentId`, which comes from the directory record
and is never taken from typed text or a callback payload:

- `stu:groups` — مجموعتي ومواعيدي: their group, its day/time, group size.
- `stu:attendance` — حضوري وغيابي: latest sessions + present/absent/late totals.
- `stu:grades` — درجاتي: their grades (title, score/max, date).
- `stu:payments` — اللي عليّا: their invoices per month + total still owed.
- `stu:homework` — واجباتي: their group's homework with submitted / not-submitted state.

**Guardian** (buttons `grd:*`) — read-only, own children only:

- One child → straight to that child's menu. Several → child picker
  (`grd:child:<id>`, built only from the directory's `childrenIds`), with
  «بدّل الابن» to switch.
- `grd:attendance` / `grd:grades` / `grd:payments` / `grd:homework` — the
  same per-student answers, computed for the session's selected child.

## Isolation rules (test-enforced)

- A student's answers contain only their own rows: the student id is read
  from the verified directory record, so there is no input path that names
  another student.
- A guardian's child tap is validated against the directory record's
  `childrenIds` on every tap: a forged `grd:child:<other-student>` is
  rejected (`guardian_child_rejected`), binds nothing, and leaves the
  current selection untouched. Capability taps with no child selected
  return the picker — never data.
- Grades/homework come from the optional `MisterExtras` dataset
  interface; adapters that cannot supply them (CSV/Supabase demo) simply
  do not implement it and the views show a designed empty state.

## Demo people (invented, test data only)

| Person | Phone (canonical) | Roles | Linked records |
|---|---|---|---|
| مستر أحمد سامي | 201001234567 | teacher + guardian | teaches; guardian of s3 |
| أحمد سمير | 201011110001 | student | s1 |
| يوسف عادل | 201011110003 | student | s3 |
| سامح سمير | 201011110101 | guardian | s1 |
| محمود حسن | 201011110102 | guardian | s4, s5 |

Demo grades and homework live in `mister/data.ts` (fake, like the rest of
the demo dataset).

## Wiring

- WhatsApp: `WhatsAppMisterBot` with `people: new DemoPeopleDirectory()`
  (`whatsapp/run.ts` default build).
- Telegram: `TelegramMisterBot` with `people`, via `buildMister(..., { people })`
  (`telegram/run.ts`, `MISTER_TELEGRAM_IDENTITY=1` build).
- Omitting `people` keeps the previous teacher-only behavior bit-for-bit
  (all pre-existing tests pass unchanged).

## Not live yet (owner steps, unchanged)

Same list as INTERACTIVE.md: the Telegram bot token from the vault,
the WhatsApp platform number + Meta setup, a real people directory backed
by the app's teacher/student/guardian phone data, and live verification
against the real APIs. Nothing in this build touches real data.
