// فيوموديل وضع البوابات — عقود v2.1 §8-5 (مرآة PortalPage.tsx /
// StudentPortalPage.tsx في الويب). آلة الحالات: رابط ← جلسة محفوظة ←
// دخول ← منتقي طالب ← نظرة (ولي/طالب)؛ وبطاقة حساب (claim أو إدارة
// جلسة) تحت النظرة. لا Supabase مباشر — الريبو/الخدمة هما SSOT.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/finance/domain/models/payment.dart';
import 'package:mister/features/portal/data/portal_error_mapper.dart';
import 'package:mister/features/portal/domain/models/portal.dart';
import 'package:mister/features/portal/domain/portal_helpers.dart';

/// خطوة وضع البوابة الحالية (centrePicker — تعدد السناتر 0099).
enum PortalModeStep { login, centrePicker, picker, overview, message }

/// رسالة مصممة بلا بيانات (رابط ناقص / حساب بلا طلاب).
enum PortalModeMessage { incompleteLink, noStudents }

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
    this.notificationsFailed = false,
    this.choices = const [],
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

  /// فشل قسم التنبيهات وحده (عزل الأقسام — باقي النظرة يعمل).
  final bool notificationsFailed;

  /// سناتر الاختيار عند تعدد المطابقات (0099).
  final List<PortalLoginChoice> choices;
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
    bool? notificationsFailed,
    List<PortalLoginChoice>? choices,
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
        notificationsFailed: notificationsFailed ?? this.notificationsFailed,
        choices: choices ?? this.choices,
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

  // اعتماد الدخول أثناء اختيار السنتر — ذاكرة الفيوموديل فقط،
  // لا يُحفظ في أي تخزين (كما حالة نموذج الويب حرفيًا).
  String? _pendingUsername;
  String? _pendingPassword;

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
        info = await ref.read(portalAuthServiceProvider).sessionStudents(saved);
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
          _base(PortalModeStep.message).copyWith(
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
      state = UiState.error(e);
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
      // عزل فشل الأقسام كما استعلامات الويب المستقلة: النظرة أساسية،
      // وفشل التنبيهات/الإثباتات لا يُسقط باقي الصفحة — قسم التنبيهات
      // يعرض رسالة خطئه المصممة، والإثباتات قائمة فارغة بنموذجها.
      final overview = await repo.overviewByToken(credential, studentId!);
      PortalNotificationsResult? notifs;
      var notifsFailed = false;
      var proofs = const <PortalProof>[];
      await Future.wait([
        () async {
          try {
            notifs = await repo.notifications(credential, studentId);
          } catch (_) {
            notifsFailed = true;
          }
        }(),
        () async {
          try {
            proofs = await repo.proofs(credential, studentId);
          } catch (_) {
            proofs = const [];
          }
        }(),
      ]);
      state = UiState.data(
        _base(PortalModeStep.overview).copyWith(
          sessionStudents: sessionStudents ?? _sessionStudents(),
          guardianOverview: overview,
          notifications: notifs,
          notificationsFailed: notifsFailed,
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

  /// دخول بحساب (اسم دخول + كلمة سر) — عند تعدد السناتر (0099) يعرض
  /// المنتقي بدل خطأ التوجيه، وإلا يحفظ الجلسة ويتابع للمنتقي/النظرة.
  /// الخطأ يُرمى AppError ليعرضه النموذج (نمط group_form_sheet).
  Future<void> login(String username, String password) async {
    final auth = ref.read(portalAuthServiceProvider);
    final outcome = await auth.loginStart(username, password);
    switch (outcome.kind) {
      case LoginOutcomeKind.choices:
        _pendingUsername = username;
        _pendingPassword = password;
        state = UiState.data(
          _base(PortalModeStep.centrePicker).copyWith(choices: outcome.choices),
        );
        return;
      case LoginOutcomeKind.error:
        throw mapPortalAuthError(outcome.message, 'portal_login_error');
      case LoginOutcomeKind.session:
        await _completeLogin(outcome.result!);
    }
  }

  /// إكمال الدخول باختيار سنتر — فشله يرجع لنموذج الدخول بالرسالة.
  Future<void> chooseCentre(String accountId) async {
    final username = _pendingUsername;
    final password = _pendingPassword;
    if (username == null || password == null) return;
    try {
      final result = await ref
          .read(portalAuthServiceProvider)
          .loginChoose(username, password, accountId);
      _pendingUsername = null;
      _pendingPassword = null;
      await _completeLogin(result);
    } on AppError {
      _pendingUsername = null;
      _pendingPassword = null;
      state = UiState.data(_base(PortalModeStep.login));
      rethrow;
    }
  }

  /// رجوع من منتقي السنتر لتعديل بيانات الدخول.
  void backToLogin() {
    _pendingUsername = null;
    _pendingPassword = null;
    state = UiState.data(_base(PortalModeStep.login));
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
      state = UiState.error(e);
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

  /// إرسال إثبات دفع — الصورة بايتات جاهزة (الاختيار من ملف خارج النطاق
  /// هنا: بلا image_picker — انظر F2-T5B-SCREENS-DETAIL.md).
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
    final proofs =
        await ref.read(portalRepositoryProvider).proofs(credential, studentId);
    state = UiState.data(data.value.copyWith(proofs: proofs));
  }
}

final portalModeViewModelProvider = NotifierProvider.family<PortalModeViewModel,
    UiState<PortalModeData>, PortalModeArgs>(
  PortalModeViewModel.new,
);
