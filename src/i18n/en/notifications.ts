/**
 * قاموس الإنجليزية (MR-D65) — مرآة بنيوية لقاموس العربية:
 * نفس المفاتيح حرفياً (بوابة التكافؤ في scripts/check-i18n.mjs
 * والاختبارات تثبّت ذلك). المصدر: ملف ARB الإنجليزي للموبايل
 * حيث وُجد المقابل، وترجمة بنفس سجلّه لباقي المفاتيح.
 */

export const notifications = {
  section: {
    att: "Today's attendance not recorded yet",
    absence: "Repeated absence",
    prepaid: "Packages about to run out",
    fin: "Payment arrears",
    proof: "Payment proofs awaiting review",
    grade: "Low grades",
    backup: "Backup",
  },
  alert: {
    attText: "{group}: {count} students whose attendance hasn't been recorded yet",
    attDetail: "Today's session · at {time} · {minutes} minutes",
    absenceText: "{name} was absent {count} times in the last {days} days",
    absenceDetail: "Repeated absence — worth following up with the guardian",
    absenceWa: "Hello {guardian}, we notice that student {name} has been repeatedly absent — they missed {count} times in the last {days} days. Please follow up with us, and thank you.",
    prepaidDepleted: "{group} — the {name} package has run out",
    prepaidDepletedWa: "Hello {guardian}, we'd like to remind you that student {name}'s package in group {group} has finished, and we need to renew it before the next session, God willing.",
    prepaidLowWa: "Hello {guardian}, we'd like to remind you that student {name}'s package in group {group} has only {left} sessions left.",
    prepaidSummary: "{count} students whose packages are about to run out in {group}",
    prepaidSummaryDetail: "They have ≤ 25% of their packages left — open the details to remind each guardian",
    finText: "{name} owes {amount}",
    finDetail: "{count} unpaid invoices · oldest {month}",
    finWa: "Hello {guardian}, we'd like to remind you of an amount due for student {name} of {amount}. Please pay as soon as possible, and thank you.",
    gradeText: "{count} students below 50% in {title}",
    gradeLine: "{name}: {score} out of {max}",
    proofText: "You have {count} payment proofs awaiting review",
    proofDetail: "Review the screenshots and approve them to turn them into recorded payments — from the \"Payment proofs under review\" section on the Invoices screen",
    backupText: "No backup for more than 30 days",
    genericReminder: "Hello, we'd like to remind you that there's a due subscription that hasn't been paid yet. Please pay as soon as possible, and thank you for your cooperation.",
  },
  page: {
    waDefault: "WhatsApp",
    waReminder: "WhatsApp reminder",
    sendGrade: "Send grade",
    noGuardianPhone: "No guardian number",
    hideDetails: "Hide details",
    showInvoices: "Show due invoices ({count})",
    showStudents: "Show students ({count})",
    showLess: "Show less",
    showAll: "Show all ({count})",
    emptyTitle: "No alerts right now",
    emptyHint: "Everything's fine: attendance is recorded, and there are no arrears, packages running out, or low grades needing follow-up.",
    summaryTitle: "You have {count} alerts",
    summaryQuiet: "No urgent alerts",
    definitions: "Quick definitions: \"Payment arrears\" here = any unpaid balance across all months · \"Arrears\" on the Invoices screen = previous months only · \"At risk of leaving\" on Home = repeated absence or arrears extending ≥ 2 months.",
    ownerOnlyNote: "The arrears and backup sections are financial and are shown to the owner only.",
    overdueActionsTitle: "Arrears actions",
    overdueActionsBody: "{count} students have amounts due — copy the list or the general reminder and send it as suits you.",
    copyOverdueList: "Copy arrears list",
    copyGenericReminder: "Copy general reminder",
    copiedGenericReminder: "General reminder copied",
    prepaidMemberLeft: "{left} of {prepaid} sessions left",
    gradeMemberScore: "{score} out of {max} ({pct}%)",
  },
}
