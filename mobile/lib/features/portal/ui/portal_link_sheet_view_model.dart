// فيوموديلا شيتَي إدارة روابط البوابة (D2/D4/D5) — مرآة
// PortalLinkSheet.tsx + StudentPortalLinkSheet.tsx. قاعدة مشتركة
// للسلوك المتطابق، وكل شيت فيوموديله 1:1 مع واجهته.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/portal/data/portal_repository.dart';
import 'package:mister/features/portal/domain/models/portal.dart';
import 'package:mister/features/portal/domain/portal_helpers.dart';
import 'package:mister/features/portal/domain/token_lifecycle.dart';
import 'package:mister/features/settings/data/settings_repository.dart';
import 'package:mister/features/settings/domain/models/teacher_settings.dart'
    as settings_model;

typedef PortalLinkSheetArg = ({String teacherId, String studentId});

/// حالة شيت رابط بوابة — نفس أقسام الويب: توليد/شرح كلمة السر (D2)،
/// قائمة الروابط (D5)، وقسم حساب الدخول.
class PortalLinkSheetState {
  const PortalLinkSheetState({
    this.tokens = const UiState.loading(),
    this.isOwner = false,
    this.hasPasswordAccount = false,
    this.account,
    this.targetId,
    this.targetKnown = false,
    this.ttlDays = tokenTtlDays,
    this.generating = false,
    this.freshRawToken,
    this.freshDays = tokenTtlDays,
    this.generateError = false,
    this.revoking = false,
    this.showAllTokens = false,
    this.accountSaving = false,
    this.justSetUsername,
    this.justSetPassword,
    this.revokeErrorTick = 0,
    this.accountErrorTick = 0,
    this.sessionsRevokedTick = 0,
  });

  final UiState<List<PortalTokenRow>> tokens;

  /// توليد الرابط للمالك فقط (MR-D51) — المساعد يرى ملاحظة مصممة.
  final bool isOwner;

  /// (D2) حساب كلمة سر قائم — الشيت يعرض الشرح بدل التوليد.
  /// أثناء التحميل/الفشل يبقى false (لا إخفاء على حالة مجهولة).
  final bool hasPasswordAccount;
  final PortalAccount? account;

  /// guardian_id أو student_id لقسم حساب الدخول.
  final String? targetId;

  /// هل حُسم الهدف؟ (ولي الأمر: بعد قراءة الارتباط؛ الطالب: دائمًا)
  final bool targetKnown;
  final int ttlDays;
  final bool generating;

  /// الرمز الخام بعد التوليد مباشرة — يعيش في الحالة فقط ولا يُحفظ.
  final String? freshRawToken;
  final int freshDays;
  final bool generateError;
  final bool revoking;
  final bool showAllTokens;
  final bool accountSaving;

  /// بيانات الدخول بعد الحفظ مباشرة (لإرسالها واتساب مرة واحدة).
  final String? justSetUsername;
  final String? justSetPassword;

  /// عدّادات أحداث للتوستات في الواجهة.
  final int revokeErrorTick;
  final int accountErrorTick;
  final int sessionsRevokedTick;

  bool get hasActiveToken => switch (tokens) {
        UiData<List<PortalTokenRow>>(:final value) =>
          value.any((t) => t.status() == TokenStatus.active),
        _ => false,
      };

  PortalLinkSheetState copyWith({
    UiState<List<PortalTokenRow>>? tokens,
    bool? isOwner,
    bool? hasPasswordAccount,
    PortalAccount? account,
    bool clearAccount = false,
    String? targetId,
    bool clearTargetId = false,
    bool? targetKnown,
    int? ttlDays,
    bool? generating,
    String? freshRawToken,
    bool clearFresh = false,
    int? freshDays,
    bool? generateError,
    bool? revoking,
    bool? showAllTokens,
    bool? accountSaving,
    String? justSetUsername,
    String? justSetPassword,
    bool clearJustSet = false,
    int? revokeErrorTick,
    int? accountErrorTick,
    int? sessionsRevokedTick,
  }) =>
      PortalLinkSheetState(
        tokens: tokens ?? this.tokens,
        isOwner: isOwner ?? this.isOwner,
        hasPasswordAccount: hasPasswordAccount ?? this.hasPasswordAccount,
        account: clearAccount ? null : (account ?? this.account),
        targetId: clearTargetId ? null : (targetId ?? this.targetId),
        targetKnown: targetKnown ?? this.targetKnown,
        ttlDays: ttlDays ?? this.ttlDays,
        generating: generating ?? this.generating,
        freshRawToken:
            clearFresh ? null : (freshRawToken ?? this.freshRawToken),
        freshDays: freshDays ?? this.freshDays,
        generateError: generateError ?? this.generateError,
        revoking: revoking ?? this.revoking,
        showAllTokens: showAllTokens ?? this.showAllTokens,
        accountSaving: accountSaving ?? this.accountSaving,
        justSetUsername:
            clearJustSet ? null : (justSetUsername ?? this.justSetUsername),
        justSetPassword:
            clearJustSet ? null : (justSetPassword ?? this.justSetPassword),
        revokeErrorTick: revokeErrorTick ?? this.revokeErrorTick,
        accountErrorTick: accountErrorTick ?? this.accountErrorTick,
        sessionsRevokedTick: sessionsRevokedTick ?? this.sessionsRevokedTick,
      );
}

/// القاعدة المشتركة — الفروق الحقيقية (جدول التوكنات، مطابقة
/// الحساب، هدف قسم الحساب) خطافات في كل شيت.
abstract class PortalLinkSheetViewModelBase
    extends FamilyNotifier<PortalLinkSheetState, PortalLinkSheetArg> {
  PortalAccountRole get role;

  PortalRepository get _repo => ref.read(portalRepositoryProvider);
  SettingsRepository get _settings => ref.read(settingsRepositoryProvider);

  String get _teacherId => arg.teacherId;

  settings_model.PortalAccessSettings? _accessSettings;

  Future<List<PortalTokenRow>> fetchTokens();
  Future<String> createToken(int ttlDays);
  Future<void> revokeToken(String tokenId);

  /// هدف قسم حساب الدخول + مطابقة الحساب القائم (D2).
  Future<String?> resolveTargetId();
  bool accountMatches(PortalAccount account, String? targetId);

  @override
  PortalLinkSheetState build(PortalLinkSheetArg arg) {
    Future.microtask(load);
    return const PortalLinkSheetState();
  }

  Future<void> load() async {
    await Future.wait([
      _loadTokens(),
      _loadAccountsAndTarget(),
      _loadSettings(),
      _loadOwner(),
    ]);
  }

  Future<void> _loadTokens() async {
    try {
      final rows = await fetchTokens();
      // الويب يرتب خادميًا created_at تنازليًا — نفس النتيجة هنا.
      rows.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      state = state.copyWith(tokens: UiState.data(rows));
    } on AppError catch (e) {
      state = state.copyWith(tokens: UiState.error(e));
    } catch (_) {
      state = state.copyWith(tokens: UiState.error(AppError.unknown()));
    }
  }

  Future<void> _loadAccountsAndTarget() async {
    try {
      final results = await Future.wait([
        _repo.accounts(_teacherId),
        resolveTargetId(),
      ]);
      final accounts = results[0] as List<PortalAccount>;
      final targetId = results[1] as String?;
      PortalAccount? account;
      for (final a in accounts) {
        if (accountMatches(a, targetId)) {
          account = a;
          break;
        }
      }
      state = state.copyWith(
        hasPasswordAccount: account != null,
        account: account,
        clearAccount: account == null,
        targetId: targetId,
        clearTargetId: targetId == null,
        targetKnown: true,
      );
    } catch (_) {
      // (D2) فشل قراءة الحسابات/الارتباط: يبقى عرض التوليد كما هو —
      // لا إخفاء بناءً على حالة مجهولة، ولا خطأ خام.
      state = state.copyWith(targetKnown: true);
    }
  }

  Future<void> _loadSettings() async {
    try {
      final settings = await _settings.get(_teacherId);
      _accessSettings =
          settings_model.PortalAccessSettings.fromSettings(settings);
      state = state.copyWith(ttlDays: _accessSettings!.ttlDays);
    } catch (_) {
      // افتراضي 30 يبقى — فشل الإعدادات لا يكسر الشيت.
    }
  }

  Future<void> _loadOwner() async {
    try {
      final workspace =
          await ref.read(teacherRepositoryProvider).currentWorkspace();
      final uid = ref.read(authGatewayProvider).currentUserId;
      state = state.copyWith(
        isOwner: uid != null && workspace.ownerUserId == uid,
      );
    } catch (_) {
      state = state.copyWith(isOwner: false);
    }
  }

  void setTtlDays(int days) =>
      state = state.copyWith(ttlDays: settings_model.clampTtlDays(days));

  void showAllTokens() => state = state.copyWith(showAllTokens: true);

  Future<void> generate() async {
    if (state.generating) return;
    final ttl = state.ttlDays;
    state = state.copyWith(generating: true, generateError: false);
    try {
      final rawToken = await createToken(ttl);
      state = state.copyWith(
        generating: false,
        freshRawToken: rawToken,
        freshDays: ttl,
      );
      // اختيار المدة يُحفظ افتراضيًا للروابط الجاية (3A-385) —
      // best-effort: فشله لا يلغي الرابط المولّد.
      final access = _accessSettings;
      if (access != null && access.ttlDays != ttl) {
        try {
          await _settings.updatePortalAccess(
            _teacherId,
            access.copyWith(ttlDays: ttl),
          );
          _accessSettings = access.copyWith(ttlDays: ttl);
        } catch (_) {}
      }
      await _loadTokens();
      // توليد رابط ولي الأمر قد ينشئ الارتباط — حدّث الهدف والحساب.
      await _loadAccountsAndTarget();
    } catch (_) {
      state = state.copyWith(generating: false, generateError: true);
    }
  }

  Future<void> revoke(String tokenId) async {
    if (state.revoking) return;
    state = state.copyWith(revoking: true);
    try {
      await revokeToken(tokenId);
      state = state.copyWith(revoking: false);
      await _loadTokens();
    } catch (_) {
      state = state.copyWith(
        revoking: false,
        revokeErrorTick: state.revokeErrorTick + 1,
      );
    }
  }

  Future<void> setPassword(String password) async {
    final targetId = state.targetId;
    if (targetId == null || state.accountSaving) return;
    if (portalPasswordProblem(password) != null) return;
    state = state.copyWith(accountSaving: true, clearJustSet: true);
    try {
      final result =
          await _repo.upsertAccount(_teacherId, role, targetId, password);
      state = state.copyWith(
        accountSaving: false,
        justSetUsername: result.username,
        justSetPassword: password,
      );
      await _loadAccountsAndTarget();
    } catch (_) {
      state = state.copyWith(
        accountSaving: false,
        accountErrorTick: state.accountErrorTick + 1,
      );
    }
  }

  void clearJustSet() => state = state.copyWith(clearJustSet: true);

  Future<void> toggleAccountActive() async {
    final account = state.account;
    if (account == null || state.accountSaving) return;
    state = state.copyWith(accountSaving: true);
    try {
      await _repo.setAccountActive(account.id, !account.isActive);
      state = state.copyWith(accountSaving: false);
      await _loadAccountsAndTarget();
    } catch (_) {
      state = state.copyWith(
        accountSaving: false,
        accountErrorTick: state.accountErrorTick + 1,
      );
    }
  }

  Future<void> revokeSessions() async {
    final account = state.account;
    if (account == null || state.accountSaving) return;
    state = state.copyWith(accountSaving: true);
    try {
      await _repo.revokeAccountSessions(account.id);
      state = state.copyWith(
        accountSaving: false,
        sessionsRevokedTick: state.sessionsRevokedTick + 1,
      );
    } catch (_) {
      state = state.copyWith(
        accountSaving: false,
        accountErrorTick: state.accountErrorTick + 1,
      );
    }
  }
}

/// شيت رابط بوابة ولي الأمر — مطابقة الحساب بـguardian_id (D2).
class GuardianLinkSheetViewModel extends PortalLinkSheetViewModelBase {
  @override
  PortalAccountRole get role => PortalAccountRole.guardian;

  @override
  Future<List<PortalTokenRow>> fetchTokens() async {
    final rows = await ref
        .read(portalRepositoryProvider)
        .guardianTokens(arg.teacherId, studentId: arg.studentId);
    return rows.map(PortalTokenRow.fromGuardian).toList();
  }

  @override
  Future<String> createToken(int ttlDays) async {
    final result = await ref.read(portalRepositoryProvider).createGuardianToken(
          arg.teacherId,
          arg.studentId,
          ttlDays: ttlDays,
        );
    return result.rawToken;
  }

  @override
  Future<void> revokeToken(String tokenId) => ref
      .read(portalRepositoryProvider)
      .revokeGuardianToken(arg.teacherId, tokenId);

  @override
  Future<String?> resolveTargetId() => ref
      .read(portalRepositoryProvider)
      .guardianIdForStudent(arg.teacherId, arg.studentId);

  @override
  bool accountMatches(PortalAccount account, String? targetId) =>
      targetId != null && account.guardianId == targetId;
}

/// شيت رابط بوابة الطالب — مطابقة الحساب بـstudent_id (D2).
class StudentLinkSheetViewModel extends PortalLinkSheetViewModelBase {
  @override
  PortalAccountRole get role => PortalAccountRole.student;

  @override
  Future<List<PortalTokenRow>> fetchTokens() async {
    final rows = await ref
        .read(portalRepositoryProvider)
        .studentTokens(arg.teacherId, studentId: arg.studentId);
    return rows.map(PortalTokenRow.fromStudent).toList();
  }

  @override
  Future<String> createToken(int ttlDays) async {
    final result = await ref.read(portalRepositoryProvider).createStudentToken(
          arg.teacherId,
          arg.studentId,
          ttlDays: ttlDays,
        );
    return result.rawToken;
  }

  @override
  Future<void> revokeToken(String tokenId) => ref
      .read(portalRepositoryProvider)
      .revokeStudentToken(arg.teacherId, tokenId);

  @override
  Future<String?> resolveTargetId() async => arg.studentId;

  @override
  bool accountMatches(PortalAccount account, String? targetId) =>
      account.studentId == arg.studentId;
}

final guardianLinkSheetViewModelProvider = NotifierProvider.family<
    GuardianLinkSheetViewModel, PortalLinkSheetState, PortalLinkSheetArg>(
  GuardianLinkSheetViewModel.new,
);

final studentLinkSheetViewModelProvider = NotifierProvider.family<
    StudentLinkSheetViewModel, PortalLinkSheetState, PortalLinkSheetArg>(
  StudentLinkSheetViewModel.new,
);
