import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/plan/domain/models/plan_limits.dart';
import 'package:mister/features/platform_admin/data/admin_excel_file_service.dart';
import 'package:mister/features/platform_admin/data/platform_admin_repository.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_core_models.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_excel_models.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_panel_models.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_support_models.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_excel.dart'
    as excel;
import 'package:mister/features/platform_admin/domain/platform_admin_plans.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_states.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_whatsapp.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_team.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_view_model.dart';
import 'package:mister/features/support/domain/models/support.dart'
    as support;

/// حالة أقسام اللوحة التحريرية — فيوموديل F3-T7 (عقود §9-4 v3.9):
/// الباقات والحالات العامة + القوالب + السماح/التسجيل + الإعلانات
/// + التذاكر + التدقيق + Excel. كل فعل كتابي بلا رجوع متسامح
/// (فشله خطأ مصمم يظهر في نموذجه) وبعده إبطال موحّد للوحة كلها.
class PlatformAdminSectionsState {
  const PlatformAdminSectionsState({
    this.plans = const SectionState(),
    this.globalStates = const SectionState(),
    this.templates = const SectionState(),
    this.allowlist = const SectionState(),
    this.registration = const SectionState(),
    this.announcements = const SectionState(),
    this.team = const SectionState(),
    this.ticketFilter,
    this.tickets = const SectionState(),
    this.openTicketId,
    this.threads = const {},
    this.auditTeacherId,
    this.auditAction,
    this.auditLimit = 20,
    this.audit = const SectionState(),
    this.excelFile,
    this.excelFileError,
    this.excelNoColumns = false,
    this.excelImporting = false,
    this.excelSummary,
    this.excelExporting = false,
    this.whatsapp = const SectionState(),
  });

  final SectionState<List<PlanDefinition>> plans;
  final SectionState<List<GlobalFeatureState>> globalStates;
  final SectionState<List<RoleTemplate>> templates;
  final SectionState<List<AllowlistEntry>> allowlist;

  /// قيمة التسجيل العام — null جاهز = الجدول/المفتاح غائب.
  final SectionState<bool> registration;
  final SectionState<List<PlatformAnnouncement>> announcements;
  final SectionState<List<PlatformAdminMember>> team;

  /// مرشّح التذاكر — null = كل الحالات.
  final TicketStatus? ticketFilter;
  final SectionState<List<AdminTicketRow>> tickets;

  /// التذكرة المفتوحة حاليًا (أكورديون — واحدة في كل مرة).
  final String? openTicketId;
  final Map<String, SectionState<support.SupportTicketThread>> threads;

  /// مرشّحا التدقيق + حدّ العرض (يزيد ٢٠ بـ«عرض المزيد» — الويب).
  final String? auditTeacherId;
  final String? auditAction;
  final int auditLimit;
  final SectionState<AuditLogPage> audit;

  /// ملف Excel المختار وحالته (المنطق النقي في طبقة البيانات).
  final ParsedAllowlistFile? excelFile;
  final AdminExcelFileError? excelFileError;
  final bool excelNoColumns;
  final bool excelImporting;
  final AllowlistImportSummary? excelSummary;
  final bool excelExporting;

  /// نظرة واتساب المنصة (0119) — null جاهز = الدالة غائبة.
  final SectionState<PlatformWhatsappOverview> whatsapp;

  PlatformAdminSectionsState copyWith({
    SectionState<List<PlanDefinition>>? plans,
    SectionState<List<GlobalFeatureState>>? globalStates,
    SectionState<List<RoleTemplate>>? templates,
    SectionState<List<AllowlistEntry>>? allowlist,
    SectionState<bool>? registration,
    SectionState<List<PlatformAnnouncement>>? announcements,
    SectionState<List<PlatformAdminMember>>? team,
    TicketStatus? ticketFilter,
    bool clearTicketFilter = false,
    SectionState<List<AdminTicketRow>>? tickets,
    String? openTicketId,
    bool clearOpenTicket = false,
    Map<String, SectionState<support.SupportTicketThread>>? threads,
    String? auditTeacherId,
    bool clearAuditTeacher = false,
    String? auditAction,
    bool clearAuditAction = false,
    int? auditLimit,
    SectionState<AuditLogPage>? audit,
    ParsedAllowlistFile? excelFile,
    bool clearExcelFile = false,
    AdminExcelFileError? excelFileError,
    bool clearExcelFileError = false,
    bool? excelNoColumns,
    bool? excelImporting,
    AllowlistImportSummary? excelSummary,
    bool clearExcelSummary = false,
    bool? excelExporting,
    SectionState<PlatformWhatsappOverview>? whatsapp,
  }) =>
      PlatformAdminSectionsState(
        plans: plans ?? this.plans,
        globalStates: globalStates ?? this.globalStates,
        templates: templates ?? this.templates,
        allowlist: allowlist ?? this.allowlist,
        registration: registration ?? this.registration,
        announcements: announcements ?? this.announcements,
        team: team ?? this.team,
        ticketFilter:
            clearTicketFilter ? null : (ticketFilter ?? this.ticketFilter),
        tickets: tickets ?? this.tickets,
        openTicketId:
            clearOpenTicket ? null : (openTicketId ?? this.openTicketId),
        threads: threads ?? this.threads,
        auditTeacherId:
            clearAuditTeacher ? null : (auditTeacherId ?? this.auditTeacherId),
        auditAction:
            clearAuditAction ? null : (auditAction ?? this.auditAction),
        auditLimit: auditLimit ?? this.auditLimit,
        audit: audit ?? this.audit,
        excelFile: clearExcelFile ? null : (excelFile ?? this.excelFile),
        excelFileError: clearExcelFileError
            ? null
            : (excelFileError ?? this.excelFileError),
        excelNoColumns: excelNoColumns ?? this.excelNoColumns,
        excelImporting: excelImporting ?? this.excelImporting,
        excelSummary:
            clearExcelSummary ? null : (excelSummary ?? this.excelSummary),
        excelExporting: excelExporting ?? this.excelExporting,
        whatsapp: whatsapp ?? this.whatsapp,
      );
}

class PlatformAdminSectionsViewModel
    extends Notifier<PlatformAdminSectionsState> {
  bool _disposed = false;
  bool _started = false;

  PlatformAdminRepository get _repo =>
      ref.read(platformAdminRepositoryProvider);

  @override
  PlatformAdminSectionsState build() {
    ref.onDispose(() => _disposed = true);
    return const PlatformAdminSectionsState();
  }

  /// بدء التحميل — يُستدعى من الفيو عند أول بناء (بعد ثبوت
  /// البوابة)؛ النداءات المتكررة بلا أثر.
  void start() {
    if (_started) return;
    _started = true;
    unawaited(load());
  }

  Future<void> load() async {
    await Future.wait([
      _loadPlans(),
      _loadGlobalStates(),
      _loadTemplates(),
      _loadAllowlist(),
      _loadRegistration(),
      _loadAnnouncements(),
      _loadTeam(),
      _loadTickets(),
      _loadAudit(),
      _loadWhatsapp(),
    ]);
  }

  /// إبطال موحّد: أقسام هذا الفيوموديل + أقسام لوحة القيادة.
  void _invalidateAll() {
    unawaited(load());
    ref.read(platformAdminViewModelProvider.notifier).invalidatePanel();
  }

  // ——— مساحات العمل ———

  /// تسجيل مدرّس جديد (دالة الحافة) — النجاح يبطل الكاش
  /// الموحّد فتظهر المساحة الجديدة في القائمة فورًا.
  Future<RegisterTeacherResult> registerTeacher(
    RegisterTeacherInput input,
  ) async {
    final result = await _repo.registerTeacher(input);
    if (result is RegisterTeacherOk) _invalidateAll();
    return result;
  }

  // ——— الباقات والحالات العامة ———

  Future<void> _loadPlans() async {
    state = state.copyWith(plans: const SectionState());
    try {
      final value = await _repo.plansAdmin();
      if (_disposed) return;
      state = state.copyWith(
        plans: SectionState(
          section: _sectionOf(value),
          value: value,
        ),
      );
    } catch (_) {
      if (_disposed) return;
      state = state.copyWith(
        plans: const SectionState(section: PanelSectionState.error),
      );
    }
  }

  Future<void> _loadGlobalStates() async {
    state = state.copyWith(globalStates: const SectionState());
    try {
      final value = await _repo.globalFeatureStates();
      if (_disposed) return;
      state = state.copyWith(
        globalStates: SectionState(
          section: _sectionOf(value),
          value: value,
        ),
      );
    } catch (_) {
      if (_disposed) return;
      state = state.copyWith(
        globalStates: const SectionState(section: PanelSectionState.error),
      );
    }
  }

  /// حفظ حالات فيتشرز باقة — الحمولة أدنى ما يمكن (غير الافتراضي
  /// بس — `buildPlanFeaturesPayload` النقية).
  Future<bool> savePlanFeatures({
    required PlanSlug planSlug,
    required FeatureStateDraft draft,
    required String reason,
  }) async {
    try {
      await _repo.setPlanFeatures(
        planSlug: planSlug,
        features: buildPlanFeaturesPayload(draft),
        reason: reason,
      );
      _invalidateAll();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// حفظ حدود باقة — خريطة الحدود بمفاتيح العميل كما في العقد.
  Future<bool> savePlanLimits({
    required PlanSlug planSlug,
    required PlanLimits limits,
    required String reason,
  }) async {
    try {
      await _repo.setPlanLimits(
        planSlug: planSlug,
        limits: {
          LimitKey.maxStudents: limits.maxStudents,
          LimitKey.maxMessagesMonth: limits.maxMessagesMonth,
          LimitKey.maxStorageMb: limits.maxStorageMb,
          LimitKey.maxTeamMembers: limits.maxTeamMembers,
          LimitKey.maxAiMessagesMonth: limits.maxAiMessagesMonth,
        },
        reason: reason,
      );
      _invalidateAll();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// حفظ الحالات العامة — كل تغيير نداء RPC موثّق بسطر تدقيقه
  /// الخاص خادميًا (الفروق النقية `diffFeatureStates`).
  Future<bool> saveGlobalStates({
    required List<GlobalFeatureState> saved,
    required FeatureStateDraft draft,
    required String reason,
  }) async {
    final changes = diffFeatureStates(
      globalFeatureStateDraft(saved),
      draft,
    );
    try {
      for (final change in changes) {
        await _repo.setFeatureState(
          featureKey: change.featureKey,
          state: change.state,
          reason: reason,
        );
      }
      _invalidateAll();
      return true;
    } catch (_) {
      return false;
    }
  }

  // ——— قوالب الأدوار ———

  Future<void> _loadTemplates() async {
    state = state.copyWith(templates: const SectionState());
    try {
      final value = await _repo.roleTemplates();
      if (_disposed) return;
      state = state.copyWith(
        templates: SectionState(
          section: _sectionOf(value),
          value: value,
        ),
      );
    } catch (_) {
      if (_disposed) return;
      state = state.copyWith(
        templates: const SectionState(section: PanelSectionState.error),
      );
    }
  }

  Future<bool> createTemplate(RoleTemplateInput input) async {
    try {
      await _repo.createRoleTemplate(input);
      _invalidateAll();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> updateTemplate(RoleTemplateUpdate update) async {
    try {
      await _repo.updateRoleTemplate(update);
      _invalidateAll();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// تفعيل/تعطيل قالب = تحديث كامل بنفس الاستحقاقات وقلب العلم.
  Future<bool> toggleTemplateActive(RoleTemplate template) async {
    return updateTemplate(
      RoleTemplateUpdate(
        templateId: template.id,
        name: template.name,
        description: template.description,
        entitlements: template.entitlements,
        isActive: !template.isActive,
      ),
    );
  }

  // ——— قائمة السماح وقفل التسجيل ———

  Future<void> _loadAllowlist() async {
    state = state.copyWith(allowlist: const SectionState());
    try {
      final value = await _repo.allowlist();
      if (_disposed) return;
      state = state.copyWith(
        allowlist: SectionState(
          section: _sectionOf(value),
          value: value,
        ),
      );
    } catch (_) {
      if (_disposed) return;
      state = state.copyWith(
        allowlist: const SectionState(section: PanelSectionState.error),
      );
    }
  }

  Future<void> _loadRegistration() async {
    state = state.copyWith(registration: const SectionState());
    try {
      final value = await _repo.registrationOpen();
      if (_disposed) return;
      state = state.copyWith(
        registration: SectionState(
          section: _sectionOf(value),
          value: value,
        ),
      );
    } catch (_) {
      if (_disposed) return;
      state = state.copyWith(
        registration: const SectionState(section: PanelSectionState.error),
      );
    }
  }

  Future<bool> addAllowlistEntry({
    required String email,
    required String phone,
    required String note,
  }) async {
    try {
      await _repo.addAllowlistEntry(
        email: email,
        phone: phone,
        note: note,
      );
      _invalidateAll();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> removeAllowlistEntry(String id) async {
    try {
      await _repo.removeAllowlistEntry(id);
      _invalidateAll();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> setRegistrationOpen(bool open) async {
    try {
      await _repo.setRegistrationOpen(open);
      _invalidateAll();
      return true;
    } catch (_) {
      return false;
    }
  }

  // ——— الإعلانات ———

  Future<void> _loadAnnouncements() async {
    state = state.copyWith(announcements: const SectionState());
    try {
      final value = await _repo.announcementsAdmin();
      if (_disposed) return;
      state = state.copyWith(
        announcements: SectionState(
          section: _sectionOf(value),
          value: value,
        ),
      );
    } catch (_) {
      if (_disposed) return;
      state = state.copyWith(
        announcements: const SectionState(section: PanelSectionState.error),
      );
    }
  }

  /// نشر إعلان — إنشاء فقط (بلا تعديل إعلان في الويب إطلاقًا).
  Future<bool> publishAnnouncement({
    required String title,
    required String body,
    required AnnouncementKind kind,
    String? scheduledAt,
  }) async {
    try {
      await _repo.publishAnnouncement(
        title: title,
        body: body,
        kind: kind,
        scheduledAt: scheduledAt,
      );
      _invalidateAll();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> deleteAnnouncement(String id) async {
    try {
      await _repo.deleteAnnouncement(id);
      _invalidateAll();
      return true;
    } catch (_) {
      return false;
    }
  }

  // ——— فريق أدمن المنصة (0120) ———

  Future<void> _loadTeam() async {
    state = state.copyWith(team: const SectionState());
    try {
      final value = await _repo.adminTeam();
      if (_disposed) return;
      state = state.copyWith(
        team: SectionState(
          section: _sectionOf(value),
          value: value,
        ),
      );
    } catch (_) {
      if (_disposed) return;
      state = state.copyWith(
        team: const SectionState(section: PanelSectionState.error),
      );
    }
  }

  /// منح صفة أدمن — null = نجاح (وبعده إبطال موحّد فتظهر القائمة
  /// محدّثة)؛ غيره نوع الخطأ المصمم لرسالة النموذج (مرآة الويب).
  Future<GrantAdminErrorKind?> grantAdmin({
    required String emailOrUserId,
    required String note,
  }) async {
    try {
      await _repo.grantPlatformAdmin(
        emailOrUserId: emailOrUserId,
        note: note,
      );
      _invalidateAll();
      return null;
    } on AppError catch (error) {
      return switch (error.arbKey) {
        'platform_admin_team_grant_already' =>
          GrantAdminErrorKind.alreadyAdmin,
        'platform_admin_team_grant_not_found' =>
          GrantAdminErrorKind.notFound,
        _ => GrantAdminErrorKind.generic,
      };
    } catch (_) {
      return GrantAdminErrorKind.generic;
    }
  }

  /// سحب صفة أدمن — null = نجاح؛ حارس الأخير الخادمي له نوعه
  /// الخاص لرسالته المصممة تحت الصف (مرآة الويب).
  Future<RevokeAdminErrorKind?> revokeAdmin(String userId) async {
    try {
      await _repo.revokePlatformAdmin(userId);
      _invalidateAll();
      return null;
    } on AppError catch (error) {
      return error.arbKey == 'platform_admin_team_revoke_last_error'
          ? RevokeAdminErrorKind.lastAdmin
          : RevokeAdminErrorKind.generic;
    } catch (_) {
      return RevokeAdminErrorKind.generic;
    }
  }

  // ——— التذاكر ———

  Future<void> _loadTickets() async {
    state = state.copyWith(tickets: const SectionState());
    try {
      final value = await _repo.adminTickets(state.ticketFilter);
      if (_disposed) return;
      state = state.copyWith(
        tickets: SectionState(
          section: _sectionOf(value),
          value: value,
        ),
      );
    } catch (_) {
      if (_disposed) return;
      state = state.copyWith(
        tickets: const SectionState(section: PanelSectionState.error),
      );
    }
  }

  void setTicketFilter(TicketStatus? status) {
    state = state.copyWith(
      ticketFilter: status,
      clearTicketFilter: status == null,
      clearOpenTicket: true,
      threads: const {},
    );
    unawaited(_loadTickets());
  }

  /// فتح/طيّ تذكرة — الخيط من `SupportRepository` المشترك (§9-5).
  Future<void> toggleTicket(String ticketId) async {
    if (state.openTicketId == ticketId) {
      state = state.copyWith(clearOpenTicket: true);
      return;
    }
    state = state.copyWith(openTicketId: ticketId);
    if (state.threads.containsKey(ticketId)) return;
    await _loadThread(ticketId);
  }

  Future<void> _loadThread(String ticketId) async {
    state = state.copyWith(
      threads: {...state.threads, ticketId: const SectionState()},
    );
    try {
      final thread =
          await ref.read(supportRepositoryProvider).ticketThread(ticketId);
      if (_disposed) return;
      state = state.copyWith(
        threads: {
          ...state.threads,
          ticketId: SectionState(
            section: _sectionOf(thread),
            value: thread,
          ),
        },
      );
    } catch (_) {
      if (_disposed) return;
      state = state.copyWith(
        threads: {
          ...state.threads,
          ticketId: const SectionState(section: PanelSectionState.error),
        },
      );
    }
  }

  Future<void> retryThread(String ticketId) => _loadThread(ticketId);

  /// رد الأدمن على تذكرة — بعد النجاح يُعاد تحميل الخيط والقائمة
  /// (الحالة الجديدة من الخادم — `waiting_teacher` بقاعدة الرد).
  Future<bool> replyToTicket(String ticketId, String body) async {
    try {
      await ref.read(supportRepositoryProvider).replyToTicket(
            ticketId,
            body,
          );
      await _loadThread(ticketId);
      unawaited(_loadTickets());
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> setTicketStatus(String ticketId, TicketStatus status) async {
    try {
      await _repo.setTicketStatus(ticketId, status);
      await _loadThread(ticketId);
      unawaited(_loadTickets());
      return true;
    } catch (_) {
      return false;
    }
  }

  // ——— سجل التدقيق ———

  Future<void> _loadAudit() async {
    state = state.copyWith(audit: const SectionState());
    try {
      final value = await _repo.auditLog(
        limit: state.auditLimit,
        offset: 0,
        teacherId: state.auditTeacherId,
        action: state.auditAction,
      );
      if (_disposed) return;
      state = state.copyWith(
        audit: SectionState(
          section: _sectionOf(value),
          value: value,
        ),
      );
    } catch (_) {
      if (_disposed) return;
      state = state.copyWith(
        audit: const SectionState(section: PanelSectionState.error),
      );
    }
  }

  /// تغيير أي مرشّح يعيد الحدّ لـ٢٠ (سلوك الويب حرفيًا).
  void setAuditFilters({String? teacherId, String? action}) {
    state = state.copyWith(
      auditTeacherId: teacherId,
      clearAuditTeacher: teacherId == null,
      auditAction: action,
      clearAuditAction: action == null,
      auditLimit: 20,
    );
    unawaited(_loadAudit());
  }

  void auditShowMore() {
    state = state.copyWith(auditLimit: state.auditLimit + 20);
    unawaited(_loadAudit());
  }

  // ——— Excel ———

  /// اختيار ملف وتحليله — الأخطاء مصنّفة بمفاتيح ARB من الخدمة.
  Future<void> chooseExcelFile() async {
    state = state.copyWith(
      clearExcelFileError: true,
      excelNoColumns: false,
      clearExcelSummary: true,
    );
    try {
      final parsed =
          await ref.read(adminExcelFileServiceProvider)
              .pickAndParseAllowlistFile();
      if (_disposed || parsed == null) return;
      final mapping = excel.autoMapAllowlistHeaders(parsed.headers);
      final hasContact = mapping.any(
        (f) =>
            f == AllowlistImportField.email ||
            f == AllowlistImportField.phone,
      );
      state = state.copyWith(
        excelFile: parsed,
        excelNoColumns: !hasContact,
      );
    } on AdminExcelFileError catch (e) {
      if (_disposed) return;
      state = state.copyWith(excelFileError: e, clearExcelFile: true);
    }
  }

  /// تشغيل الاستيراد — المنطق النقي في الريبو؛ وبعده سطر تدقيق
  /// `allowlist_imported` (best-effort) + إبطال موحّد.
  Future<void> runExcelImport() async {
    final parsed = state.excelFile;
    if (parsed == null || state.excelImporting) return;
    state = state.copyWith(excelImporting: true);
    try {
      var existing = state.allowlist.value;
      existing ??= await _repo.allowlist();
      final summary = await _repo.runAllowlistImport(
        parsed,
        existing ?? const [],
      );
      await _repo.logAudit('allowlist_imported', {
        'file': parsed.fileName,
        'added': summary.added,
        'duplicates': summary.duplicates,
        'invalid': summary.invalid,
        'failed': summary.failed,
      });
      if (_disposed) return;
      state = state.copyWith(
        excelImporting: false,
        excelSummary: summary,
      );
      _invalidateAll();
    } catch (_) {
      if (_disposed) return;
      state = state.copyWith(excelImporting: false);
    }
  }

  /// مشاركة ملف xlsx مبني (تصدير مساحات/قالب) + تدقيق التصدير.
  Future<bool> shareExcelExport({
    required String fileName,
    required String sheetName,
    required List<String> headers,
    required List<List<Object>> rows,
    required bool auditExport,
  }) async {
    state = state.copyWith(excelExporting: true);
    try {
      await ref.read(adminExcelFileServiceProvider).shareXlsx(
            fileName: fileName,
            sheetName: sheetName,
            headers: headers,
            rows: rows,
          );
      if (auditExport) {
        await _repo.logAudit('workspaces_exported', {'rows': rows.length});
      }
      return true;
    } catch (_) {
      return false;
    } finally {
      if (!_disposed) state = state.copyWith(excelExporting: false);
    }
  }

  // ——— واتساب المنصة (0119) ———

  Future<void> _loadWhatsapp() async {
    state = state.copyWith(whatsapp: const SectionState());
    try {
      final value = await _repo.whatsappOverview();
      if (_disposed) return;
      state = state.copyWith(
        whatsapp: SectionState(
          section: whatsappSectionState(
            pending: false,
            failed: false,
            missing: value == null,
          ),
          value: value,
        ),
      );
    } catch (_) {
      if (_disposed) return;
      state = state.copyWith(
        whatsapp: SectionState(
          section: whatsappSectionState(
            pending: false,
            failed: true,
            missing: false,
          ),
        ),
      );
    }
  }

  /// تسجيل/تبديل/مسح رقم المنصة — موثّق خادميًا؛ النجاح يبطل
  /// الكاش الموحّد (مرآة `useInvalidatePanel` في الويب).
  Future<bool> setPlatformWhatsappNumber({
    required String? displayNumber,
    required String? phoneNumberId,
    required String? wabaId,
    required bool channelEnabled,
  }) async {
    try {
      await _repo.setPlatformWhatsappNumber(
        displayNumber: displayNumber,
        phoneNumberId: phoneNumberId,
        wabaId: wabaId,
        channelEnabled: channelEnabled,
      );
      _invalidateAll();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// ضبط قناة/سقف سنتر — موثّق خادميًا؛ النجاح يبطل الكاش الموحّد.
  Future<bool> setWhatsappCentreSettings(
    WhatsappCentreSettingsInput input,
  ) async {
    try {
      await _repo.setWhatsappCentreSettings(input);
      _invalidateAll();
      return true;
    } catch (_) {
      return false;
    }
  }

  PanelSectionState _sectionOf(Object? value) => panelSectionStateFor(
        failed: false,
        missing: value == null,
      );
}

/// قرار قسم من قيمة قد تكون null — غياب المهاجرة «قريبًا» يسبق
/// أي خطأ (القاعدة النقية في طبقة البيانات).
PanelSectionState panelSectionStateFor({
  required bool failed,
  required bool missing,
}) =>
    panelSectionState(pending: false, failed: failed, missing: missing);

final platformAdminSectionsViewModelProvider = NotifierProvider<
    PlatformAdminSectionsViewModel, PlatformAdminSectionsState>(
  PlatformAdminSectionsViewModel.new,
);
