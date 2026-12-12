import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/l10n/app_localizations.dart';

/// دوال تسمية أدمن المنصة النقية — عقود §9-4 v3.9.
/// مرآة `platform-admin/labels.ts` + `announcements.ts` +
/// `devices.ts` (`deviceLabelText`) + `PlatformAdminPage.tsx`
/// (`auditActionLabel`): مفاتيح i18n حرفية في كل فرع (لا بناء
/// ديناميكي لأسماء المفاتيح أبدًا). كل دالة تأخذ `AppLocalizations`
/// معاملًا (نمط `lib/core/ui/format.dart`).

String planLabel(AppLocalizations l10n, String? slug) {
  switch (slug) {
    case 'basic':
      return l10n.platform_admin_plan_basic;
    case 'pro':
      return l10n.platform_admin_plan_pro;
    case 'pilot':
      return l10n.platform_admin_plan_pilot;
    case 'trial':
      return l10n.platform_admin_plan_trial;
    case 'free':
      return l10n.platform_admin_plan_free;
    case 'center':
      return l10n.platform_admin_plan_center;
    default:
      return l10n.platform_admin_no_plan;
  }
}

/// اسم خيار باقة التفعيل (3A-956) — تجربة البرو خيار قائم بذاته.
String activationChoiceLabel(
  AppLocalizations l10n,
  ActivationChoice choice,
) {
  switch (choice) {
    case ActivationChoice.free:
      return l10n.platform_admin_plan_free;
    case ActivationChoice.pro:
      return l10n.platform_admin_plan_pro;
    case ActivationChoice.center:
      return l10n.platform_admin_plan_center;
    case ActivationChoice.proTrial:
      return l10n.platform_admin_plan_pro_trial;
  }
}

String featureKeyLabel(AppLocalizations l10n, FeatureKey key) {
  switch (key) {
    case FeatureKey.whatsappAuto:
      return l10n.platform_admin_feature_whatsapp_auto;
    case FeatureKey.aiAssistant:
      return l10n.platform_admin_feature_ai_assistant;
    case FeatureKey.teamAccounts:
      return l10n.platform_admin_feature_team_accounts;
    case FeatureKey.onlinePayments:
      return l10n.platform_admin_feature_online_payments;
    case FeatureKey.personalPage:
      return l10n.platform_admin_feature_personal_page;
    case FeatureKey.verificationRequired:
      return l10n.platform_admin_feature_verification_required;
    case FeatureKey.verificationChannelEmail:
      return l10n.platform_admin_feature_verification_channel_email;
    case FeatureKey.verificationChannelWhatsapp:
      return l10n.platform_admin_feature_verification_channel_whatsapp;
    case FeatureKey.verificationChannelSms:
      return l10n.platform_admin_feature_verification_channel_sms;
    case FeatureKey.confirmationRequired:
      return l10n.platform_admin_feature_confirmation_required;
  }
}

/// اسم عرض مفتاح سجل صفحة/فيتشر (0100).
/// ملاحظة حرفية من الويب: `personal_page` يرجع مفتاح الخاصية
/// (`featurePersonalPage`) لا مفتاح الصفحة — لا «تصحيح» هنا.
String pageFeatureKeyLabel(AppLocalizations l10n, PageFeatureKey key) {
  switch (key) {
    case PageFeatureKey.home:
      return l10n.platform_admin_page_feature_home;
    case PageFeatureKey.attendance:
      return l10n.platform_admin_page_feature_attendance;
    case PageFeatureKey.students:
      return l10n.platform_admin_page_feature_students;
    case PageFeatureKey.groups:
      return l10n.platform_admin_page_feature_groups;
    case PageFeatureKey.schedule:
      return l10n.platform_admin_page_feature_schedule;
    case PageFeatureKey.homework:
      return l10n.platform_admin_page_feature_homework;
    case PageFeatureKey.grades:
      return l10n.platform_admin_page_feature_grades;
    case PageFeatureKey.invoices:
      return l10n.platform_admin_page_feature_invoices;
    case PageFeatureKey.money:
      return l10n.platform_admin_page_feature_money;
    case PageFeatureKey.analytics:
      return l10n.platform_admin_page_feature_analytics;
    case PageFeatureKey.atRisk:
      return l10n.platform_admin_page_feature_at_risk;
    case PageFeatureKey.activityLog:
      return l10n.platform_admin_page_feature_activity_log;
    case PageFeatureKey.aiAssistant:
      return l10n.platform_admin_page_feature_assistant;
    case PageFeatureKey.portalLinks:
      return l10n.platform_admin_page_feature_portal_links;
    case PageFeatureKey.notifications:
      return l10n.platform_admin_page_feature_notifications;
    case PageFeatureKey.announcements:
      return l10n.platform_admin_page_feature_announcements;
    case PageFeatureKey.personalPage:
      return l10n.platform_admin_feature_personal_page;
    case PageFeatureKey.bookingPage:
      return l10n.platform_admin_page_feature_booking_page;
    case PageFeatureKey.export:
      return l10n.platform_admin_page_feature_export;
    case PageFeatureKey.backup:
      return l10n.platform_admin_page_feature_backup;
    case PageFeatureKey.feedback:
      return l10n.platform_admin_page_feature_feedback;
    case PageFeatureKey.support:
      return l10n.platform_admin_page_feature_support;
    case PageFeatureKey.teamAccounts:
      return l10n.platform_admin_page_feature_team;
    case PageFeatureKey.multiCentre:
      return l10n.platform_admin_page_feature_multi_centre;
    case PageFeatureKey.whatsappSettings:
      return l10n.platform_admin_page_feature_whatsapp_settings;
  }
}

/// اسم عرض حالة فيتشر ثلاثية (0100).
String featureStateLabel(AppLocalizations l10n, FeatureStateValue state) {
  switch (state) {
    case FeatureStateValue.working:
      return l10n.platform_admin_plan_state_working;
    case FeatureStateValue.planLocked:
      return l10n.platform_admin_plan_state_plan_locked;
    case FeatureStateValue.hidden:
      return l10n.platform_admin_plan_state_hidden;
  }
}

/// اسم عرض مفتاح إعداد (0063 — النوع 'setting').
String settingKeyLabel(AppLocalizations l10n, SettingKey key) {
  switch (key) {
    case SettingKey.confirmationChannel:
      return l10n.platform_admin_setting_confirmation_channel;
  }
}

/// اسم عرض قناة التأكيد الواحدة (تصحيح المالك 17:19).
String confirmationChannelLabel(
  AppLocalizations l10n,
  ConfirmationChannel channel,
) {
  switch (channel) {
    case ConfirmationChannel.mobile:
      return l10n.platform_admin_confirmation_channel_mobile;
    case ConfirmationChannel.whatsapp:
      return l10n.platform_admin_confirmation_channel_whatsapp;
    case ConfirmationChannel.email:
      return l10n.platform_admin_confirmation_channel_email;
  }
}

/// هل القيمة قناة تأكيد صالحة؟
bool isConfirmationChannelValue(String value) =>
    ConfirmationChannel.fromWire(value) != null;

String limitKeyLabel(AppLocalizations l10n, LimitKey key) {
  switch (key) {
    case LimitKey.maxStudents:
      return l10n.platform_admin_limit_max_students;
    case LimitKey.maxMessagesMonth:
      return l10n.platform_admin_limit_max_messages_month;
    case LimitKey.maxStorageMb:
      return l10n.platform_admin_limit_max_storage_mb;
    case LimitKey.maxTeamMembers:
      return l10n.platform_admin_limit_max_team_members;
    case LimitKey.maxAiMessagesMonth:
      return l10n.platform_admin_limit_max_ai_messages_month;
  }
}

/// اسم عرض أي مفتاح تجاوز (خاصية أو حد أو إعداد) — المجهول يرجع كما هو.
String overrideKeyLabel(
  AppLocalizations l10n,
  OverrideKind kind,
  String key,
) {
  if (kind == OverrideKind.feature) {
    final featureKey = FeatureKey.fromWire(key);
    if (featureKey != null) return featureKeyLabel(l10n, featureKey);
    // مفاتيح سجل الصفحات (0100) تجاوزات فردية مشروعة بنفس النوع.
    final pageKey = PageFeatureKey.fromWire(key);
    if (pageKey != null) return pageFeatureKeyLabel(l10n, pageKey);
    return key;
  }
  if (kind == OverrideKind.setting) {
    final settingKey = SettingKey.fromWire(key);
    return settingKey != null ? settingKeyLabel(l10n, settingKey) : key;
  }
  final limitKey = LimitKey.fromWire(key);
  return limitKey != null ? limitKeyLabel(l10n, limitKey) : key;
}

/// اسم عرض نوع الإعلان — المجهول ⇒ general.
String announcementKindLabel(AppLocalizations l10n, String kind) {
  switch (kind) {
    case 'update':
      return l10n.platform_admin_announcement_kind_update;
    case 'maintenance':
      return l10n.platform_admin_announcement_kind_maintenance;
    default:
      return l10n.platform_admin_announcement_kind_general;
  }
}

/// اسم عرض حالة التذكرة — المجهول ⇒ new.
String ticketStatusLabel(AppLocalizations l10n, String status) {
  switch (status) {
    case 'new':
      return l10n.platform_admin_ticket_status_new;
    case 'in_progress':
      return l10n.platform_admin_ticket_status_in_progress;
    case 'waiting_teacher':
      return l10n.platform_admin_ticket_status_waiting_teacher;
    case 'closed':
      return l10n.platform_admin_ticket_status_closed;
    default:
      return l10n.platform_admin_ticket_status_new;
  }
}

/// تسمية فعل التدقيق — الفعل المجهول يظهر كما هو بلا اختراع.
String auditActionLabel(AppLocalizations l10n, String action) {
  switch (action) {
    case 'override_set':
      return l10n.platform_admin_audit_action_override_set;
    case 'override_revoked':
      return l10n.platform_admin_audit_action_override_revoked;
    case 'account_activated':
      return l10n.platform_admin_audit_action_account_activated;
    case 'account_deactivated':
      return l10n.platform_admin_audit_action_account_deactivated;
    case 'subscription_plan_changed':
      return l10n.platform_admin_audit_action_subscription_plan_changed;
    case 'trial_extended':
      return l10n.platform_admin_audit_action_trial_extended;
    case 'allowlist_added':
      return l10n.platform_admin_audit_action_allowlist_added;
    case 'allowlist_removed':
      return l10n.platform_admin_audit_action_allowlist_removed;
    case 'registration_open_changed':
      return l10n.platform_admin_audit_action_registration_open_changed;
    case 'admin_granted':
      return l10n.platform_admin_audit_action_admin_granted;
    case 'admin_revoked':
      return l10n.platform_admin_audit_action_admin_revoked;
    case 'whatsapp_number_changed':
      return l10n.platform_admin_audit_action_whatsapp_number_changed;
    case 'whatsapp_centre_settings_changed':
      return l10n
          .platform_admin_audit_action_whatsapp_centre_settings_changed;
    default:
      return action;
  }
}

/// ترجمة التسمية المخزنة للجهاز للعرض — رمز مجهول يظهر خاماً كما هو.
/// التسمية المخزنة `"browser / os"` برمزين إنجليزيين ثابتين؛ غير
/// الرمزين بالظبط ⇒ التسمية الخام كما هي.
String deviceLabelText(AppLocalizations l10n, String label) {
  final parts = label.split(' / ');
  if (parts.length != 2) return label;
  final browser = parts[0];
  final os = parts[1];
  final browserText = switch (browser) {
    'chrome' => l10n.platform_admin_device_browser_chrome,
    'firefox' => l10n.platform_admin_device_browser_firefox,
    'safari' => l10n.platform_admin_device_browser_safari,
    'edge' => l10n.platform_admin_device_browser_edge,
    'chromium' => l10n.platform_admin_device_browser_chromium,
    _ => browser,
  };
  final osText = switch (os) {
    'windows' => l10n.platform_admin_device_os_windows,
    'macos' => l10n.platform_admin_device_os_macos,
    'ios' => l10n.platform_admin_device_os_ios,
    'android' => l10n.platform_admin_device_os_android,
    'linux' => l10n.platform_admin_device_os_linux,
    'chromeos' => l10n.platform_admin_device_os_chromeos,
    _ => os,
  };
  return '$browserText — $osText';
}
