import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/plan/domain/models/entitlements.dart';
import 'package:mister/features/platform_admin/data/platform_admin_repository.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_core_models.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_panel_models.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_centre_excel.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_usage.dart';
import 'package:mister/features/students/data/bulk_import_errors.dart';
import 'package:mister/features/students/domain/models/bulk_import.dart';
import 'package:mister/features/students/import/data/student_import_service.dart';
import 'package:mister/features/students/import/domain/import_logic.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_sections_view_model.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_view_model.dart';

/// بيانات شاشة إدارة مساحة عمل واحدة — مرآة `WorkspaceManager`
/// في الويب (عقود §9-4 v3.9 — F3-T7).
class WorkspaceManagerData {
  const WorkspaceManagerData({
    required this.workspace,
    this.notFound = false,
    this.overrides = const SectionState(),
    this.entitlements = const SectionState(),
    this.templates = const [],
    this.usage = const SectionState(),
    this.centreRequested = false,
    this.centre = const SectionState(),
    this.centreImporting = false,
    this.centreImportResult,
    this.centreImportError,
  });

  /// مساحة العمل — null فقط في حالة [notFound] المصممة.
  final PlatformWorkspace? workspace;

  /// المدرس غير موجود (حُذف/رابط قديم) — بطاقة مصممة لا خطأ عام.
  final bool notFound;

  /// تجاوزات الحساب — null جاهز = 0059 غائبة ⇒ «قريبًا».
  final SectionState<List<AccountOverrideRow>> overrides;

  /// الاستحقاقات الفعّالة — null جاهز = لا حمولة ⇒ تلميح «قريبًا»
  /// داخل البلوك (سلوك الويب حرفيًا).
  final SectionState<EffectiveEntitlements> entitlements;

  /// القوالب (لتطبيق قالب جاهز) — فشل تحميلها = قائمة فارغة.
  final List<RoleTemplate> templates;

  /// استخدام مساحة العمل — null جاهز = 0062 غائبة ⇒ «قريبًا».
  final SectionState<AdminUsageSummary> usage;

  /// لقطة المركز لا تُجلب إلا بطلب صريح (الجلب يُسجَّل تدقيقياً).
  final bool centreRequested;
  final SectionState<CentreExportData> centre;
  final bool centreImporting;
  final FileImportResult? centreImportResult;

  /// مفتاح ARB لخطأ الاستيراد المصمم (قريبًا/عام) — null = لا خطأ.
  final String? centreImportError;

  WorkspaceManagerData copyWith({
    PlatformWorkspace? workspace,
    bool? notFound,
    SectionState<List<AccountOverrideRow>>? overrides,
    SectionState<EffectiveEntitlements>? entitlements,
    List<RoleTemplate>? templates,
    SectionState<AdminUsageSummary>? usage,
    bool? centreRequested,
    SectionState<CentreExportData>? centre,
    bool? centreImporting,
    FileImportResult? centreImportResult,
    bool clearCentreImportResult = false,
    String? centreImportError,
    bool clearCentreImportError = false,
  }) =>
      WorkspaceManagerData(
        workspace: workspace ?? this.workspace,
        notFound: notFound ?? this.notFound,
        overrides: overrides ?? this.overrides,
        entitlements: entitlements ?? this.entitlements,
        templates: templates ?? this.templates,
        usage: usage ?? this.usage,
        centreRequested: centreRequested ?? this.centreRequested,
        centre: centre ?? this.centre,
        centreImporting: centreImporting ?? this.centreImporting,
        centreImportResult: clearCentreImportResult
            ? null
            : (centreImportResult ?? this.centreImportResult),
        centreImportError: clearCentreImportError
            ? null
            : (centreImportError ?? this.centreImportError),
      );
}

/// فيوموديل مدير مساحة العمل — كل فعل بلا رجوع متسامح، وبعده
/// إعادة تحميل المدير + إبطال موحّد للوحة (العقد §9-4).
class WorkspaceManagerViewModel
    extends FamilyNotifier<UiState<WorkspaceManagerData>, String> {
  bool _disposed = false;

  PlatformAdminRepository get _repo =>
      ref.read(platformAdminRepositoryProvider);

  @override
  UiState<WorkspaceManagerData> build(String teacherId) {
    ref.onDispose(() => _disposed = true);
    Future.microtask(load);
    return const UiState.loading();
  }

  Future<void> load() async {
    state = const UiState.loading();
    try {
      final workspaces = await _repo.workspaces();
      PlatformWorkspace? workspace;
      if (workspaces != null) {
        for (final w in workspaces) {
          if (w.teacherId == arg) workspace = w;
        }
      }
      if (workspace == null) {
        // قائمة جاهزة بلا هذا المدرس = غير موجود (بطاقة مصممة)؛
        // قائمة غائبة أصلاً (مهاجرة) = خطأ مصمم قابل لإعادة المحاولة.
        state = workspaces == null
            ? UiState.error(AppError.unknown())
            : const UiState.data(
                WorkspaceManagerData(workspace: null, notFound: true),
              );
        return;
      }
      state = UiState.data(WorkspaceManagerData(workspace: workspace));
      await Future.wait([
        _loadOverrides(),
        _loadEntitlements(),
        _loadTemplates(),
        _loadUsage(),
      ]);
    } on AppError catch (e) {
      state = UiState.error(e);
    } catch (_) {
      state = UiState.error(AppError.unknown());
    }
  }

  Future<void> _loadOverrides() async {
    try {
      final value = await _repo.overrides(arg);
      if (_disposed || state is! UiData<WorkspaceManagerData>) return;
      final data = (state as UiData<WorkspaceManagerData>).value;
      state = UiState.data(
        data.copyWith(
          overrides: SectionState(
            section: panelSectionStateFor(
              failed: false,
              missing: value == null,
            ),
            value: value,
          ),
        ),
      );
    } catch (_) {
      if (_disposed || state is! UiData<WorkspaceManagerData>) return;
      final data = (state as UiData<WorkspaceManagerData>).value;
      state = UiState.data(
        data.copyWith(
          overrides: const SectionState(
            section: PanelSectionState.error,
          ),
        ),
      );
    }
  }

  Future<void> _loadEntitlements() async {
    try {
      final value = await ref.read(planRepositoryProvider).myEntitlements(arg);
      if (_disposed || state is! UiData<WorkspaceManagerData>) return;
      final data = (state as UiData<WorkspaceManagerData>).value;
      state = UiState.data(
        data.copyWith(
          entitlements: SectionState(
            section: panelSectionStateFor(
              failed: false,
              missing: value == null,
            ),
            value: value,
          ),
        ),
      );
    } on AppError catch (e) {
      if (_disposed || state is! UiData<WorkspaceManagerData>) return;
      final data = (state as UiData<WorkspaceManagerData>).value;
      // غياب المخطط (0058/0059) ⇒ لا حمولة ⇒ «قريبًا» داخل البلوك.
      final missing = e.arbKey == 'common_schema_missing';
      state = UiState.data(
        data.copyWith(
          entitlements: SectionState(
            section: missing
                ? PanelSectionState.comingSoon
                : PanelSectionState.error,
          ),
        ),
      );
    } catch (_) {
      if (_disposed || state is! UiData<WorkspaceManagerData>) return;
      final data = (state as UiData<WorkspaceManagerData>).value;
      state = UiState.data(
        data.copyWith(
          entitlements: const SectionState(
            section: PanelSectionState.error,
          ),
        ),
      );
    }
  }

  Future<void> _loadTemplates() async {
    try {
      final value = await _repo.roleTemplates();
      if (_disposed || state is! UiData<WorkspaceManagerData>) return;
      final data = (state as UiData<WorkspaceManagerData>).value;
      state = UiState.data(data.copyWith(templates: value ?? const []));
    } catch (_) {
      // فشل القوالب لا يكسر المدير — بلوك التطبيق يعرض فراغه.
    }
  }

  /// بعد أي فعل ناجح: تحديث المدير + إبطال اللوحة موحّدًا.
  Future<void> _afterAction() async {
    ref.read(platformAdminViewModelProvider.notifier).invalidatePanel();
    unawaited(
      ref.read(platformAdminSectionsViewModelProvider.notifier).load(),
    );
    final workspaces = await _repo.workspaces();
    if (_disposed || state is! UiData<WorkspaceManagerData>) return;
    final data = (state as UiData<WorkspaceManagerData>).value;
    if (workspaces != null) {
      for (final w in workspaces) {
        if (w.teacherId == arg) {
          state = UiState.data(data.copyWith(workspace: w));
        }
      }
    }
    await Future.wait([_loadOverrides(), _loadEntitlements()]);
  }

  Future<bool> setAccountActivated(bool activated, String reason) async {
    try {
      await _repo.setAccountActivated(arg, activated, reason);
      await _afterAction();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> assignPlan(PlanSlug plan, String? trialEndsAt) async {
    try {
      await _repo.setSubscriptionPlan(arg, plan, trialEndsAt);
      await _afterAction();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// تمديد التجربة — يرجع نهاية التجربة الجديدة عند النجاح.
  Future<String?> extendTrial(int days, String reason) async {
    try {
      final newEnd = await _repo.extendTrial(arg, days, reason);
      await _afterAction();
      return newEnd;
    } catch (_) {
      return null;
    }
  }

  /// تفعيل مدرّس بخيار باقة (الأربعة) — اعتماد + باقة في فعل
  /// واحد موثّق (0090).
  Future<bool> activateTeacher(ActivationChoice choice, String reason) async {
    try {
      await _repo.activateTeacher(arg, choice, reason);
      await _afterAction();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> addOverride(OverrideInput input) async {
    try {
      await _repo.setOverride(input);
      await _afterAction();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> revokeOverride(String overrideId) async {
    try {
      await _repo.revokeOverride(overrideId);
      await _afterAction();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// تطبيق قالب جاهز — يرجع عدد التجاوزات المكتوبة عند النجاح.
  Future<List<String>?> applyTemplate({
    required String templateId,
    required String reason,
    String? expiresAt,
  }) async {
    try {
      final written = await _repo.applyRoleTemplate(
        templateId: templateId,
        teacherId: arg,
        reason: reason,
        expiresAt: expiresAt,
      );
      await _afterAction();
      return written;
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadUsage() async {
    try {
      final value = await _repo.usageSummary(arg);
      if (_disposed || state is! UiData<WorkspaceManagerData>) return;
      final data = (state as UiData<WorkspaceManagerData>).value;
      state = UiState.data(
        data.copyWith(
          usage: SectionState(
            section: panelSectionStateFor(
              failed: false,
              missing: value == null,
            ),
            value: value,
          ),
        ),
      );
    } catch (_) {
      if (_disposed || state is! UiData<WorkspaceManagerData>) return;
      final data = (state as UiData<WorkspaceManagerData>).value;
      state = UiState.data(
        data.copyWith(
          usage: const SectionState(section: PanelSectionState.error),
        ),
      );
    }
  }

  /// جلب لقطة المركز بطلب صريح — النداء نفسه يُسجَّل في التدقيق.
  Future<void> loadCentre() async {
    if (state is! UiData<WorkspaceManagerData>) return;
    var data = (state as UiData<WorkspaceManagerData>).value;
    state = UiState.data(
      data.copyWith(
        centreRequested: true,
        centre: const SectionState(),
        clearCentreImportResult: true,
        clearCentreImportError: true,
      ),
    );
    try {
      final value = await _repo.centreExport(arg);
      if (_disposed || state is! UiData<WorkspaceManagerData>) return;
      data = (state as UiData<WorkspaceManagerData>).value;
      state = UiState.data(
        data.copyWith(
          centre: SectionState(
            section: panelSectionStateFor(
              failed: false,
              missing: value == null,
            ),
            value: value,
          ),
        ),
      );
    } catch (_) {
      if (_disposed || state is! UiData<WorkspaceManagerData>) return;
      data = (state as UiData<WorkspaceManagerData>).value;
      state = UiState.data(
        data.copyWith(
          centre: const SectionState(section: PanelSectionState.error),
        ),
      );
    }
  }

  /// استيراد طلاب المركز من ملف مصنّف — نفس محاسبة محرك المدرس
  /// (جاهز فقط، المكرر يُتخطى) عبر نقطة دخول الأدمن الموثّقة؛
  /// غياب 0117 = «قريبًا» مصممة لا مسار رجوع أبداً.
  Future<void> importCentreStudents({
    required List<ClassifiedRow> classified,
    required String? groupId,
    required String Function(String firstName) guardianNameFor,
  }) async {
    if (state is! UiData<WorkspaceManagerData>) return;
    var data = (state as UiData<WorkspaceManagerData>).value;
    if (data.centreImporting) return;
    state = UiState.data(
      data.copyWith(
        centreImporting: true,
        clearCentreImportResult: true,
        clearCentreImportError: true,
      ),
    );
    try {
      var skipped = 0;
      final rows = <BulkImportRow>[];
      final byRowNumber = <int, ClassifiedRow>{};
      for (final c in classified) {
        if (c.status != ImportRowStatus.ready) {
          skipped += 1;
          continue;
        }
        final row = c.row;
        byRowNumber[row.rowNumber] = c;
        rows.add(
          BulkImportRow(
            rowNumber: row.rowNumber,
            student: BulkStudentInput(
              name: row.name,
              grade: row.grade,
              school: row.school,
              phone: row.phone,
              guardianName:
                  row.guardianName ??
                  guardianNameFor(row.name.split(RegExp(r'\s+')).first),
              guardianPhone: row.guardianPhone,
              levelNote: row.levelNote,
            ),
            enrollments: groupId == null
                ? const []
                : [
                    AtomicEnrollmentInput(
                      groupId: groupId,
                      priceOverride: c.priceOverride,
                    ),
                  ],
            publicCode: row.code,
          ),
        );
      }
      final outcomes = await _repo.importStudentsBulkAdmin(arg, rows);
      var created = 0;
      var enrolled = 0;
      var failed = 0;
      final errors = <ImportFailureLine>[];
      final seen = <int>{};
      for (final outcome in outcomes) {
        seen.add(outcome.rowNumber);
        final c = byRowNumber[outcome.rowNumber];
        if (!outcome.ok) {
          failed += 1;
          errors.add(
            ImportFailureLine(
              rowNumber: outcome.rowNumber,
              name: c?.row.name ?? '',
              reason:
                  mapBulkImportRowError(
                    outcome.errorMarker,
                    code: c?.row.code,
                  ) ??
                  const ImportReason('students_imp_api_add_failed'),
            ),
          );
          continue;
        }
        created += 1;
        if (groupId != null) enrolled += 1;
      }
      for (final row in rows) {
        if (seen.contains(row.rowNumber)) continue;
        failed += 1;
        errors.add(
          ImportFailureLine(
            rowNumber: row.rowNumber,
            name: byRowNumber[row.rowNumber]?.row.name ?? '',
            reason: const ImportReason('students_imp_api_add_failed'),
          ),
        );
      }
      if (_disposed || state is! UiData<WorkspaceManagerData>) return;
      data = (state as UiData<WorkspaceManagerData>).value;
      state = UiState.data(
        data.copyWith(
          centreImporting: false,
          centreImportResult: FileImportResult(
            created: created,
            enrolled: enrolled,
            skipped: skipped,
            failed: failed,
            errors: errors,
          ),
        ),
      );
      // تحديث عدّادات اللوحة ولقطة المركز (الطلاب الجدد داخلها).
      ref.read(platformAdminViewModelProvider.notifier).invalidatePanel();
      unawaited(loadCentre());
    } on CentreImportUnavailable {
      if (_disposed || state is! UiData<WorkspaceManagerData>) return;
      data = (state as UiData<WorkspaceManagerData>).value;
      state = UiState.data(
        data.copyWith(
          centreImporting: false,
          centreImportError:
              'platform_admin_centre_excel_coming_soon',
        ),
      );
    } catch (_) {
      if (_disposed || state is! UiData<WorkspaceManagerData>) return;
      data = (state as UiData<WorkspaceManagerData>).value;
      state = UiState.data(
        data.copyWith(
          centreImporting: false,
          centreImportError: 'platform_admin_centre_excel_error',
        ),
      );
    }
  }
}

final workspaceManagerViewModelProvider = NotifierProvider.family<
    WorkspaceManagerViewModel, UiState<WorkspaceManagerData>, String>(
  WorkspaceManagerViewModel.new,
);
