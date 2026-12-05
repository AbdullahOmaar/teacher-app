/**
 * قاموس الإنجليزية (MR-D65) — مرآة بنيوية لقاموس العربية:
 * نفس المفاتيح حرفياً (بوابة التكافؤ في scripts/check-i18n.mjs
 * والاختبارات تثبّت ذلك). المصدر: ملف ARB الإنجليزي للموبايل
 * حيث وُجد المقابل، وترجمة بنفس سجلّه لباقي المفاتيح.
 */

export const homework = {
  toggleTitleDone: "Tap to mark as “Not submitted”",
  futureLockNote: "This session hasn't happened yet — marking opens on the session day.",
  toggleTitleNotDone: "Tap to mark as “Homework submitted”",
  submitted: "Submitted",
  notSubmitted: "Not submitted",
  loadingGroups: "Loading groups…",
  noGroupsTitle: "No groups yet — so no homework to track",
  noGroupsHint: "Create a group and record attendance for its sessions, and homework submission tracking will appear here for each session.",
  upcomingBadge: "Upcoming",
  kindExtra: "Extra",
  kindMoved: "Moved",
  kindCancelled: "Cancelled",
  submittedRate: "{rate}% submitted",
  sessionTime: "At {time}",
  sessionSubmittedSuffix: " · {submitted} of {attended} attendees submitted",
  sessionNoAttendeesSuffix: " · No attendees recorded yet",
  sessionsOf: "Sessions of {name}",
  noSessionsTitle: "No sessions for this group yet",
  noSessionsHint: "Sessions are generated from the group's schedule days — check the schedule or open the Attendance screen to generate the month's sessions.",
  pastOverflow: "Showing the latest {limit} past sessions — for older sessions, open them from the Attendance or Schedule screen.",
  noPastSessions: "No past sessions for this group yet — the first session is still upcoming, and you'll find it under “Upcoming sessions” below.",
  futureTitle: "Upcoming sessions",
  futureOverflow: "Showing the nearest {limit} upcoming sessions — later ones will be generated and appear as their months enter the schedule window.",
  sessionMeta: "{date} · {time} · {minutes} min",
  attendedLabel: "Attendees",
  deliveryRate: "Submission rate {rate}%",
  openAttendance: "Open attendance",
  cancelledBanner: "This session is cancelled — homework tracking is locked, just like attendance. Restore the session from the Attendance screen first.",
  noStudentsTitle: "No active students are enrolled in this group",
  noStudentsHint: "Enroll students in the group from their profiles or the group page, and they'll appear here to track their homework.",
  noAttendeesTitle: "No attendees recorded in this session yet",
  noAttendeesHint: "Homework tracking is calculated for attendees — record attendance first from the Attendance screen and both lists will appear here.",
  submittedSection: "Submitted homework ({count})",
  pendingSection: "Not submitted yet ({count})",
  othersSection: "Outside tracking ({count})",
  othersHint: "Homework is tracked for attendees mainly — these are not counted in the session counters.",
  absentBadge: "Absent",
  noAttendanceStatus: "No attendance status",
}
