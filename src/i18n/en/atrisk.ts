/**
 * قاموس الإنجليزية (MR-D65) — مرآة بنيوية لقاموس العربية:
 * نفس المفاتيح حرفياً (بوابة التكافؤ في scripts/check-i18n.mjs
 * والاختبارات تثبّت ذلك). المصدر: ملف ARB الإنجليزي للموبايل
 * حيث وُجد المقابل، وترجمة بنفس سجلّه لباقي المفاتيح.
 */

export const atrisk = {
  cardTitle: "At risk of leaving",
  cardHint: "Follow up early — keeping a student costs far less than gaining a new one.",
  reasonAbsence: "Absent {sessions} in a row",
  reasonOverdue: "Overdue {span} — {amount}",
  sessions: { one: "{count} session", other: "{count} sessions" },
  monthsSpan: { one: "{count} month", other: "{count} months" },
  pageIntroPre: "An active student who missed ",
  pageIntroAbsence: "3 sessions in a row",
  pageIntroMid: " or has a subscription",
  pageIntroOverdue: "overdue for two months or more",
  pageIntroPost: " — the list builds itself from attendance and invoices, and one early follow-up can save their subscription.",
  pageIntroAssistantNote: " (Arrears reasons are shown to the account owner only.)",
  pageFollowedUpToast: "Followed up — they will only reappear if a new risk reason occurs",
  pageFollowUpErrorToast: "Sorry, recording the follow-up failed — please try again",
  pageEmptyTitle: "No students at risk of leaving",
  pageEmptyHint: "All active students attend regularly and there are no old arrears — the list will appear here on its own as soon as someone needs follow-up.",
  pageWhatsappBtn: "WhatsApp follow-up",
  pageNoWhatsapp: "No valid guardian WhatsApp number",
  pageStudentFileBtn: "Student file",
  pageFollowedUpBtn: "Followed up",
  pageFollowingUp: "Saving…",
  pageReasonGroup: " — {name}",
  apiGroupFallback: "their group",
  apiDefaultCentre: "the centre",
  apiWaGreeting: "Hello {guardian}, this is {centre}.",
  apiWaAbsence: "We're checking in on {name}: they missed {sessions} in a row in group {group}, and we'd like to make sure there's no problem and that we can help in any way.",
  apiWaOverdue: "We'd like to remind you that {name} has an overdue subscription ({span}) of {amount} — thank you for your cooperation in paying as soon as possible.",
  apiWaClosing: "Thank you for following up, and we're always happy to hear from you.",
}
