import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/features/platform_admin/data/platform_admin_repository.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_core_models.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_support_models.dart';
import 'package:mister/features/platform_admin/domain/platform_admin_states.dart';

/// حالة قسم واحد في اللوحة — قرارها النقي `panelSectionState`
/// في طبقة البيانات (تحميل → «قريبًا» → خطأ → جاهز).
class SectionState<T> {
  const SectionState({this.section = PanelSectionState.loading, this.value});

  final PanelSectionState section;
  final T? value;

  bool get isReady => section == PanelSectionState.ready;

  SectionState<T> copyWith({PanelSectionState? section, T? value}) =>
      SectionState<T>(
        section: section ?? this.section,
        value: value ?? this.value,
      );
}

/// حالة شاشة أدمن المنصة (البوابة + أقسام لوحة القيادة) —
/// فيوموديل F3-T7 (عقود §9-4 v3.9).
///
/// الكاش (ميثاق الجودة بند ٣ + عقد §9-4): النظرة والمؤشرات
/// `staleTime` ٥ دقائق (كاش 0097) — إعادة الدخول خلالها لا تعيد
/// النداء؛ وأي فعل إداري (هنا أو في فيوموديل الأقسام/المدير)
/// يبطل الكل موحّدًا عبر [invalidatePanel].
class PlatformAdminPanelState {
  const PlatformAdminPanelState({
    this.gate = AdminGateState.loading,
    this.overview = const SectionState(),
    this.dashboard = const SectionState(),
    this.indicators = const SectionState(),
    this.workspaces = const SectionState(),
    this.devices = const SectionState(),
    this.appHealth,
    this.dbHealth,
    this.backupLoading = true,
    this.backupFailed = false,
    this.backupAt,
    this.deviceBusy = false,
  });

  final AdminGateState gate;
  final SectionState<PlatformOverview> overview;
  final SectionState<PlatformDashboard> dashboard;
  final SectionState<PlatformIndicators> indicators;
  final SectionState<List<PlatformWorkspace>> workspaces;
  final SectionState<List<AdminDevice>> devices;

  /// null = الفحص جارٍ (الفحص لا يرمي أبدًا — الفشل قيمة مصممة).
  final HealthProbeResult? appHealth;
  final HealthProbeResult? dbHealth;

  /// آخر نسخة: تحميل/فشل/قيمة (null بعد التحميل = «لسه مش مفعّلة»).
  final bool backupLoading;
  final bool backupFailed;
  final String? backupAt;

  /// فعل جهاز (توثيق/إلغاء) جارٍ — الشريط والقسم يتجمدان لحظيًا.
  final bool deviceBusy;

  /// أول جهاز غير موثوق — مصدر شريط التنبيه (بلا زر تجاهل:
  /// يختفي بالتوثيق أو الإلغاء فقط).
  AdminDevice? get untrustedDevice {
    final list = devices.value;
    if (list == null) return null;
    for (final device in list) {
      if (!device.trusted) return device;
    }
    return null;
  }

  PlatformAdminPanelState copyWith({
    AdminGateState? gate,
    SectionState<PlatformOverview>? overview,
    SectionState<PlatformDashboard>? dashboard,
    SectionState<PlatformIndicators>? indicators,
    SectionState<List<PlatformWorkspace>>? workspaces,
    SectionState<List<AdminDevice>>? devices,
    HealthProbeResult? appHealth,
    HealthProbeResult? dbHealth,
    bool? backupLoading,
    bool? backupFailed,
    String? backupAt,
    bool clearBackupAt = false,
    bool? deviceBusy,
  }) =>
      PlatformAdminPanelState(
        gate: gate ?? this.gate,
        overview: overview ?? this.overview,
        dashboard: dashboard ?? this.dashboard,
        indicators: indicators ?? this.indicators,
        workspaces: workspaces ?? this.workspaces,
        devices: devices ?? this.devices,
        appHealth: appHealth ?? this.appHealth,
        dbHealth: dbHealth ?? this.dbHealth,
        backupLoading: backupLoading ?? this.backupLoading,
        backupFailed: backupFailed ?? this.backupFailed,
        backupAt: clearBackupAt ? null : (backupAt ?? this.backupAt),
        deviceBusy: deviceBusy ?? this.deviceBusy,
      );
}

class PlatformAdminViewModel extends Notifier<PlatformAdminPanelState> {
  /// مهلة نضارة النظرة/المؤشرات — ٥ دقائق (كاش 0097 في العقد).
  static const Duration staleTime = Duration(minutes: 5);

  DateTime? _overviewLoadedAt;
  DateTime? _indicatorsLoadedAt;
  bool _deviceEnsured = false;
  bool _disposed = false;
  StreamSubscription<bool>? _authSubscription;

  PlatformAdminRepository get _repo =>
      ref.read(platformAdminRepositoryProvider);

  @override
  PlatformAdminPanelState build() {
    ref.onDispose(() {
      _disposed = true;
      _authSubscription?.cancel();
    });
    Future.microtask(_initGate);
    return const PlatformAdminPanelState();
  }

  /// البوابة بالترتيب الحرفي (عقد §9-4): جلسة قائمة أولًا، ثم
  /// `my_platform_admin` وحده (مهلة 8s داخل التنفيذ — أي فشل ⇒
  /// مرفوض)، ثم تسجيل الجهاز خلفية غير حاجب. بلا تحقق بخطوتين
  /// إطلاقًا (قرار مالك 2026-11-28).
  Future<void> _initGate() async {
    final auth = ref.read(authGatewayProvider);
    _authSubscription = auth.authStateChanges.listen((signedIn) {
      if (!signedIn && state.gate == AdminGateState.allowed) {
        state = state.copyWith(gate: AdminGateState.signedOut);
      }
    });
    final hasSession = auth.currentUserId != null;
    state = state.copyWith(
      gate: adminGateState(
        sessionLoading: false,
        hasSession: hasSession,
        adminPending: hasSession,
        isAdmin: false,
      ),
    );
    if (!hasSession) return;
    final isAdmin = await _repo.isPlatformAdmin();
    if (_disposed) return;
    state = state.copyWith(
      gate: adminGateState(
        sessionLoading: false,
        hasSession: true,
        adminPending: false,
        isAdmin: isAdmin,
      ),
    );
    if (isAdmin) {
      unawaited(load());
      unawaited(_ensureDevice());
    }
  }

  /// تسجيل الجهاز الحالي مرة لكل دخول — best-effort: الفشل أو
  /// الغياب لا يكسر اللوحة أبدًا (العقد §9-4).
  Future<void> _ensureDevice() async {
    if (_deviceEnsured) return;
    _deviceEnsured = true;
    try {
      await _repo.ensureCurrentDevice();
    } catch (_) {
      // تجاهل مقصود وموثّق في العقد: التسجيل خلفية غير حاجب.
    }
    if (!_disposed) unawaited(_loadDevices());
  }

  /// تحميل أقسام اللوحة — كل قسم مستقل (فشل قسم لا يسقط الباقي).
  Future<void> load({bool force = false}) async {
    final now = ref.read(nowProvider)();
    final overviewFresh = !force &&
        _overviewLoadedAt != null &&
        now.difference(_overviewLoadedAt!) < staleTime &&
        state.overview.isReady;
    final indicatorsFresh = !force &&
        _indicatorsLoadedAt != null &&
        now.difference(_indicatorsLoadedAt!) < staleTime &&
        state.indicators.isReady;
    await Future.wait([
      if (!overviewFresh) _loadOverview(),
      _loadDashboard(),
      if (!indicatorsFresh) _loadIndicators(),
      _loadWorkspaces(),
      _loadDevices(),
      runHealthChecks(),
    ]);
  }

  /// إبطال موحّد بعد أي فعل إداري: كل الأقسام تُعاد قراءتها
  /// (مرآة `useInvalidatePanel` في الويب — العقد §9-4).
  void invalidatePanel() {
    _overviewLoadedAt = null;
    _indicatorsLoadedAt = null;
    if (state.gate == AdminGateState.allowed) {
      unawaited(load(force: true));
    }
  }

  Future<void> _loadOverview() async {
    state = state.copyWith(
      overview: const SectionState<PlatformOverview>(),
    );
    try {
      final value = await _repo.overview();
      _overviewLoadedAt = ref.read(nowProvider)();
      state = state.copyWith(
        overview: SectionState(
          section: PanelSectionState.ready,
          value: value,
        ),
      );
    } catch (_) {
      state = state.copyWith(
        overview: const SectionState<PlatformOverview>(
          section: PanelSectionState.error,
        ),
      );
    }
  }

  Future<void> _loadDashboard() async {
    state = state.copyWith(
      dashboard: const SectionState<PlatformDashboard>(),
    );
    try {
      final value = await _repo.dashboard();
      state = state.copyWith(
        dashboard: SectionState(
          section: panelSectionState(
            pending: false,
            failed: false,
            missing: value == null,
          ),
          value: value,
        ),
      );
    } catch (_) {
      state = state.copyWith(
        dashboard: const SectionState<PlatformDashboard>(
          section: PanelSectionState.error,
        ),
      );
    }
  }

  Future<void> _loadIndicators() async {
    state = state.copyWith(
      indicators: const SectionState<PlatformIndicators>(),
    );
    try {
      final value = await _repo.indicators();
      _indicatorsLoadedAt = ref.read(nowProvider)();
      state = state.copyWith(
        indicators: SectionState(
          section: panelSectionState(
            pending: false,
            failed: false,
            missing: value == null,
          ),
          value: value,
        ),
      );
    } catch (_) {
      state = state.copyWith(
        indicators: const SectionState<PlatformIndicators>(
          section: PanelSectionState.error,
        ),
      );
    }
  }

  Future<void> _loadWorkspaces() async {
    state = state.copyWith(
      workspaces: const SectionState<List<PlatformWorkspace>>(),
    );
    try {
      final value = await _repo.workspaces();
      state = state.copyWith(
        workspaces: SectionState(
          section: panelSectionState(
            pending: false,
            failed: false,
            missing: value == null,
          ),
          value: value,
        ),
      );
    } catch (_) {
      state = state.copyWith(
        workspaces: const SectionState<List<PlatformWorkspace>>(
          section: PanelSectionState.error,
        ),
      );
    }
  }

  Future<void> _loadDevices() async {
    state = state.copyWith(
      devices: const SectionState<List<AdminDevice>>(),
    );
    try {
      final value = await _repo.adminDevices();
      state = state.copyWith(
        devices: SectionState(
          section: panelSectionState(
            pending: false,
            failed: false,
            missing: value == null,
          ),
          value: value,
        ),
      );
    } catch (_) {
      state = state.copyWith(
        devices: const SectionState<List<AdminDevice>>(
          section: PanelSectionState.error,
        ),
      );
    }
  }

  /// فحوص السلامة الحية + آخر نسخة — تُشغَّل عند فتح القسم وعند
  /// «إعادة الفحص». الفحصان لا يرميان أبدًا (الفشل قيمة مصممة).
  Future<void> runHealthChecks() async {
    state = state.copyWith(backupLoading: true, backupFailed: false);
    final results = await Future.wait([
      _repo.checkAppHealth(),
      _repo.checkDbHealth(),
    ]);
    await _loadBackup();
    if (_disposed) return;
    state = state.copyWith(appHealth: results[0], dbHealth: results[1]);
  }

  Future<void> _loadBackup() async {
    try {
      final value = await _repo.lastBackupAt();
      if (_disposed) return;
      state = state.copyWith(
        backupLoading: false,
        backupFailed: false,
        backupAt: value,
        clearBackupAt: value == null,
      );
    } catch (_) {
      if (_disposed) return;
      state = state.copyWith(backupLoading: false, backupFailed: true);
    }
  }

  /// تفعيل مدرس معلّق من لوحة القيادة (كنترول مضمّن — مرآة
  /// الويب) — بعده إبطال موحّد فتختفي الصف من المعلّقة.
  Future<bool> activateTeacher(
    String teacherId,
    ActivationChoice choice,
    String reason,
  ) async {
    try {
      await _repo.activateTeacher(teacherId, choice, reason);
      invalidatePanel();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// توثيق جهاز — بعده إبطال موحّد (الشريط يختفي وحده).
  Future<bool> trustDevice(String deviceId) async {
    state = state.copyWith(deviceBusy: true);
    try {
      final ok = await _repo.trustDevice(deviceId);
      if (ok) invalidatePanel();
      return ok;
    } catch (_) {
      return false;
    } finally {
      if (!_disposed) state = state.copyWith(deviceBusy: false);
    }
  }

  /// إلغاء جهاز — يحذف الصف فقط ولا يفصل الجلسات (حدّ العقد).
  Future<bool> revokeDevice(String deviceId) async {
    state = state.copyWith(deviceBusy: true);
    try {
      final ok = await _repo.revokeDevice(deviceId);
      if (ok) invalidatePanel();
      return ok;
    } catch (_) {
      return false;
    } finally {
      if (!_disposed) state = state.copyWith(deviceBusy: false);
    }
  }
}

final platformAdminViewModelProvider =
    NotifierProvider<PlatformAdminViewModel, PlatformAdminPanelState>(
  PlatformAdminViewModel.new,
);

/// مدخل الأدمن في الإعدادات: يظهر بس لما `isPlatformAdmin()`
/// ترجع true (إخفاء عرض — الـRPC هو التفويض، العقد §9-4).
/// فشل/غياب ⇒ مخفي (يفشل مغلقًا زي البوابة).
final platformAdminEntryProvider = FutureProvider.autoDispose<bool>(
  (ref) async {
    if (ref.watch(authGatewayProvider).currentUserId == null) return false;
    return ref.watch(platformAdminRepositoryProvider).isPlatformAdmin();
  },
);
