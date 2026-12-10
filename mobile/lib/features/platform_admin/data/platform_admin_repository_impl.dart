import 'package:http/http.dart' as http;
import 'package:mister/core/data/secure_storage_service.dart';
import 'package:mister/core/data/services.dart';
import 'package:mister/core/data/supabase_service.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/auth/data/app_lock_service.dart';
import 'package:mister/features/platform_admin/data/device_info_gateway.dart';
import 'package:mister/features/platform_admin/data/platform_admin_repository.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_core_models.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_excel_models.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_panel_models.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_support_models.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_dashboard.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_centre_excel.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_excel.dart'
    as excel;
import 'package:mister/features/platform_admin/domain/platform_admin_usage.dart';
import 'package:mister/features/students/domain/models/bulk_import.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_system_status.dart';

/// مهلة بوابة الأدمن (web `api.ts`: `ADMIN_GATE_TIMEOUT_MS = 8000`) —
/// أي تجاوز ⇒ denied (البوابة تفشل مغلقة).
const int adminGateTimeoutMs = 8000;

/// تنفيذ `PlatformAdminRepository` — عقود §9-4 v3.9 (F3-T6).
///
/// التعيين مع `SupabaseService`:
/// - `rpc` للنتائج الخريطة (overview/dashboard/indicators/audit_log
///   + الكتابات الصامتة)؛ `rpcList` لقوائم الـRPC (workspaces/
///   announcements/tickets/devices/register_device)؛ `rpcScalar<T>`
///   للقيم المفردة (نص/بوليان/مصفوفة نصوص)؛ `invokeFunction`
///   لتسجيل المدرّس (Edge Function)؛ `select`/`selectUnordered`
///   للقراءات المباشرة (تجاوزات/خطط/حالات عامة/قوالب/قائمة
///   سماح/إعدادات) — بلا `select('*')` أبدًا (أعمدة حرفية من الويب).
///
/// التسامح (web `isMissingSchemaObject`): غياب الـRPC/الجدول/العمود
/// (`common_schema_missing` أو رمز postgres ‏`42703` — الثاني لا
/// يحوّله `AppError.fromPostgresCode`، فيُفحص محليًا) ⇒ `null`
/// للقراءات؛ أما الكتابات فبلا رجوع متسامح (تفشل بخطأ مصمم).
class PlatformAdminRepositoryImpl implements PlatformAdminRepository {
  PlatformAdminRepositoryImpl(
    this._service, {
    SecureKeyValueStore? keyValueStore,
    DeviceInfoGateway? deviceInfo,
    http.Client? httpClient,
  })  : _keyValueStore = keyValueStore ?? SecureStorageServiceImpl(),
        _deviceInfo = deviceInfo ?? DeviceInfoPlusGateway(),
        _httpClient = httpClient ?? http.Client();

  final SupabaseService _service;
  final SecureKeyValueStore _keyValueStore;
  final DeviceInfoGateway _deviceInfo;
  final http.Client _httpClient;

  /// غياب مخطط (دالة/جدول/عمود) أم خطأ حقيقي؟
  static bool _isMissingSchema(AppError error) =>
      error.arbKey == 'common_schema_missing' ||
      error.postgresCode == '42703';

  /// قراءة خريطة متسامحة: غياب المخطط ⇒ null.
  Future<Map<String, dynamic>?> _rpcOrNull(
    Future<Map<String, dynamic>?> Function() call,
  ) async {
    try {
      return await call();
    } on AppError catch (error) {
      if (_isMissingSchema(error)) return null;
      rethrow;
    }
  }

  /// قراءة قائمة متسامحة: غياب المخطط ⇒ null.
  Future<List<Map<String, dynamic>>?> _rpcListOrNull(
    Future<List<Map<String, dynamic>>> Function() call,
  ) async {
    try {
      return await call();
    } on AppError catch (error) {
      if (_isMissingSchema(error)) return null;
      rethrow;
    }
  }

  /// قراءة جدول مباشرة متسامحة: غياب المخطط ⇒ null.
  Future<List<Map<String, dynamic>>?> _selectOrNull(
    Future<List<Map<String, dynamic>>> Function() call,
  ) async {
    try {
      return await call();
    } on AppError catch (error) {
      if (_isMissingSchema(error)) return null;
      rethrow;
    }
  }

  /// معرّف نصي من RPC — يرمي `AppError.unknown()` عند غياب/فراغ النص
  /// (الويب يرمي Error خامًا؛ الموبايل يعرض مفتاح ARB).
  Future<String> _rpcId(Future<String?> Function() call) async {
    final id = await call();
    if (id == null || id.isEmpty) throw AppError.unknown();
    return id;
  }

  @override
  Future<bool> isPlatformAdmin() async {
    try {
      final result = await _service
          .rpcScalar<bool>('my_platform_admin', const {})
          .timeout(const Duration(milliseconds: adminGateTimeoutMs));
      return result == true;
    } catch (_) {
      // أي فشل/غياب/مهلة ⇒ denied — البوابة تفشل مغلقة.
      return false;
    }
  }

  @override
  Future<PlatformOverview> overview() async {
    final row = await _service.rpc('platform_overview', const {});
    return PlatformOverview.parse(row);
  }

  @override
  Future<PlatformDashboard?> dashboard() async {
    final row = await _rpcOrNull(
      () => _service.rpc('platform_dashboard', const {}),
    );
    if (row == null) return null;
    return PlatformDashboard.parse(row);
  }

  @override
  Future<PlatformIndicators?> indicators() async {
    final row = await _rpcOrNull(
      () => _service.rpc('platform_indicators', const {}),
    );
    if (row == null) return null;
    return PlatformIndicators.parse(row);
  }

  @override
  Future<List<PlatformWorkspace>?> workspaces() async {
    final rows = await _rpcListOrNull(
      () => _service.rpcList('platform_workspaces', const {}),
    );
    if (rows == null) return null;
    return PlatformWorkspace.parseList(rows);
  }

  @override
  Future<void> setAccountActivated(
    String teacherId,
    bool activated,
    String reason,
  ) async {
    await _service.rpc('platform_set_account_activated', <String, dynamic>{
      'p_teacher_id': teacherId,
      'p_activated': activated,
      if (reason.trim().isNotEmpty) 'p_reason': reason.trim(),
    });
  }

  @override
  Future<void> setSubscriptionPlan(
    String teacherId,
    PlanSlug planSlug,
    String? trialEndsAt,
  ) async {
    await _service.rpc('platform_set_subscription_plan', <String, dynamic>{
      'p_teacher_id': teacherId,
      'p_plan_slug': planSlug.wire,
      if (trialEndsAt != null && trialEndsAt.isNotEmpty)
        'p_trial_ends_at': trialEndsAt,
    });
  }

  @override
  Future<String> extendTrial(
    String teacherId,
    int days,
    String reason,
  ) async {
    final result = await _service.rpcScalar<String>(
      'platform_extend_trial',
      <String, dynamic>{
        'p_teacher_id': teacherId,
        'p_days': days,
        if (reason.trim().isNotEmpty) 'p_reason': reason.trim(),
      },
    );
    // الويب: `return data ?? ''`.
    return result ?? '';
  }

  @override
  Future<void> activateTeacher(
    String teacherId,
    ActivationChoice choice,
    String reason,
  ) async {
    final plan = activationPlan(choice);
    await _service.rpc('platform_activate_teacher', <String, dynamic>{
      'p_teacher_id': teacherId,
      'p_plan_slug': plan.planSlug,
      if (plan.trialEndsAt != null) 'p_trial_ends_at': plan.trialEndsAt,
      if (reason.trim().isNotEmpty) 'p_reason': reason.trim(),
    });
  }

  @override
  Future<RegisterTeacherResult> registerTeacher(
    RegisterTeacherInput input,
  ) async {
    final plan = activationPlan(input.choice);
    final result = await _service.invokeFunction(
      'admin-register-teacher',
      <String, dynamic>{
        'display_name': input.displayName.trim(),
        'email': input.email.trim(),
        'phone': input.phone.trim(),
        'password': input.password,
        'plan_slug': plan.planSlug,
        'trial_ends_at': plan.trialEndsAt,
      },
    );
    if (result.isSuccess) {
      final data = result.data;
      if (data is Map<String, dynamic> &&
          data['teacher_id'] is String) {
        return RegisterTeacherOk(data['teacher_id'] as String);
      }
      return const RegisterTeacherFailed();
    }
    if (result.errorCode == 'email_exists') {
      return const RegisterTeacherEmailExists();
    }
    if (result.errorCode == 'forbidden') {
      return const RegisterTeacherForbidden();
    }
    return const RegisterTeacherFailed();
  }

  @override
  Future<List<AccountOverrideRow>?> overrides(String teacherId) async {
    final rows = await _selectOrNull(
      () => _service.select(
        'account_overrides',
        columns: 'id, kind, key, value, reason, expires_at, created_at',
        filters: {'teacher_id': teacherId},
      ),
    );
    if (rows == null) return null;
    // `select` يرتّب created_at تصاعديًا؛ الويب يرتّب تنازليًا.
    return rows.reversed
        .map(AccountOverrideRow.tryParse)
        .whereType<AccountOverrideRow>()
        .toList();
  }

  @override
  Future<void> setOverride(OverrideInput input) async {
    await _service.rpc('set_account_override', <String, dynamic>{
      'p_teacher_id': input.teacherId,
      'p_kind': input.kind.wire,
      'p_key': input.key,
      'p_value': input.value,
      // `p_reason` يُرسل دائمًا (الويب).
      'p_reason': input.reason,
      if (input.expiresAt != null && input.expiresAt!.isNotEmpty)
        'p_expires_at': input.expiresAt,
    });
  }

  @override
  Future<void> revokeOverride(String overrideId) async {
    await _service.rpc(
      'revoke_account_override',
      {'p_override_id': overrideId},
    );
  }

  @override
  Future<List<PlanDefinition>?> plansAdmin() async {
    final rows = await _selectOrNull(
      () => _service.selectUnordered(
        'plans',
        columns: 'slug, name, limits, features, is_pilot, is_active, sort_order',
        filters: const {},
      ),
    );
    if (rows == null) return null;
    // عدّ المشتركين من المؤشرات — فشله لا يسقط القائمة (الويب).
    Map<PlanSlug, int>? counts;
    try {
      final indicatorsResult = await indicators();
      counts = indicatorsResult?.subscriptionsByPlan;
    } catch (_) {
      counts = null;
    }
    // ترتيب sort_order تصاعديًا (الويب) — محليًا (بلا ترتيب خادمي).
    final sorted = [...rows]
      ..sort(
        (a, b) => _planSortOrder(a).compareTo(_planSortOrder(b)),
      );
    return sorted
        .map((row) {
          final slug = row['slug'];
          final planSlug = slug is String ? PlanSlug.fromWire(slug) : null;
          final subscribers =
              counts != null && planSlug != null ? counts[planSlug] : null;
          return PlanDefinition.tryParse(row, subscribers);
        })
        .whereType<PlanDefinition>()
        .toList();
  }

  static double _planSortOrder(Map<String, dynamic> row) {
    final value = row['sort_order'];
    if (value is num && value.isFinite) return value.toDouble();
    return 0;
  }

  @override
  Future<List<GlobalFeatureState>?> globalFeatureStates() async {
    final rows = await _selectOrNull(
      () => _service.selectUnordered(
        'feature_states',
        columns: 'feature_key, state, reason, updated_at',
        filters: const {},
      ),
    );
    if (rows == null) return null;
    final parsed = rows
        .map(GlobalFeatureState.tryParse)
        .whereType<GlobalFeatureState>()
        .toList();
    // الويب يرتّب feature_key تصاعديًا.
    parsed.sort((a, b) => a.featureKey.wire.compareTo(b.featureKey.wire));
    return parsed;
  }

  @override
  Future<void> setPlanFeatures({
    required PlanSlug planSlug,
    required Map<PageFeatureKey, FeatureStateValue> features,
    required String reason,
  }) async {
    await _service.rpc('set_plan_features', <String, dynamic>{
      'p_plan_slug': planSlug.wire,
      'p_features': <String, String>{
        for (final entry in features.entries)
          entry.key.wire: entry.value.wire,
      },
      'p_reason': reason,
    });
  }

  @override
  Future<void> setPlanLimits({
    required PlanSlug planSlug,
    required Map<LimitKey, int?> limits,
    required String reason,
  }) async {
    await _service.rpc('set_plan_limits', <String, dynamic>{
      'p_plan_slug': planSlug.wire,
      'p_limits': <String, int?>{
        for (final entry in limits.entries) entry.key.wire: entry.value,
      },
      'p_reason': reason,
    });
  }

  @override
  Future<void> setFeatureState({
    required PageFeatureKey featureKey,
    required FeatureStateValue state,
    required String reason,
  }) async {
    await _service.rpc('set_feature_state', <String, dynamic>{
      'p_feature_key': featureKey.wire,
      'p_state': state.wire,
      'p_reason': reason,
    });
  }

  @override
  Future<List<RoleTemplate>?> roleTemplates() async {
    final rows = await _selectOrNull(
      () => _service.select(
        'role_templates',
        columns:
            'id, slug, name, description, entitlements, is_active, created_at, updated_at',
        filters: const {},
      ),
    );
    if (rows == null) return null;
    // `select` يرتّب created_at تصاعديًا — مطابق للويب.
    return rows.map(RoleTemplate.tryParse).whereType<RoleTemplate>().toList();
  }

  @override
  Future<String> createRoleTemplate(RoleTemplateInput input) async =>
      _rpcId(
        () => _service.rpcScalar<String>('create_role_template', <String, dynamic>{
              'p_slug': input.slug,
              'p_name': input.name,
              'p_description': input.description,
              'p_entitlements': input.entitlements.toJson(),
            }),
      );

  @override
  Future<String> updateRoleTemplate(RoleTemplateUpdate input) async =>
      _rpcId(
        () => _service.rpcScalar<String>('update_role_template', <String, dynamic>{
              'p_template_id': input.templateId,
              'p_name': input.name,
              'p_description': input.description,
              'p_entitlements': input.entitlements.toJson(),
              'p_is_active': input.isActive,
            }),
      );

  @override
  Future<List<String>?> applyRoleTemplate({
    required String templateId,
    required String teacherId,
    required String reason,
    String? expiresAt,
  }) async {
    List<dynamic>? raw;
    try {
      raw = await _service.rpcScalar<List<dynamic>>(
        'apply_role_template',
        <String, dynamic>{
          'p_template_id': templateId,
          'p_teacher_id': teacherId,
          'p_reason': reason,
          if (expiresAt != null && expiresAt.isNotEmpty)
            'p_expires_at': expiresAt,
        },
      );
    } on AppError catch (error) {
      if (_isMissingSchema(error)) return null;
      rethrow;
    }
    // بيانات غير مصفوفة ⇒ [] (الويب)؛ النصوص فقط.
    if (raw == null) return const [];
    return [for (final item in raw) if (item is String) item];
  }

  @override
  Future<AuditLogPage?> auditLog({
    required int limit,
    required int offset,
    String? teacherId,
    String? action,
  }) async {
    final row = await _rpcOrNull(
      () => _service.rpc('platform_audit_log_list', <String, dynamic>{
            'p_limit': limit,
            'p_offset': offset,
            if (teacherId != null && teacherId.isNotEmpty)
              'p_teacher_id': teacherId,
            if (action != null && action.isNotEmpty) 'p_action': action,
          }),
    );
    if (row == null) return null;
    return AuditLogPage.parse(row);
  }

  @override
  Future<void> logAudit(String action, [Map<String, Object?>? details]) async {
    try {
      await _service.rpc('log_platform_audit', <String, dynamic>{
        'p_action': action,
        'p_target_teacher_id': null,
        'p_details': details ?? const {},
      });
    } catch (_) {
      // best-effort عمدًا (الويب) — لا حاجب ولا رمية.
    }
  }

  @override
  Future<List<AllowlistEntry>?> allowlist() async {
    final rows = await _selectOrNull(
      () => _service.select(
        'teacher_allowlist',
        columns: 'id, email, phone, note, created_at',
        filters: const {},
      ),
    );
    if (rows == null) return null;
    // `select` يرتّب created_at تصاعديًا؛ الويب يرتّب تنازليًا.
    return rows.reversed.map(AllowlistEntry.fromRow).toList();
  }

  @override
  Future<void> addAllowlistEntry({
    required String email,
    required String phone,
    required String note,
  }) async {
    await _service.rpc('platform_allowlist_add', <String, dynamic>{
      'p_email': email.trim().isEmpty ? null : email.trim(),
      'p_phone': phone.trim().isEmpty ? null : phone.trim(),
      if (note.trim().isNotEmpty) 'p_note': note.trim(),
    });
  }

  @override
  Future<void> removeAllowlistEntry(String id) async {
    await _service.rpc(
      'platform_allowlist_remove',
      {'p_allowlist_id': id},
    );
  }

  @override
  Future<bool?> registrationOpen() async {
    final rows = await _selectOrNull(
      () => _service.select(
        'platform_settings',
        columns: 'value',
        filters: {'key': registrationOpenKey},
      ),
    );
    if (rows == null || rows.isEmpty) return null;
    return rows.first['value'] == true;
  }

  @override
  Future<void> setRegistrationOpen(bool open) async {
    await _service.rpc('platform_set_registration_open', {'p_open': open});
  }

  @override
  Future<List<PlatformAnnouncement>?> announcementsAdmin() async {
    final rows = await _rpcListOrNull(
      () => _service.rpcList('platform_announcements_list', const {}),
    );
    if (rows == null) return null;
    return PlatformAnnouncement.parseList(rows);
  }

  @override
  Future<String> publishAnnouncement({
    required String title,
    required String body,
    required AnnouncementKind kind,
    String? scheduledAt,
  }) async =>
      _rpcId(
        () => _service.rpcScalar<String>(
          'platform_announcement_publish',
          <String, dynamic>{
            'p_title': title,
            'p_body': body,
            'p_kind': kind.wire,
            'p_scheduled_at': scheduledAt,
          },
        ),
      );

  @override
  Future<void> deleteAnnouncement(String id) async {
    await _service.rpc('platform_announcement_delete', {'p_id': id});
  }

  @override
  Future<List<AdminTicketRow>?> adminTickets(TicketStatus? status) async {
    final rows = await _rpcListOrNull(
      () => _service.rpcList(
        'platform_support_tickets',
        {'p_status': status?.wire},
      ),
    );
    if (rows == null) return null;
    return AdminTicketRow.parseList(rows);
  }

  @override
  Future<void> setTicketStatus(
    String ticketId,
    TicketStatus status,
  ) async {
    await _service.rpc('set_ticket_status', <String, dynamic>{
      'p_ticket_id': ticketId,
      'p_status': status.wire,
    });
  }

  @override
  Future<({bool isNew})?> ensureCurrentDevice() async {
    final current = await currentDeviceIdentity();
    if (current == null) return null;
    final registered = await registerCurrentDevice(
      hash: current.hash,
      label: current.label,
    );
    if (registered == null) return null;
    if (registered.isNew) {
      await logAudit(DeviceAuditAction.deviceNew.wire, {
        'device_label': current.label,
        'device_hash_prefix': current.hash.substring(0, 8),
      });
    }
    return (isNew: registered.isNew);
  }

  @override
  Future<RegisterDeviceResult?> registerCurrentDevice({
    required String hash,
    required String label,
  }) async {
    // 0068 ترجع `table (is_new boolean, device_id uuid)` — SETOF
    // ⇒ القائمة، والصف الأول.
    final rows = await _rpcListOrNull(
      () => _service.rpcList('register_platform_device', <String, dynamic>{
            'p_device_hash': hash,
            'p_label': label,
          }),
    );
    if (rows == null) return null;
    if (rows.isEmpty) {
      throw const AppError(
        kind: AppErrorKind.unknown,
        arbKey: 'platform_admin_device_register_error',
      );
    }
    final row = rows.first;
    final isNew = row['is_new'];
    final deviceId = row['device_id'];
    if (isNew is! bool || deviceId is! String) {
      throw const AppError(
        kind: AppErrorKind.unknown,
        arbKey: 'platform_admin_device_register_error',
      );
    }
    return RegisterDeviceResult(isNew: isNew, deviceId: deviceId);
  }

  @override
  Future<List<AdminDevice>?> adminDevices() async {
    final rows = await _rpcListOrNull(
      () => _service.rpcList('list_platform_devices', const {}),
    );
    if (rows == null) return null;
    return AdminDevice.parseList(rows);
  }

  @override
  Future<bool> trustDevice(String deviceId) async {
    final result = await _service.rpcScalar<bool>(
      'trust_platform_device',
      {'p_device_id': deviceId},
    );
    return result == true;
  }

  @override
  Future<bool> revokeDevice(String deviceId) async {
    final result = await _service.rpcScalar<bool>(
      'revoke_platform_device',
      {'p_device_id': deviceId},
    );
    return result == true;
  }

  @override
  Future<({String hash, String label})?> currentDeviceIdentity() async {
    try {
      final info = await _deviceInfo.info();
      if (info.os == DeviceOs.unknown) return null;
      final installId = await readOrCreateInstallId(_keyValueStore);
      final input = deviceFingerprintInput(
        model: info.model,
        osVersion: info.osVersion,
        installId: installId,
      );
      return (
        hash: deviceFingerprintHash(input),
        label: mobileDeviceLabel(model: info.model, os: info.os),
      );
    } catch (_) {
      // غياب الهوية (لا جهاز/لا تخزين) ⇒ null — لا بصمة مخترعة.
      return null;
    }
  }

  @override
  Future<HealthProbeResult> checkAppHealth() async {
    final origin = AppConfig.webOrigin;
    if (origin.isEmpty) {
      // بلا أصل يُفحص ⇒ لا مسبار — الفشل بهدوء (العقد: يرجع
      // `{ok: false}` ولا يرمي أبدًا)؛ و`latencyMs: null` لأنه لم
      // يُقَس شيء.
      return const HealthProbeResult(ok: false, latencyMs: null);
    }
    final target = origin.replaceAll(RegExp(r'/+$'), '');
    final started = DateTime.now();
    try {
      final response = await _httpClient
          .get(Uri.parse('$target/api/health'))
          .timeout(const Duration(milliseconds: healthProbeTimeoutMs));
      final latency = _latencySince(started);
      return HealthProbeResult(
        ok: response.statusCode >= 200 && response.statusCode < 300,
        latencyMs: latency,
      );
    } catch (_) {
      final latency = _latencySince(started);
      return HealthProbeResult(ok: false, latencyMs: latency);
    }
  }

  static int _latencySince(DateTime started) {
    final ms = DateTime.now().difference(started).inMilliseconds;
    return ms < 0 ? 0 : ms;
  }

  @override
  Future<HealthProbeResult> checkDbHealth() async {
    try {
      await overview()
          .timeout(const Duration(milliseconds: healthProbeTimeoutMs));
      return const HealthProbeResult(ok: true, latencyMs: null);
    } catch (_) {
      return const HealthProbeResult(ok: false, latencyMs: null);
    }
  }

  @override
  Future<String?> lastBackupAt() async {
    final rows = await _selectOrNull(
      () => _service.select(
        'platform_settings',
        columns: 'value',
        filters: {'key': lastBackupKey},
      ),
    );
    if (rows == null || rows.isEmpty) return null;
    return parseBackupValue(rows.first['value']);
  }

  @override
  SystemLinks systemLinks() {
    final origin = AppConfig.webOrigin;
    if (origin.isEmpty) {
      // بلا أصل بيئة ⇒ بلا روابط على الإطلاق (العقد: null عند الغياب).
      return const SystemLinks(production: null, demo: null, booking: null);
    }
    return buildSystemLinks(origin, null);
  }

  @override
  Future<AllowlistImportSummary> runAllowlistImport(
    ParsedAllowlistFile parsed,
    List<AllowlistEntry> existing,
  ) =>
      excel.runAllowlistImport(
        parsed,
        existing,
        ({required String email, required String phone, required String note}) =>
            addAllowlistEntry(email: email, phone: phone, note: note),
      );

  @override
  Future<AdminUsageSummary?> usageSummary(String teacherId) async {
    final row = await _rpcOrNull(
      () => _service.rpc('usage_summary', {'p_teacher_id': teacherId}),
    );
    return row == null ? null : parseAdminUsageSummary(row);
  }

  @override
  Future<CentreExportData?> centreExport(String teacherId) async {
    final row = await _rpcOrNull(
      () => _service.rpc('platform_centre_export', {
        'p_teacher_id': teacherId,
      }),
    );
    return row == null ? null : parseCentreExport(row);
  }

  /// حجم دفعة استيراد الأدمن الجماعي للنداء الواحد (0088/0117).
  static const int centreImportChunkSize = 50;

  Map<String, dynamic> _bulkRowPayload(BulkImportRow row) => {
        'row_number': row.rowNumber,
        'student': row.student.toJson(),
        'enrollments': row.enrollments.map((e) => e.toJson()).toList(),
        'public_code': row.publicCode,
      };

  List<BulkImportRowResult> _parseBulkResults(Map<String, dynamic>? data) {
    final results = data?['results'];
    if (results is! List) {
      throw const FormatException('malformed bulk results');
    }
    return results.map((r) {
      final row = (r as Map).cast<String, dynamic>();
      return BulkImportRowResult(
        rowNumber: (row['row_number'] as num?)?.toInt() ?? 0,
        ok: row['ok'] == true,
        studentId: row['student_id'] as String?,
        publicCode: row['public_code'] as String?,
        errorMarker: row['error'] as String?,
      );
    }).toList();
  }

  @override
  Future<List<BulkImportRowResult>> importStudentsBulkAdmin(
    String teacherId,
    List<BulkImportRow> rows,
  ) async {
    if (rows.isEmpty) return const [];
    final out = <BulkImportRowResult>[];
    void failedChunk(List<BulkImportRow> chunk, String marker) {
      for (final r in chunk) {
        out.add(BulkImportRowResult.failed(r.rowNumber, marker));
      }
    }

    for (var i = 0; i < rows.length; i += centreImportChunkSize) {
      final end = i + centreImportChunkSize > rows.length
          ? rows.length
          : i + centreImportChunkSize;
      final chunk = rows.sublist(i, end);
      try {
        final data = await _service.rpc('platform_import_students_bulk', {
          'p_teacher_id': teacherId,
          'p_rows': chunk.map(_bulkRowPayload).toList(),
        });
        out.addAll(_parseBulkResults(data));
      } on FormatException {
        // ردّ مشوّه — مصير المقطع مجهول: فاشل برسالة عامة، ويكمل الباقي.
        failedChunk(chunk, 'arb:students_import_error_fallback');
      } on AppError catch (e) {
        // غياب 0117 في المقطع الأول ⇒ «قريبًا» مصممة بلا أي مسار
        // رجوع (الإدراجات المباشرة محكومة بسياسات المالك ولا تجوز
        // بحساب أدمن)؛ وفي مقطع لاحق ⇒ فشله وحده ويكمل الباقي.
        if (i == 0 && _isMissingSchema(e)) {
          throw const CentreImportUnavailable();
        }
        failedChunk(chunk, 'arb:${e.arbKey}');
      }
    }
    return out;
  }

  @override
  Future<AnnouncementStats?> announcementStats() async {
    final row = await _rpcOrNull(
      () => _service.rpc('platform_announcement_stats', const {}),
    );
    return row == null ? null : parseAnnouncementStats(row);
  }
}
