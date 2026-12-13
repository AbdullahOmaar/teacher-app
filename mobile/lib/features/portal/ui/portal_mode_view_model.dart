// فيوموديل وضع البوابات — عقود v2.1 §8-5 (مرآة PortalPage.tsx /
// StudentPortalPage.tsx في الويب). آلة الحالات: رابط ← جلسة محفوظة ←
// دخول ← منتقي طالب ← نظرة (ولي/طالب)؛ وبطاقة حساب (claim أو إدارة
// جلسة) تحت النظرة. لا Supabase مباشر — الريبو/الخدمة هما SSOT.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/finance/domain/models/payment.dart';
import 'package:mister/features/portal/domain/models/portal.dart';
import 'package:mister/features/portal/domain/portal_helpers.dart';

/// خطوة وضع البوابة الحالية.
enum PortalModeStep { login, picker, overview, message }

/// رسالة مصممة بلا بيانات (رابط ناقص / حساب بلا طلاب / رابط ميت).
/// deadLink (D147): اعتماد منتهٍ/ملغي/مقفل بعد تعيين كلمة سر —
/// رسالة انتهاء + بطاقة دخول، لا خطأ عام بإعادة محاولة.
enum PortalModeMessage { incompleteLink, noStudents, deadLink }

/// بيانات وضع البوابة — خطوة واحدة + محتواها.
class PortalModeData {
  const PortalModeData({
    required this.step,
    required this.role,
    this.sessionStudents = const [],
    this.pickedStudentId,
    this.guardianOverview,
    this.studentOverview,
    this.notifications,
    this.proofs = const [],
    this.rawToken,
    this.studentId,
    this.hasSession = false,
    this.sessionToken,
    this.justClaimed = false,
    this.claimedUsername,
    this.claimLinkClosed = false,
    this.message,
  });

  final PortalModeStep step;
  final PortalAccountRole role;
  final List<PortalSessionStudent> sessionStudents;
  final String? pickedStudentId;
  final PortalOverview? guardianOverview;
  final StudentPortalOverview? studentOverview;
  final PortalNotificationsResult? notifications;
  final List<PortalProof> proofs;
  final String? rawToken;
  final String? studentId;
  final bool hasSession;
  final String? sessionToken;
  final bool justClaimed;
  final String? claimedUsername;
  final bool claimLinkClosed;
  final PortalModeMessage? message;

  PortalModeData copyWith({
    PortalModeStep? step,
    PortalAccountRole? role,
    List<PortalSessionStudent>? sessionStudents,
    String? pickedStudentId,
    PortalOverview? guardianOverview,
    StudentPortalOverview? studentOverview,
    PortalNotificationsResult? notifications,
    List<PortalProof>? proofs,
    String? rawToken,
    String? studentId,
    bool? hasSession,
    String? sessionToken,
    bool? justClaimed,
    String? claimedUsername,
    bool? claimLinkClosed,
    PortalModeMessage? message,
  }) =>
      PortalModeData(
        step: step ?? this.step,
        role: role ?? this.role,
        sessionStudents: sessionStudents ?? this.sessionStudents,
        pickedStudentId: pickedStudentId ?? this.pickedStudentId,
        guardianOverview: guardianOverview ?? this.guardianOverview,
        studentOverview: studentOverview ?? this.studentOverview,
        notifications: notifications ?? this.notifications,
        proofs: proofs ?? this.proofs,
        rawToken: rawToken ?? this.rawToken,
        studentId: studentId ?? this.studentId,
        hasSession: hasSession ?? this.hasSession,
        sessionToken: sessionToken ?? this.sessionToken,
        justClaimed: justClaimed ?? this.justClaimed,
        claimedUsername: claimedUsername ?? this.claimedUsername,
        claimLinkClosed: claimLinkClosed ?? this.claimLinkClosed,
        message: message ?? this.message,
      );
}

/// مدخلات وضع البوابة من المسار: الدور + معرّف الطالب + التوكن الخام.
typedef PortalModeArgs = ({
  PortalAccountRole role,
  String? studentId,
  String? rawToken,
});

/// فيوموديل وضع البوابات (family بمدخلات المسار).
class PortalModeViewModel
    extends FamilyNotifier<UiState<PortalModeData>, PortalModeArgs> {
  String? _sessionToken;
  String? _pickedStudentId;

  PortalAccountRole get _role => arg.role;

  @override
  UiState<PortalModeData> build(PortalModeArgs arg) {
    Future.microtask(load);
    return const UiState.loading();
  }

  PortalModeData _base(PortalModeStep step) => PortalModeData(
        step: step,
        role: _role,
        sessionStudents: _sessionStudents(),
        pickedStudentId: _pickedStudentId,
        rawToken: _rawToken(),
        studentId: _pickedStudentId ?? arg.studentId,
        hasSession: _sessionToken != null,
        sessionToken: _sessionToken,
      );

  List<PortalSessionStudent> _sessionStudents() {
    final data = state;
    if (data is UiData<PortalModeData>) return data.value.sessionStudents;
    return const [];
  }

  String? _rawToken() {
    final data = state;
    if (data is UiData<PortalModeData>) return data.value.rawToken;
    return arg.rawToken;
  }

  /// D147: خطأ اعتماد ميت من النظرة يتحول لرسالة انتهاء + بطاقة
  /// دخول (مرآة الويب) — لا حالة خطأ عامة بإعادة محاولة. أي خطأ
  /// آخر (شبكة/مجهول) يبقى UiError قابلًا لإعادة المحاولة.
  bool _isDeadLink(AppError e) => e.arbKey == 'portal_link_invalid_error';

  UiState<PortalModeData> _deadLinkState() => UiState.data(
        _base(PortalModeStep.message)
            .copyWith(message: PortalModeMessage.deadLink),
      );

  Future<void> load() async {
    state = const UiState.loading();
    try {
      // رابط ولي أمر بلا معرّف طالب = رابط ناقص (رسالة الويب حرفيًا).
      if (_role == PortalAccountRole.guardian &&
          arg.rawToken != null &&
          arg.studentId == null) {
        state = UiState.data(
          _base(PortalModeStep.message)
              .copyWith(message: PortalModeMessage.incompleteLink),
        );
        return;
      }
      // رابط كامل: النظرة مباشرة بالتوكن (بلا حساب).
      if (arg.rawToken != null) {
        await _loadOverview(
          credential: arg.rawToken!,
          studentId: arg.studentId,
        );
        return;
      }
      // بلا رابط: جلسة محفوظة أم دخول؟
      final store = ref.read(portalSessionStoreProvider);
      final saved = await store.read(_role);
      if (saved == null) {
        state = UiState.data(_base(PortalModeStep.login));
        return;
      }
      _sessionToken = saved;
      PortalLoginResult info;
      try {
        info = await ref
            .read(portalAuthServiceProvider)
            .sessionStudents(saved);
      } on AppError {
        // الجلسة المحفوظة ماتت خادميًا — امسحها محليًا وارجع للدخول
        // (مرآة الويب: catch ← clearPortalSessionToken).
        await store.clear(_role);
        _sessionToken = null;
        state = UiState.data(_base(PortalModeStep.login));
        return;
      }
      if (info.students.isEmpty) {
        state = UiState.data(
          _base(PortalModeStep.message)
              .copyWith(
                sessionStudents: info.students,
                message: PortalModeMessage.noStudents,
              ),
        );
        return;
      }
      if (info.students.length == 1) {
        _pickedStudentId = info.students.single.id;
        await _loadOverview(
          credential: saved,
          studentId: info.students.single.id,
          sessionStudents: info.students,
        );
        return;
      }
      state = UiState.data(
        _base(PortalModeStep.picker).copyWith(sessionStudents: info.students),
      );
    } on AppError catch (e) {
      state = _isDeadLink(e) ? _deadLinkState() : UiState.error(e);
    } catch (_) {
      state = UiState.error(AppError.unknown());
    }
  }

  /// تحميل النظرة (ولي/طالب) + التنبيهات والإثباتات لولي الأمر بالتوازي.
  Future<void> _loadOverview({
    required String credential,
    required String? studentId,
    List<PortalSessionStudent>? sessionStudents,
  }) async {
    final repo = ref.read(portalRepositoryProvider);
    if (_role == PortalAccountRole.guardian) {
      final results = await Future.wait([
        repo.overviewByToken(credential, studentId!),
        repo.notifications(credential, studentId),
        repo.proofs(credential, studentId),
      ]);
      final overview = results[0] as PortalOverview;
      final notifs = results[1] as PortalNotificationsResult;
      final proofs = results[2] as List<PortalProof>;
      state = UiState.data(
        _base(PortalModeStep.overview).copyWith(
          sessionStudents: sessionStudents ?? _sessionStudents(),
          guardianOverview: overview,
          notifications: notifs,
          proofs: proofs,
          rawToken: credential,
          studentId: studentId,
        ),
      );
    } else {
      final overview = await repo.studentOverview(credential);
      state = UiState.data(
        _base(PortalModeStep.overview).copyWith(
          sessionStudents: sessionStudents ?? _sessionStudents(),
          studentOverview: overview,
          rawToken: credential,
          studentId: studentId,
        ),
      );
    }
  }

  /// دخول بحساب (اسم دخول + كلمة سر) — يحفظ الجلسة ويتابع للمنتقي/النظرة.
  /// الخطأ يُرمى AppError ليعرضه النموذج (نمط group_form_sheet).
  Future<List<PortalLoginChoice>> login(String username, String password) async {
    final outcome = await ref.read(portalAuthServiceProvider).login(username, password);
    switch (outcome) {
      case PortalLoginChoices(:final choices):
        return choices;
      case PortalLoginSession(:final result):
        await _completeLogin(result);
        return const [];
    }
  }

  Future<void> chooseCentre(String username, String password, String accountId) async {
    final result = await ref.read(portalAuthServiceProvider).chooseCentre(username, password, accountId);
    await _completeLogin(result);
  }

  Future<void> _completeLogin(PortalLoginResult result) async {
    if (result.sessionToken == null) throw AppError.unknown();
    _sessionToken = result.sessionToken;
    await ref
        .read(portalSessionStoreProvider)
        .save(_role, result.sessionToken!);
    if (result.students.isEmpty) {
      state = UiState.data(
        _base(PortalModeStep.message).copyWith(
          sessionStudents: result.students,
          hasSession: true,
          sessionToken: _sessionToken,
          message: PortalModeMessage.noStudents,
        ),
      );
      return;
    }
    if (result.students.length == 1) {
      _pickedStudentId = result.students.single.id;
      await _loadOverview(
        credential: result.sessionToken!,
        studentId: result.students.single.id,
        sessionStudents: result.students,
      );
      return;
    }
    state = UiState.data(
      _base(PortalModeStep.picker).copyWith(
        sessionStudents: result.students,
        hasSession: true,
        sessionToken: _sessionToken,
      ),
    );
  }

  /// اختيار طالب من المنتقي (جلسة متعددة الأبناء).
  Future<void> pickStudent(String studentId) async {
    _pickedStudentId = studentId;
    state = const UiState.loading();
    try {
      await _loadOverview(
        credential: _sessionToken ?? arg.rawToken!,
        studentId: studentId,
      );
    } on AppError catch (e) {
      state = _isDeadLink(e) ? _deadLinkState() : UiState.error(e);
    } catch (_) {
      state = UiState.error(AppError.unknown());
    }
  }

  /// تعيين كلمة سر من رابط (claim) — يستهلك الرابط ويفتح جلسة فورًا (0056).
  /// الشكل القديم (legacy) يبقي الرابط صالحًا. تحقق كلمة السر عميلًا أولًا.
  Future<void> claim(String password) async {
    final problem = portalPasswordProblem(password);
    if (problem != null) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'portal_account_password_problem',
      );
    }
    final auth = ref.read(portalAuthServiceProvider);
    final outcome = _role == PortalAccountRole.guardian
        ? await auth.claimGuardian(
            rawToken: arg.rawToken!,
            studentId: arg.studentId!,
            password: password,
          )
        : await auth.claimStudent(rawToken: arg.rawToken!, password: password);
    final data = state;
    if (data is! UiData<PortalModeData>) return;
    if (outcome.kind == ClaimKind.session && outcome.sessionToken != null) {
      _sessionToken = outcome.sessionToken;
      await ref
          .read(portalSessionStoreProvider)
          .save(_role, outcome.sessionToken!);
      state = UiState.data(
        data.value.copyWith(
          hasSession: true,
          sessionToken: _sessionToken,
          justClaimed: true,
          claimedUsername: outcome.username,
          claimLinkClosed: true,
        ),
      );
    } else {
      state = UiState.data(
        data.value.copyWith(
          justClaimed: true,
          claimedUsername: outcome.username,
          claimLinkClosed: false,
        ),
      );
    }
  }

  /// تغيير كلمة سر الجلسة (قديمة + جديدة) — يبطل باقي الجلسات خادميًا.
  Future<void> changePassword(String oldPassword, String newPassword) async {
    final problem = portalPasswordProblem(newPassword);
    if (problem != null) {
      throw const AppError(
        kind: AppErrorKind.validation,
        arbKey: 'portal_account_password_problem',
      );
    }
    await ref.read(portalAuthServiceProvider).changePassword(
          _sessionToken!,
          oldPassword,
          newPassword,
        );
  }

  /// خروج — أفضل جهد: الفشل لا يمنع مسح التوكن محليًا (عقد الخدمة).
  Future<void> logout() async {
    final token = _sessionToken;
    if (token != null) {
      await ref.read(portalAuthServiceProvider).logout(token);
    }
    await ref.read(portalSessionStoreProvider).clear(_role);
    _sessionToken = null;
    _pickedStudentId = null;
    state = UiState.data(_base(PortalModeStep.login));
  }

  /// تعليم كل التنبيهات كمقروءة — يعيد تحميل التنبيهات.
  Future<void> markAllNotificationsRead() async {
    final data = state;
    if (data is! UiData<PortalModeData>) return;
    final credential = data.value.rawToken;
    final studentId = data.value.studentId;
    if (credential == null || studentId == null) return;
    await ref
        .read(portalRepositoryProvider)
        .markNotificationsRead(credential, studentId);
    final notifs = await ref
        .read(portalRepositoryProvider)
        .notifications(credential, studentId);
    state = UiState.data(data.value.copyWith(notifications: notifs));
  }

  /// إرسال إثبات دفع — الصورة بايتات جاهزة من ProofImagePicker في
  /// الـView (مرآة نموذج الويب)؛ بعد النجاح تُعاد قراءة السجل.
  Future<void> submitProof({
    required double amount,
    required PaymentMethod method,
    required List<int> imageBytes,
    required String ext,
  }) async {
    final data = state;
    if (data is! UiData<PortalModeData>) return;
    final credential = data.value.rawToken;
    final studentId = data.value.studentId;
    if (credential == null || studentId == null) return;
    await ref.read(portalRepositoryProvider).submitProof(
          credential,
          studentId,
          amount: amount,
          method: method,
          imageBytes: imageBytes,
          ext: ext,
        );
    final proofs = await ref
        .read(portalRepositoryProvider)
        .proofs(credential, studentId);
    state = UiState.data(data.value.copyWith(proofs: proofs));
  }
}

final portalModeViewModelProvider = NotifierProvider.family<
    PortalModeViewModel, UiState<PortalModeData>, PortalModeArgs>(
  PortalModeViewModel.new,
);
