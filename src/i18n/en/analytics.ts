/**
 * قاموس الإنجليزية (MR-D65) — مرآة بنيوية لقاموس العربية:
 * نفس المفاتيح حرفياً (بوابة التكافؤ في scripts/check-i18n.mjs
 * والاختبارات تثبّت ذلك). المصدر: ملف ARB الإنجليزي للموبايل
 * حيث وُجد المقابل، وترجمة بنفس سجلّه لباقي المفاتيح.
 */

export const analytics = {
  rangeAria: "Analytics range",
  range3: "3 months",
  range6: "6 months",
  range12: "12 months",
  ownerOnlyTitle: "Analytics are for the owner only",
  ownerOnlyBody: "Assistant accounts have no financial permissions — analytics show collections and arrears, which are sections hidden from assistants, just like the Expenses and Profits screens.",
  errorUnknown: "Unknown problem",
  emptyTitle: "No data to analyze yet",
  emptyHint: "As soon as you add students and record attendance and payments, charts for collections, attendance, arrears, and student growth will appear here.",
  insightsTitle: "Top 3 insights",
  insightOverduePre: "Highest arrears in group",
  insightOverduePost: ": {amount} currently unpaid (current balances — all months).",
  insightChange: "Biggest change in collections: {to} {dir} {pct}% vs {from} ({delta}).",
  changeUp: "up",
  changeDown: "down",
  insightAbsencePre: "Most absences: group",
  insightAbsencePost: "({count} absences in the range)",
  insightAbsenceStudent: " — and the top student: {name} ({count} times)",
  kpiCollectedRange: "Collections over the last {range} months",
  kpiAvgAttendance: "Average attendance in the range",
  kpiCurrentOverdue: "Current arrears (all months)",
  kpiActiveNow: "Active students now",
  chartCollectedTitle: "Monthly collections",
  chartCollectedHint: "Total payments recorded each month (from the monthly profits summary).",
  chartAttendanceTitle: "Monthly attendance rate",
  chartAttendanceHint: "Attendees (present/late/excused) out of total records in the month's sessions — a month with no records shows a gap, not zero.",
  chartOverdueTitle: "Arrears over months",
  chartOverdueHint: "Current arrears now, broken down by their invoices' due month — invoices older than the range count only in the top card total.",
  chartGrowthTitle: "Student growth",
  chartGrowthHint: "Bars: new students each month. Line: cumulative total students through the end of the month.",
  chartNoRecords: "No records",
  chartCollectedName: "Collections",
  chartAttendanceName: "Attendance rate",
  chartOverdueName: "Due arrears",
  chartNewStudentsName: "New students",
  chartCumulativeName: "Cumulative total",
  fallbackStudent: "Student",
}
