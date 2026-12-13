import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/plan/domain/models/plan_limits.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_core_models.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_excel_models.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_panel_models.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_support_models.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_excel.dart'
    as excel;
import 'package:mister/features/platform_admin/domain/platform_admin_whatsapp.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_team.dart';

/// ريبو أدمن المنصة — عقود §9-4 v3.9 (F3-T6).
///
/// غياب البيانات = حالة «قريبًا» مصممة (`null` شرعي) — لا قيم
/// مخترعة؛ وغياب الـRPC/الجدول ⇒ null (القسم يُخفى بأدب) لا انهيار؛
/// وأفعال الكتابة بلا رجوع متسامح عمدًا (غياب الدالة يفشل بخطأ
/// مصمم — `common_schema_missing`)؛ وكل فعل كتابي يكتب سطر تدقيق
/// خادميًا؛ و`logAudit` best-effort (الفشل يُبتلع).
abstract interface class PlatformAdminRepository {
  // البوابة
  /// rpc my_platform_admin — مهلة 8s؛ أي فشل/غياب ⇒ denied
  /// (البوابة تفشل مغلقة).
  Future<bool> isPlatformAdmin();

  // نظرة عامة ولوحة
  /// rpc platform_overview — {teachersTotal, teachersActivated,
  /// studentsTotal}؛ المشوّه ⇒ 0.
  Future<PlatformOverview> overview();

  /// rpc platform_dashboard — null عند غياب 0090 ⇒ «قريبًا».
  Future<PlatformDashboard?> dashboard();

  /// rpc platform_indicators — null عند غياب 0061 ⇒ «قريبًا».
  Future<PlatformIndicators?> indicators();

  /// rpc platform_workspaces — null عند غياب 0061 ⇒ «قريبًا».
  Future<List<PlatformWorkspace>?> workspaces();

  // مدرسون: تفعيل وباقة وتجربة وتسجيل
  /// rpc platform_set_account_activated — الإيقاف لا يمسّ البيانات.
  Future<void> setAccountActivated(
    String teacherId,
    bool activated,
    String reason,
  );

  /// rpc platform_set_subscription_plan.
  Future<void> setSubscriptionPlan(
    String teacherId,
    PlanSlug planSlug,
    String? trialEndsAt,
  );

  /// rpc platform_extend_trial — يرجع نهاية التجربة الجديدة.
  Future<String> extendTrial(String teacherId, int days, String reason);

  /// rpc platform_activate_teacher — اعتماد + باقة في فعل واحد موثّق.
  Future<void> activateTeacher(
    String teacherId,
    ActivationChoice choice,
    String reason,
  );

  /// Edge Function admin-register-teacher — ok/email_exists/forbidden/
  /// failed.
  Future<RegisterTeacherResult> registerTeacher(RegisterTeacherInput input);

  // تجاوزات
  /// قراءة مباشرة من account_overrides (سياسة أدمن 0059) —
  /// null عند غياب 0059.
  Future<List<AccountOverrideRow>?> overrides(String teacherId);

  /// rpc set_account_override — kind: feature/limit/setting.
  Future<void> setOverride(OverrideInput input);

  /// rpc revoke_account_override — إنهاء لا حذف.
  Future<void> revokeOverride(String overrideId);

  // استحقاقات: كتالوج خطط وحالات عامة وقوالب
  /// قراءة plans + عدّ المشتركين من المؤشرات — null عند غياب 0100.
  Future<List<PlanDefinition>?> plansAdmin();

  /// قراءة feature_states — null عند غياب 0100.
  Future<List<GlobalFeatureState>?> globalFeatureStates();

  /// rpc set_plan_features.
  Future<void> setPlanFeatures({
    required PlanSlug planSlug,
    required Map<PageFeatureKey, FeatureStateValue> features,
    required String reason,
  });

  /// rpc set_plan_limits.
  Future<void> setPlanLimits({
    required PlanSlug planSlug,
    required Map<LimitKey, int?> limits,
    required String reason,
  });

  /// rpc set_feature_state.
  Future<void> setFeatureState({
    required PageFeatureKey featureKey,
    required FeatureStateValue state,
    required String reason,
  });

  /// قراءة role_templates — null عند غياب 0063.
  Future<List<RoleTemplate>?> roleTemplates();

  /// rpc create_role_template — يرجع id.
  Future<String> createRoleTemplate(RoleTemplateInput input);

  /// rpc update_role_template — استبدال كامل — يرجع id.
  Future<String> updateRoleTemplate(RoleTemplateUpdate input);

  /// rpc apply_role_template — يرجع معرّفات التجاوزات المكتوبة.
  Future<List<String>?> applyRoleTemplate({
    required String templateId,
    required String teacherId,
    required String reason,
    String? expiresAt,
  });

  // تدقيق
  /// rpc platform_audit_log_list — {total, rows} — null عند غياب 0066.
  Future<AuditLogPage?> auditLog({
    required int limit,
    required int offset,
    String? teacherId,
    String? action,
  });

  /// rpc log_platform_audit — best-effort: الفشل يُبتلع عمدًا.
  Future<void> logAudit(String action, [Map<String, Object?>? details]);

  // قائمة سماح وقفل تسجيل
  /// قراءة teacher_allowlist — null عند غياب 0057.
  Future<List<AllowlistEntry>?> allowlist();

  /// rpc platform_allowlist_add — بريد و/أو هاتف (واحد على الأقل).
  Future<void> addAllowlistEntry({
    required String email,
    required String phone,
    required String note,
  });

  /// rpc platform_allowlist_remove — التعديل = حذف + إدراج
  /// (لا سياسة UPDATE).
  Future<void> removeAllowlistEntry(String id);

  /// قراءة platform_settings — للعرض فقط — null عند غياب
  /// الجدول/المفتاح.
  Future<bool?> registrationOpen();

  /// rpc platform_set_registration_open — أول مسار موثّق للقلب.
  Future<void> setRegistrationOpen(bool open);

  // إعلانات وتذاكر أدمن
  /// rpc platform_announcements_list — null عند غياب 0065.
  Future<List<PlatformAnnouncement>?> announcementsAdmin();

  /// rpc platform_announcement_publish — إنشاء فقط، يرجع id —
  /// بلا تعديل إعلان في الويب إطلاقًا.
  Future<String> publishAnnouncement({
    required String title,
    required String body,
    required AnnouncementKind kind,
    String? scheduledAt,
  });

  /// rpc platform_announcement_delete — {p_id}.
  Future<void> deleteAnnouncement(String id);

  /// rpc platform_support_tickets — null عند غياب 0065.
  Future<List<AdminTicketRow>?> adminTickets(TicketStatus? status);

  /// rpc set_ticket_status — الخيط والرد مشتركان مع طرف المدرّس
  /// (SupportRepository §9-5).
  Future<void> setTicketStatus(String ticketId, TicketStatus status);

  // أجهزة
  /// بصمة SHA-256 + register_platform_device + تدقيق device_new عند
  /// أول ظهور — null عند التعذّر، غير حاجب.
  Future<({bool isNew})?> ensureCurrentDevice();

  /// rpc register_platform_device — null عند غياب 0068.
  Future<RegisterDeviceResult?> registerCurrentDevice({
    required String hash,
    required String label,
  });

  /// rpc list_platform_devices — null عند غياب 0068.
  Future<List<AdminDevice>?> adminDevices();

  /// rpc trust_platform_device — true عند التوثيق.
  Future<bool> trustDevice(String deviceId);

  /// rpc revoke_platform_device — true عند الحذف — يحذف الصف فقط
  /// ولا يفصل الجلسات.
  Future<bool> revokeDevice(String deviceId);

  /// بصمة الجهاز — هاش فقط، بلا IP وبلا سلسلة وكيل خام.
  Future<({String hash, String label})?> currentDeviceIdentity();

  // حالة نظام
  /// GET /api/health — لا يرمي أبدًا — الفشل = {ok: false} — مهلة 5s.
  Future<HealthProbeResult> checkAppHealth();

  /// platform_overview كمسبار — لا يرمي أبدًا — مهلة 5s.
  Future<HealthProbeResult> checkDbHealth();

  /// قراءة platform_settings last_backup_at — null =
  /// «لسه مش مفعّلة».
  Future<String?> lastBackupAt();

  /// البرودكشن null حتى يُضبط عند الإطلاق؛ الديمو = أصل البيئة؛
  /// الحجز = الأصل + /book.
  SystemLinks systemLinks();

  // واتساب المنصة (0119)
  /// rpc platform_whatsapp_overview — null عند غياب 0119 ⇒ «قريبًا».
  Future<PlatformWhatsappOverview?> whatsappOverview();

  /// rpc platform_whatsapp_set_number — تسجيل/تبديل/مسح رقم
  /// المنصة (الإفراغ الكامل = مسح)؛ موثّق في سجل التدقيق خادميًا.
  Future<void> setPlatformWhatsappNumber({
    required String? displayNumber,
    required String? phoneNumberId,
    required String? wabaId,
    required bool channelEnabled,
  });

  /// rpc platform_whatsapp_set_centre — قناة/سقف سنتر؛ موثّق في
  /// سجل التدقيق خادميًا.
  Future<void> setWhatsappCentreSettings(WhatsappCentreSettingsInput input);
  // فريق أدمن المنصة (0120)
  /// rpc platform_admin_team — null عند غياب 0120 ⇒ «قريبًا».
  /// القائمة من الدالة وحدها (الجدول بلا سياسة عميل).
  Future<List<PlatformAdminMember>?> adminTeam();

  /// rpc platform_admin_grant — منح لحساب مصادقة قائم بالبريد أو
  /// المعرّف، موثّق خادميًا (`admin_granted`) — يرجع معرّف الممنوح.
  /// أخطاء «لا حساب»/«أدمن أصلًا» تخرج AppError بمفتاحي
  /// `platform_admin_team_grant_not_found`/`_already` (تصنيف الرسالة
  /// مرآة الويب)؛ وغيرها خطأ مصمم عام.
  Future<String> grantPlatformAdmin({
    required String emailOrUserId,
    required String note,
  });

  /// rpc platform_admin_revoke — موثّق خادميًا (`admin_revoked`)،
  /// وحارس الأدمن الأخير يرفض قبل أي حذف — خطؤه AppError بمفتاح
  /// `platform_admin_team_revoke_last_error`.
  Future<String> revokePlatformAdmin(String userId);

  // Excel (منطق نقي — بلا انتقاؤ ملفات)
  /// لا يرمي أبدًا — كل صف: مضاف/مكرر/غير صالح/فشل — حدود 5MB/1000 صف.
  /// (العقد يكتبها بلا Future؛ الـFuture هنا إجباري لأن الإدراج
  /// صفًا صفًا يستدعي RPC — نفس الدالة النقية `runAllowlistImport`).
  Future<AllowlistImportSummary> runAllowlistImport(
    ParsedAllowlistFile parsed,
    List<AllowlistEntry> existing,
  );
}

/// وهمي حتمي — لوضع البيانات الوهمية فقط (FakeDatabase).
///
/// الافتراضيات = حالة الديمو الحية في تحضير F3-T6 (§2): `dashboard`
/// null (0090 غائبة)؛ كتابات 0100/0090 تفشل بخطأ مصمم
/// (`common_schema_missing`)؛ وباقي القراءات ببيانات وهمية معقولة.
/// الاستثناء الوحيد: `isPlatformAdmin` افتراضيًا true (حتى تُختبَر
/// شاشات الأدمن في الوضع الوهمي — الديمو الحي يرجع false للمدرس
/// التجريبي لأنه ليس أدمن منصة؛ مرّر `isAdmin: false` لالتقاط
/// مسار الرفض).
class FakePlatformAdminRepository implements PlatformAdminRepository {
  FakePlatformAdminRepository({
    this.isAdmin = true,
    this.isNewDevice = false,
    this.whatsappMissing = false,
    List<PlatformAdminMember>? teamMembers,
    this.teamMissing = false,
    this.grantError,
    this.revokeError,
  }) : _teamMembers = teamMembers == null
            ? null
            : List<PlatformAdminMember>.of(teamMembers);

  final bool isAdmin;
  final bool isNewDevice;

  /// غياب 0119 الوهمي — true ⇒ نظرة واتساب null («قريبًا»).
  final bool whatsappMissing;

  /// نداءات كتابة واتساب الوهمية (للفحص في الاختبارات).
  final List<
      ({
        String? displayNumber,
        String? phoneNumberId,
        String? wabaId,
        bool channelEnabled,
      })> whatsappNumberWrites = [];
  final List<WhatsappCentreSettingsInput> whatsappCentreWrites = [];
  /// فريق الأدمن الوهمي — [teamMissing] = غياب 0120 («قريبًا»)؛
  /// وبلا قائمة ممرّرة = بذرة عضوين (أنت + أدمن ثانٍ) حتى تُختبَر
  /// الشاشة. خطآ المنح/السحب القابلان للحقن لمسارات الرفض المصممة.
  final bool teamMissing;
  final AppError? grantError;
  final AppError? revokeError;
  List<PlatformAdminMember>? _teamMembers;
  bool _teamSeeded = false;

  List<PlatformAdminMember>? get _team {
    if (teamMissing) return null;
    if (!_teamSeeded) {
      _teamSeeded = true;
      _teamMembers ??= [
        const PlatformAdminMember(
          userId: 'admin-self',
          email: 'demo@teacher-app.com',
          createdAt: '2026-11-01T00:00:00Z',
          isSelf: true,
        ),
        const PlatformAdminMember(
          userId: 'admin-2',
          email: 'admin@example.com',
          grantedBy: 'admin-self',
          grantedByEmail: 'demo@teacher-app.com',
          note: 'مساعد إدارة',
          createdAt: '2026-11-20T00:00:00Z',
        ),
      ];
    }
    return _teamMembers;
  }

  /// صفوف استُورِدت عبر `runAllowlistImport` الوهمي (للفحص في الاختبارات).
  final List<AllowlistEntry> importedEntries = [];

  static AppError get _missingMigration =>
      AppError.fromPostgresCode('42883');

  @override
  Future<bool> isPlatformAdmin() async => isAdmin;

  @override
  Future<PlatformOverview> overview() async => const PlatformOverview(
        teachersTotal: 12,
        teachersActivated: 9,
        studentsTotal: 480,
      );

  @override
  Future<PlatformDashboard?> dashboard() async => null;

  @override
  Future<PlatformIndicators?> indicators() async => const PlatformIndicators(
        teachersTotal: 12,
        teachersActivated: 9,
        teachersNew7d: 2,
        teachersNew30d: 5,
        studentsTotal: 480,
        subscriptionsByPlan: {
          PlanSlug.trial: 5,
          PlanSlug.basic: 4,
          PlanSlug.pro: 2,
          PlanSlug.pilot: 1,
          PlanSlug.free: 0,
          PlanSlug.center: 0,
        },
      );

  @override
  Future<List<PlatformWorkspace>?> workspaces() async => [
        const PlatformWorkspace(
          teacherId: 't1',
          displayName: 'مدرس تجريبي',
          handle: 'demo',
          ownerEmail: 'demo@teacher-app.com',
          createdAt: '2026-11-01T00:00:00Z',
          accountActivated: true,
          planSlug: 'trial',
          subscriptionStatus: 'trial',
          trialEndsAt: '2026-12-01T00:00:00Z',
          studentsCount: 42,
          lastActivityAt: '2026-11-30T10:00:00Z',
        ),
        const PlatformWorkspace(
          teacherId: 't2',
          displayName: 'مدرس معلّق',
          handle: null,
          ownerEmail: 'pending@example.com',
          createdAt: '2026-10-15T00:00:00Z',
          accountActivated: false,
          planSlug: null,
          subscriptionStatus: null,
          trialEndsAt: null,
          studentsCount: 0,
          lastActivityAt: null,
        ),
      ];

  @override
  Future<void> setAccountActivated(
    String teacherId,
    bool activated,
    String reason,
  ) async {}

  @override
  Future<void> setSubscriptionPlan(
    String teacherId,
    PlanSlug planSlug,
    String? trialEndsAt,
  ) async {}

  @override
  Future<String> extendTrial(
    String teacherId,
    int days,
    String reason,
  ) async =>
      throw _missingMigration;

  @override
  Future<void> activateTeacher(
    String teacherId,
    ActivationChoice choice,
    String reason,
  ) async =>
      throw _missingMigration;

  @override
  Future<RegisterTeacherResult> registerTeacher(
    RegisterTeacherInput input,
  ) async =>
      const RegisterTeacherOk('fake-teacher-id');

  @override
  Future<List<AccountOverrideRow>?> overrides(String teacherId) async => [
        const AccountOverrideRow(
          id: 'ov1',
          kind: OverrideKind.feature,
          key: 'personal_page',
          value: true,
          reason: 'تجربة',
          expiresAt: null,
          createdAt: '2026-11-20T00:00:00Z',
        ),
      ];

  @override
  Future<void> setOverride(OverrideInput input) async {}

  @override
  Future<void> revokeOverride(String overrideId) async {}

  @override
  Future<List<PlanDefinition>?> plansAdmin() async => [
        const PlanDefinition(
          slug: 'trial',
          name: 'تجريبي',
          isPilot: false,
          isActive: true,
          sortOrder: 0,
          limits: PlanLimits(
            maxStudents: 50,
            maxMessagesMonth: 500,
            maxStorageMb: 500,
            maxTeamMembers: 1,
            maxAiMessagesMonth: 100,
          ),
          features: {},
          subscribers: 5,
        ),
        const PlanDefinition(
          slug: 'basic',
          name: 'أساسي',
          isPilot: false,
          isActive: true,
          sortOrder: 1,
          limits: PlanLimits(
            maxStudents: 200,
            maxMessagesMonth: 2000,
            maxStorageMb: 2048,
            maxTeamMembers: 3,
            maxAiMessagesMonth: 500,
          ),
          features: {},
          subscribers: 4,
        ),
        const PlanDefinition(
          slug: 'pro',
          name: 'احترافي',
          isPilot: false,
          isActive: true,
          sortOrder: 2,
          limits: PlanLimits(
            maxStudents: 1000,
            maxMessagesMonth: 10000,
            maxStorageMb: 10240,
            maxTeamMembers: 10,
            maxAiMessagesMonth: 5000,
          ),
          features: {},
          subscribers: 2,
        ),
      ];

  @override
  Future<List<GlobalFeatureState>?> globalFeatureStates() async => null;

  @override
  Future<void> setPlanFeatures({
    required PlanSlug planSlug,
    required Map<PageFeatureKey, FeatureStateValue> features,
    required String reason,
  }) async =>
      throw _missingMigration;

  @override
  Future<void> setPlanLimits({
    required PlanSlug planSlug,
    required Map<LimitKey, int?> limits,
    required String reason,
  }) async =>
      throw _missingMigration;

  @override
  Future<void> setFeatureState({
    required PageFeatureKey featureKey,
    required FeatureStateValue state,
    required String reason,
  }) async =>
      throw _missingMigration;

  @override
  Future<List<RoleTemplate>?> roleTemplates() async => [
        const RoleTemplate(
          id: 'tpl1',
          slug: 'assistant-basic',
          name: 'مساعد أساسي',
          description: 'قالب مساعد بصلاحيات أساسية',
          entitlements: TemplateEntitlements(
            features: {FeatureKey.personalPage: true},
            limits: {},
            settings: {},
          ),
          isActive: true,
          createdAt: '2026-11-20T00:00:00Z',
          updatedAt: '2026-11-20T00:00:00Z',
        ),
      ];

  @override
  Future<String> createRoleTemplate(RoleTemplateInput input) async =>
      'fake-template-id';

  @override
  Future<String> updateRoleTemplate(RoleTemplateUpdate input) async =>
      input.templateId;

  @override
  Future<List<String>?> applyRoleTemplate({
    required String templateId,
    required String teacherId,
    required String reason,
    String? expiresAt,
  }) async =>
      ['fake-override-1'];

  @override
  Future<AuditLogPage?> auditLog({
    required int limit,
    required int offset,
    String? teacherId,
    String? action,
  }) async =>
      const AuditLogPage(
        total: 2,
        rows: [
          AuditLogRow(
            id: 'a1',
            adminUserId: 'admin-1',
            adminLabel: 'أدمن المنصة',
            action: 'account_activated',
            targetTeacherId: 't1',
            targetLabel: 'مدرس تجريبي',
            details: {},
            createdAt: '2026-11-29T10:00:00Z',
          ),
          AuditLogRow(
            id: 'a2',
            adminUserId: 'admin-1',
            adminLabel: 'أدمن المنصة',
            action: 'allowlist_added',
            targetTeacherId: null,
            targetLabel: null,
            details: {},
            createdAt: '2026-11-28T10:00:00Z',
          ),
        ],
      );

  @override
  Future<void> logAudit(String action, [Map<String, Object?>? details]) async {}

  @override
  Future<List<AllowlistEntry>?> allowlist() async => [
        const AllowlistEntry(
          id: 'al1',
          email: 'teacher@example.com',
          phone: '01001234567',
          note: 'دعوة تجريبية',
          createdAt: '2026-11-20T00:00:00Z',
        ),
      ];

  @override
  Future<void> addAllowlistEntry({
    required String email,
    required String phone,
    required String note,
  }) async {}

  @override
  Future<void> removeAllowlistEntry(String id) async {}

  @override
  Future<bool?> registrationOpen() async => true;

  @override
  Future<void> setRegistrationOpen(bool open) async {}

  @override
  Future<List<PlatformAnnouncement>?> announcementsAdmin() async => [
        const PlatformAnnouncement(
          id: 'an1',
          title: 'تحديث المنصة',
          body: 'أُضيفت ميزة جديدة.',
          kind: AnnouncementKind.update,
          scheduledAt: null,
          publishedAt: '2026-11-29T10:00:00Z',
          createdAt: '2026-11-29T09:00:00Z',
        ),
      ];

  @override
  Future<String> publishAnnouncement({
    required String title,
    required String body,
    required AnnouncementKind kind,
    String? scheduledAt,
  }) async =>
      'fake-announcement-id';

  @override
  Future<void> deleteAnnouncement(String id) async {}

  @override
  Future<List<AdminTicketRow>?> adminTickets(TicketStatus? status) async => [
        const AdminTicketRow(
          id: 'tk1',
          teacherId: 't1',
          teacherName: 'مدرس تجريبي',
          subject: 'مشكلة في الدخول',
          status: TicketStatus.newTicket,
          messageCount: 1,
          lastMessageAt: '2026-11-29T10:00:00Z',
          createdAt: '2026-11-29T09:00:00Z',
          updatedAt: '2026-11-29T10:00:00Z',
        ),
      ];

  @override
  Future<void> setTicketStatus(String ticketId, TicketStatus status) async {}

  @override
  Future<({bool isNew})?> ensureCurrentDevice() async =>
      (isNew: isNewDevice);

  @override
  Future<RegisterDeviceResult?> registerCurrentDevice({
    required String hash,
    required String label,
  }) async =>
      const RegisterDeviceResult(isNew: false, deviceId: 'fake-device-id');

  @override
  Future<List<AdminDevice>?> adminDevices() async => [
        const AdminDevice(
          id: 'd1',
          deviceHash: 'fake-hash-1',
          label: 'Pixel 8 / android',
          trusted: true,
          firstSeenAt: '2026-11-20T00:00:00Z',
          lastSeenAt: '2026-11-30T10:00:00Z',
        ),
        const AdminDevice(
          id: 'd2',
          deviceHash: 'fake-hash-2',
          label: 'iPhone / ios',
          trusted: false,
          firstSeenAt: '2026-11-29T00:00:00Z',
          lastSeenAt: '2026-11-29T10:00:00Z',
        ),
      ];

  @override
  Future<bool> trustDevice(String deviceId) async => true;

  @override
  Future<bool> revokeDevice(String deviceId) async => true;

  @override
  Future<({String hash, String label})?> currentDeviceIdentity() async =>
      (
        hash: 'fake-device-hash',
        label: 'Pixel 8 / android',
      );

  @override
  Future<HealthProbeResult> checkAppHealth() async =>
      const HealthProbeResult(ok: true, latencyMs: 120);

  @override
  Future<HealthProbeResult> checkDbHealth() async =>
      const HealthProbeResult(ok: true, latencyMs: null);

  @override
  Future<String?> lastBackupAt() async => null;

  @override
  SystemLinks systemLinks() => const SystemLinks(
        production: null,
        demo: 'https://teacher-app-prod.pages.dev',
        booking: 'https://teacher-app-prod.pages.dev/book',
      );

  @override
  Future<PlatformWhatsappOverview?> whatsappOverview() async =>
      whatsappMissing
          ? null
          : const PlatformWhatsappOverview(
              settings: PlatformWhatsappSettings(
                registered: true,
                displayNumber: '+20 100 123 4567',
                phoneNumberId: '1234567890',
                wabaId: '9876543210',
                channelEnabled: true,
                autoSendEnabled: false,
                updatedAt: '2026-11-29T10:00:00Z',
              ),
              centres: [
                WhatsappCentreRow(
                  teacherId: 't1',
                  displayName: 'مدرس تجريبي',
                  handle: 'demo',
                  channelEnabled: true,
                  monthlyCap: 1000,
                  planMessagesLimit: 500,
                  messagesUsed: 420,
                  ownNumberConfigured: true,
                  ownChannelEnabled: true,
                ),
                WhatsappCentreRow(
                  teacherId: 't2',
                  displayName: 'مدرس معلّق',
                  handle: null,
                  channelEnabled: false,
                  monthlyCap: null,
                  planMessagesLimit: null,
                  messagesUsed: 12,
                  ownNumberConfigured: false,
                  ownChannelEnabled: false,
                ),
              ],
            );

  @override
  Future<void> setPlatformWhatsappNumber({
    required String? displayNumber,
    required String? phoneNumberId,
    required String? wabaId,
    required bool channelEnabled,
  }) async {
    whatsappNumberWrites.add(
      (
        displayNumber: displayNumber,
        phoneNumberId: phoneNumberId,
        wabaId: wabaId,
        channelEnabled: channelEnabled,
      ),
    );
  }

  @override
  Future<void> setWhatsappCentreSettings(
    WhatsappCentreSettingsInput input,
  ) async {
    whatsappCentreWrites.add(input);
  }

  @override
  Future<List<PlatformAdminMember>?> adminTeam() async {
    final team = _team;
    return team == null ? null : List<PlatformAdminMember>.of(team);
  }

  @override
  Future<String> grantPlatformAdmin({
    required String emailOrUserId,
    required String note,
  }) async {
    if (grantError != null) throw grantError!;
    final team = _team;
    if (team == null) throw _missingMigration;
    final input = emailOrUserId.trim();
    final duplicate = team.any(
      (m) => m.email == input || m.userId == input,
    );
    if (duplicate) {
      throw const AppError(
        kind: AppErrorKind.conflict,
        arbKey: 'platform_admin_team_grant_already',
      );
    }
    final id = 'admin-${team.length + 1}';
    team.add(
      PlatformAdminMember(
        userId: id,
        email: input.contains('@') ? input : 'admin-${team.length + 1}@example.com',
        grantedBy: 'admin-self',
        grantedByEmail: 'demo@teacher-app.com',
        note: note.trim().isEmpty ? null : note.trim(),
        createdAt: '2026-11-28T00:00:00Z',
      ),
    );
    return id;
  }

  @override
  Future<String> revokePlatformAdmin(String userId) async {
    if (revokeError != null) throw revokeError!;
    final team = _team;
    if (team == null) throw _missingMigration;
    if (team.length <= 1) {
      throw const AppError(
        kind: AppErrorKind.conflict,
        arbKey: 'platform_admin_team_revoke_last_error',
      );
    }
    team.removeWhere((m) => m.userId == userId);
    return userId;
  }

  @override
  Future<AllowlistImportSummary> runAllowlistImport(
    ParsedAllowlistFile parsed,
    List<AllowlistEntry> existing,
  ) =>
      excel.runAllowlistImport(
        parsed,
        existing,
        ({required String email, required String phone, required String note}) async {
          importedEntries.add(
            AllowlistEntry(
              id: 'fake-${importedEntries.length + 1}',
              email: email.isEmpty ? null : email,
              phone: phone.isEmpty ? null : phone,
              note: note.isEmpty ? null : note,
              createdAt: '2026-11-30T00:00:00Z',
            ),
          );
        },
      );
}
