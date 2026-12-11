/**
 * English mirror of the legal pages dictionary (structural parity with
 * ../ar/legal.ts — the i18n gate enforces identical keys). Text is the
 * owner-approved wording of 11 December 2026, copied verbatim.
 */
export const legal = {
  privacy: {
    title: 'Privacy policy',
    subtitle: 'What we collect, who sees it, and how it gets deleted.',
    back: 'Back to sign in',
    contactLabel: 'Contact:',
    updated: '— last updated: 11 December 2026.',

    s1t: 'What we collect',
    s1p: 'Two kinds of data: your account data, and the work data you enter yourself.',
    s1b1: 'Teacher account: the display name you type, your email address, your phone number (if you add one), and your username.',
    s1b2: 'Your work data: groups, student names, grades, schools, phone numbers and level notes, guardian name and phone, sessions, attendance, enrolments, invoices and payments, assessments and exams.',
    s1b3: 'Operational data: an activity log inside your account (who did what, when) so you can review changes, and page performance measurements (load speed) so we can fix slowness.',
    s1b4: 'Browser push: if you enable notifications we store the push endpoint and its encrypted keys, only to deliver the notification.',
    s1p2: 'We do not collect card payment data, and there is no advertising tracking inside the app.',

    s2t: 'Who can see what',
    s2b1: 'You (the teacher who owns the account): all data in your account.',
    s2b2: 'Assistants you add yourself: only within the permissions you set for each one (for example students or invoices).',
    s2b3: "Guardians: only their own child's data, only within what you enable in the portal, through a temporary link/code that expires.",
    s2b4: 'Students: their own portal, within what you enable.',
    s2b5: 'Platform administration: limited administrative access for support, account activation and error review — not to browse your day-to-day work.',
    s2p: "We do not sell your data or share it with any third party for advertising, and we do not use your students' data for anything other than running your account.",

    s3t: 'Where the data lives',
    s3b1: 'Database and authentication: Supabase (hosted Postgres).',
    s3b2: 'App front end: Cloudflare Pages.',
    s3b3: 'Email and WhatsApp messages: an email provider and a WhatsApp provider, which see only the recipient address/number and the message text.',
    s3b4: "Browser push: your browser's push service (Web Push).",
    s3p: 'The database hosting region will be fixed before launch and written here at that point.',

    s4t: 'Retention and deletion',
    s4b1: 'Your data is kept while your account is active.',
    s4b2: 'If you delete your account: sign-in stops immediately and your data disappears from the app, but it is kept for 30 days (a window to reverse it through platform administration), then permanently erased.',
    s4b3: 'You can delete a student, group or invoice yourself from the app at any time.',

    s5t: 'Your rights',
    s5b1: 'Edit your account data from settings.',
    s5b2: 'Export your data: settings include CSV export of your tables (students, groups, sessions, attendance, invoices, payments).',
    s5b3: 'Delete your account yourself from settings (soft delete for 30 days as above).',
    s5b4: 'Any other request (a copy of your data, correction, earlier permanent deletion): contact support from inside the app.',
    contactValue: 'from inside the app',

    s6t: 'Student and guardian data',
    s6p: "Student data is entered by the teacher (or the guardian) to run the account. A guardian can see their child's data through the guardian portal using the link the teacher sends. If a guardian wants their child's data removed, they contact the teacher who owns the account, and we help carry it out if needed.",

    s7t: 'Security',
    s7p: "Access to each teacher's data is protected by a signed-in session, and the database has row-level security enabled so one teacher cannot read another teacher's data. Passwords are not stored in plain text with us; authentication runs through Supabase Auth.",

    s8t: 'Changes to this policy',
    s8p: 'If we change something material here, we will say so inside the app before it takes effect. The last updated date is below.',
  },
}
