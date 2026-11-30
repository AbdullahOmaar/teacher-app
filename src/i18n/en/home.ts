/**
 * قاموس الإنجليزية (MR-D65) — مرآة بنيوية لقاموس العربية:
 * نفس المفاتيح حرفياً (بوابة التكافؤ في scripts/check-i18n.mjs
 * والاختبارات تثبّت ذلك). المصدر: ملف ARB الإنجليزي للموبايل
 * حيث وُجد المقابل، وترجمة بنفس سجلّه لباقي المفاتيح.
 */

export const home = {
  welcome: {
    morning: "Good morning! Ready to organize our day?",
    evening: "Good evening! Shall we see today’s harvest?",
    teacherFallback: "Our teacher",
    subtitle: "Duffy is ready to help you today — your day organized from the first session to the last receipt.",
    hide: "Hide Duffy’s greeting today",
  },
  quick: {
    newStudent: "New student",
    groups: "Groups",
    attendance: "Attendance",
    schedule: "Schedule",
  },
  startHere: {
    title: "Start here — steps and you are working",
    hide: "Hide the getting started card permanently",
    step1: "Create your first group and set its schedule and payment system",
    step2: "Add your students and enrol them in the group",
    step3: "Record your first session attendance",
    step4: "Enable your optional channels (WhatsApp from your number, or the assistant key)",
    note: "This card disappears on its own as soon as you finish all the steps.",
  },
  hero: {
    nextSession: "Next session",
    today: "Today",
    tomorrow: "Tomorrow",
    atTime: "At {time}",
    minutes: "{minutes} minutes",
    recordAttendance: "Record attendance",
    thanksToday: "Thank you for your hard work today",
    enjoyDay: "Enjoy your day",
    noSessionsYet: "No sessions scheduled today or tomorrow — sessions will appear here once generated from the groups' schedules.",
    doneForToday: "You've finished the scheduled sessions and there's no upcoming session today or tomorrow.",
  },
  kpi: {
    activeStudents: "Active students",
    newStudents: "{count} new students",
    attendanceRate: "This month's attendance rate",
    noAttendance: "No attendance recorded this month",
    attendedOf: "{attended} attended out of {marked} recorded",
    points: "{count} points",
    collectedMonth: "Collected this month",
    todayLine: "Today: {amount}",
    unpaidInvoices: "Unpaid invoices",
    unpaidTotal: "Totalling {amount}",
    noArrears: "No arrears",
    unpaidDefinition: "Any unpaid balance — all months",
    arrearsSplit: "Due this month: {dueCount} ({dueAmount}) · Overdue: {overdueCount} ({overdueAmount})",
    noComparison: "No comparison yet",
    deltaVs: "vs the same days last month",
  },
  proofs: {
    title: "Pending payment proofs",
    count: "{count} proofs",
    hint: "The oldest proof first — review and approve from the Invoices page; approving records a real payment with a receipt.",
  },
  goal: {
    title: "This month's collection goal",
    line: "Collected {collected} of this month's total invoices {total}",
  },
  today: {
    title: "Today's sessions",
    emptyTitle: "No sessions scheduled today",
    emptyHint: "Today's sessions and their attendance status will appear here once generated from the groups' schedules.",
    extra: "Extra",
    moved: "Moved",
    cancelled: "Cancelled",
    noStudents: "No students enrolled",
    done: "Done ({count})",
    mark: "Attendance ({done}/{total})",
    progressError: "Could not load — retry",
  },
  apiMinutes: "{mins} minutes",
  apiHourOne: "One hour",
  apiHourTwo: "Two hours",
  apiHours: "{h} hours",
  apiHoursAndMinutes: "{hTxt} and {m} minutes",
  apiAfter: "In {duration}",
  apiStartedAgo: "Started {duration} ago",
  apiFinished: "Finished",
}
