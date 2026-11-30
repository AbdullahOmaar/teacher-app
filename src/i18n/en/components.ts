/**
 * قاموس الإنجليزية (MR-D65) — مرآة بنيوية لقاموس العربية:
 * نفس المفاتيح حرفياً (بوابة التكافؤ في scripts/check-i18n.mjs
 * والاختبارات تثبّت ذلك). المصدر: ملف ARB الإنجليزي للموبايل
 * حيث وُجد المقابل، وترجمة بنفس سجلّه لباقي المفاتيح.
 */

export const components = {
  pushSubscribedToast: "Done — push notifications are enabled on this device.",
  pushSubscribeError: "Something went wrong while enabling — try again.",
  pushUnsubscribedToast: "Push notifications have been turned off on this device.",
  pushUnsubscribeError: "Something went wrong while turning off — try again.",
  pushTitle: "Push notifications on this device",
  pushDescription: "Enable notifications to get alerts for arrivals and departures, payment approvals, and exam results as soon as they happen — even while the portal is closed.",
  pushChecking: "Checking notification status…",
  pushCheckFailed: "Could not check notification status on this device — the browser's notification service isn't ready or the check took too long.",
  pushRetryCheck: "Check again",
  pushIosTitle: "On iPhone, notifications only work if the portal is installed:",
  pushIosStep1: "Tap the Share button in Safari.",
  pushIosStep2: "Choose “Add to Home Screen”.",
  pushIosStep3: "Open the portal from the new icon (iOS 16.4 or later) and enable notifications from here.",
  pushUnsupported: "This browser doesn't support Push notifications — try a modern browser like Chrome.",
  pushUnconfigured: "Push notifications are not set up in this version of the app yet.",
  pushDenied: "Notification permission is denied for this site — enable it in your browser's notification settings for the site, then refresh the page.",
  pushEnabledBanner: "Push notifications are enabled on this device.",
  pushStopping: "Turning off…",
  pushStop: "Turn off notifications on this device",
  pushStarting: "Enabling…",
  pushStart: "Enable push notifications",
  logoTitle: "Mister",
  avatarFallback: "?",
  dangerTypeNameLabel: "To confirm, type the full name “{entityName}”",
  dangerExecuting: "Executing…",
  dangerCancel: "No, cancel",
}
