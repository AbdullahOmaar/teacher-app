/// تعدادات أدمن المنصة + قوائم المفاتيح الثابتة — عقود §9-4 v3.9.
///
/// كل تعداد يحمل قيمته السلكية (`wire`) حرفيًا كما في الويب
/// (`platform-admin/*.ts`)؛ `fromWire` يرجع null للمجهول (لا رمي).
/// المفاتيح الطويلة (`ai_assistant`/`team_accounts`) هي تهجئة العميل
/// حرفيًا — الإصلاح 0101 على مسار الويب (العقد §9-4).
library;

/// باقات المنصة الست — ثابتة بقيد `plans.slug` في 0058.
enum PlanSlug {
  trial('trial'),
  basic('basic'),
  pro('pro'),
  pilot('pilot'),
  free('free'),
  center('center');

  const PlanSlug(this.wire);
  final String wire;

  static PlanSlug? fromWire(String? value) {
    if (value == null) return null;
    for (final s in PlanSlug.values) {
      if (s.wire == value) return s;
    }
    return null;
  }
}

/// خيارات باقة التفعيل الأربعة بقرار المالك — تجربة البرو خيار مستقل.
enum ActivationChoice {
  free('free'),
  pro('pro'),
  center('center'),
  proTrial('pro_trial');

  const ActivationChoice(this.wire);
  final String wire;

  static ActivationChoice? fromWire(String? value) {
    for (final c in ActivationChoice.values) {
      if (c.wire == value) return c;
    }
    return null;
  }
}

/// مدة تجربة البرو بالأيام — ثابت القرار (30 يومًا).
const int proTrialDays = 30;

/// حالات الفيتشر الثلاث — على مستوى الباقة وعلى المستوى العالمي.
enum FeatureStateValue {
  working('working'),
  planLocked('plan_locked'),
  hidden('hidden');

  const FeatureStateValue(this.wire);
  final String wire;

  static FeatureStateValue? fromWire(Object? value) {
    if (value is! String) return null;
    for (final s in FeatureStateValue.values) {
      if (s.wire == value) return s;
    }
    return null;
  }
}

/// مفاتيح سجل الصفحات/الفيتشرز (25) — مرآة سجل عميل الويب.
enum PageFeatureKey {
  home('home'),
  attendance('attendance'),
  students('students'),
  groups('groups'),
  schedule('schedule'),
  homework('homework'),
  grades('grades'),
  invoices('invoices'),
  money('money'),
  analytics('analytics'),
  atRisk('at_risk'),
  activityLog('activity_log'),
  aiAssistant('ai_assistant'),
  portalLinks('portal_links'),
  notifications('notifications'),
  announcements('announcements'),
  personalPage('personal_page'),
  bookingPage('booking_page'),
  export('export'),
  backup('backup'),
  feedback('feedback'),
  support('support'),
  teamAccounts('team_accounts'),
  multiCentre('multi_centre'),
  whatsappSettings('whatsapp_settings');

  const PageFeatureKey(this.wire);
  final String wire;

  static PageFeatureKey? fromWire(Object? value) {
    if (value is! String) return null;
    for (final k in PageFeatureKey.values) {
      if (k.wire == value) return k;
    }
    return null;
  }
}

/// مسودة حالات كاملة لمحرّر واحد — كل مفتاح سجل له حالة صريحة.
typedef FeatureStateDraft = Map<PageFeatureKey, FeatureStateValue>;

/// نوع الإعلان.
enum AnnouncementKind {
  update('update'),
  maintenance('maintenance'),
  general('general');

  const AnnouncementKind(this.wire);
  final String wire;

  static AnnouncementKind fromWire(Object? value) {
    if (value == 'update') return AnnouncementKind.update;
    if (value == 'maintenance') return AnnouncementKind.maintenance;
    return AnnouncementKind.general;
  }
}

const List<AnnouncementKind> announcementKinds = AnnouncementKind.values;

/// حالة التذكرة.
enum TicketStatus {
  newTicket('new'),
  inProgress('in_progress'),
  waitingTeacher('waiting_teacher'),
  closed('closed');

  const TicketStatus(this.wire);
  final String wire;

  static TicketStatus fromWire(Object? value) {
    if (value == 'in_progress') return TicketStatus.inProgress;
    if (value == 'waiting_teacher') return TicketStatus.waitingTeacher;
    if (value == 'closed') return TicketStatus.closed;
    return TicketStatus.newTicket;
  }
}

const List<TicketStatus> ticketStatuses = TicketStatus.values;

/// نوع التجاوز الفردي.
enum OverrideKind {
  feature('feature'),
  limit('limit'),
  setting('setting');

  const OverrideKind(this.wire);
  final String wire;

  static OverrideKind? fromWire(Object? value) {
    if (value is! String) return null;
    for (final k in OverrideKind.values) {
      if (k.wire == value) return k;
    }
    return null;
  }
}

/// مفتاح حد من مفاتيح الباقة (الخمسة).
enum LimitKey {
  maxStudents('max_students'),
  maxMessagesMonth('max_messages_month'),
  maxStorageMb('max_storage_mb'),
  maxTeamMembers('max_team_members'),
  maxAiMessagesMonth('max_ai_messages_month');

  const LimitKey(this.wire);
  final String wire;

  static LimitKey? fromWire(Object? value) {
    if (value is! String) return null;
    for (final k in LimitKey.values) {
      if (k.wire == value) return k;
    }
    return null;
  }
}

/// مفتاح خاصية يضبطه التجاوز الفردي (العشرة).
enum FeatureKey {
  whatsappAuto('whatsapp_auto'),
  aiAssistant('ai_assistant'),
  teamAccounts('team_accounts'),
  onlinePayments('online_payments'),
  personalPage('personal_page'),
  verificationRequired('verification_required'),
  verificationChannelEmail('verification_channel_email'),
  verificationChannelWhatsapp('verification_channel_whatsapp'),
  verificationChannelSms('verification_channel_sms'),
  confirmationRequired('confirmation_required');

  const FeatureKey(this.wire);
  final String wire;

  static FeatureKey? fromWire(Object? value) {
    if (value is! String) return null;
    for (final k in FeatureKey.values) {
      if (k.wire == value) return k;
    }
    return null;
  }
}

/// مفتاح إعداد يضبطه التجاوز الفردي (0063 — النوع 'setting').
enum SettingKey {
  confirmationChannel('confirmation_channel');

  const SettingKey(this.wire);
  final String wire;

  static SettingKey? fromWire(Object? value) {
    if (value is! String) return null;
    for (final k in SettingKey.values) {
      if (k.wire == value) return k;
    }
    return null;
  }
}

/// قناة التأكيد الواحدة (تصحيح المالك 17:19 — قيمة واحدة لا مجموعة).
enum ConfirmationChannel {
  mobile('mobile'),
  whatsapp('whatsapp'),
  email('email');

  const ConfirmationChannel(this.wire);
  final String wire;

  static ConfirmationChannel? fromWire(Object? value) {
    if (value is! String) return null;
    for (final c in ConfirmationChannel.values) {
      if (c.wire == value) return c;
    }
    return null;
  }
}

/// قناة تأكيد (3A-905): المجموعة المفعّلة = اتحاد المفاتيح البوليانية.
enum VerificationChannel {
  email('email'),
  whatsapp('whatsapp'),
  sms('sms');

  const VerificationChannel(this.wire);
  final String wire;

  /// مفتاح الخاصية البوليانية المقابل لكل قناة تأكيد.
  FeatureKey get featureKey => switch (this) {
        VerificationChannel.email => FeatureKey.verificationChannelEmail,
        VerificationChannel.whatsapp =>
          FeatureKey.verificationChannelWhatsapp,
        VerificationChannel.sms => FeatureKey.verificationChannelSms,
      };
}

/// حالة قسم في اللوحة — قرار نقي قابل للاختبار بلا تصيير.
enum PanelSectionState {
  loading('loading'),
  comingSoon('coming-soon'),
  error('error'),
  ready('ready');

  const PanelSectionState(this.wire);
  final String wire;
}

/// حالات بوابة أدمن المنصة — قرار نقي قابل للاختبار بلا تصيير.
enum AdminGateState {
  loading('loading'),
  signedOut('signed-out'),
  denied('denied'),
  allowed('allowed');

  const AdminGateState(this.wire);
  final String wire;
}

/// اتجاه عدّاد الشهر: جديد هذا الشهر مقابل جديد الشهر الماضي.
enum MomChangeDirection {
  up('up'),
  down('down'),
  flat('flat');

  const MomChangeDirection(this.wire);
  final String wire;
}

/// متصفح معروف للعرض — غيره «غير معروف».
enum DeviceBrowser {
  chrome('chrome'),
  firefox('firefox'),
  safari('safari'),
  edge('edge'),
  chromium('chromium'),
  unknown('unknown');

  const DeviceBrowser(this.wire);
  final String wire;
}

/// نظام تشغيل معروف للعرض — غيره «غير معروف».
enum DeviceOs {
  windows('windows'),
  macos('macos'),
  ios('ios'),
  android('android'),
  linux('linux'),
  chromeos('chromeos'),
  unknown('unknown');

  const DeviceOs(this.wire);
  final String wire;
}

/// حقل استيراد قائمة السماح.
enum AllowlistImportField {
  email('email'),
  phone('phone'),
  note('note');

  const AllowlistImportField(this.wire);
  final String wire;
}

/// نتيجة صف واحد في استيراد قائمة السماح.
enum AllowlistImportRowStatus {
  added('added'),
  duplicate('duplicate'),
  invalid('invalid'),
  failed('failed');

  const AllowlistImportRowStatus(this.wire);
  final String wire;
}

/// سبب رفض صف في استيراد قائمة السماح.
enum AllowlistRowInvalidReason {
  noContact('no-contact'),
  badEmail('bad-email'),
  badPhone('bad-phone');

  const AllowlistRowInvalidReason(this.wire);
  final String wire;
}

/// أفعال تدقيق الأجهزة — نص حر في platform_audit_log (بلا enum مقيّد).
enum DeviceAuditAction {
  deviceNew('device_new'),
  deviceTrusted('device_trusted'),
  deviceRevoked('device_revoked');

  const DeviceAuditAction(this.wire);
  final String wire;
}

/// أفعال تدقيق Excel في platform_audit_log.
enum ExcelAuditAction {
  allowlistImported('allowlist_imported'),
  workspacesExported('workspaces_exported');

  const ExcelAuditAction(this.wire);
  final String wire;
}

/// أفعال الأدمن المعروفة في سجل التدقيق (للمرشّح — أي فعل آخر
/// يظهر كما هو).
const List<String> auditActions = [
  'override_set',
  'override_revoked',
  'account_activated',
  'account_deactivated',
  'subscription_plan_changed',
  'trial_extended',
  'allowlist_added',
  'allowlist_removed',
  'registration_open_changed',
  'admin_granted',
  'admin_revoked',
  'whatsapp_number_changed',
  'whatsapp_centre_settings_changed',
];
