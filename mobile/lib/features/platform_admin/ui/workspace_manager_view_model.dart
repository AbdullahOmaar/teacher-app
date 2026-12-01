import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/plan/domain/models/entitlements.dart';
import 'package:mister/features/platform_admin/data/platform_admin_repository.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_core_models.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_panel_models.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_sections_view_model.dart';
import 'package:mister/features/platform_admin/ui/platform_admin_view_model.dart';

/// بيانات شاشة إدارة مساحة عمل واحدة — مرآة `WorkspaceManager`
/// في الويب (عقود §9-4 v3.9 — F3-T7).
class WorkspaceManagerData {
  const WorkspaceManagerData({
    required this.workspace,
    this.overrides = const SectionState(),
    this.entitlements = const SectionState(),
    this.templates = const [],
  });

  final PlatformWorkspace workspace;

  /// تجاوزات الحساب — null جاهز = 0059 غائبة ⇒ «قريبًا».
  final SectionState<List<AccountOverrideRow>> overrides;

  /// الاستحقاقات الفعّالة — null جاهز = لا حمولة ⇒ تلميح «قريبًا»
  /// داخل البلوك (سلوك الويب حرفيًا).
  final SectionState<EffectiveEntitlements> entitlements;

  /// القوالب (لتطبيق قالب جاهز) — فشل تحميلها = قائمة فارغة.
  final List<RoleTemplate> templates;

  WorkspaceManagerData copyWith({
    PlatformWorkspace? workspace,
    SectionState<List<AccountOverrideRow>>? overrides,
    SectionState<EffectiveEntitlements>? entitlements,
    List<RoleTemplate>? templates,
  }) =>
      WorkspaceManagerData(
        workspace: workspace ?? this.workspace,
        overrides: overrides ?? this.overrides,
        entitlements: entitlements ?? this.entitlements,
        templates: templates ?? this.templates,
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
        state = UiState.error(AppError.unknown());
        return;
      }
      state = UiState.data(WorkspaceManagerData(workspace: workspace));
      await Future.wait([_loadOverrides(), _loadEntitlements(), _loadTemplates()]);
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
}

final workspaceManagerViewModelProvider = NotifierProvider.family<
    WorkspaceManagerViewModel, UiState<WorkspaceManagerData>, String>(
  WorkspaceManagerViewModel.new,
);
