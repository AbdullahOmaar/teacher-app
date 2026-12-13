import 'dart:async';

import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/auth/data/auth_gateway.dart';
import 'package:mister/features/auth/data/teacher_repository.dart';
import 'package:mister/features/auth/domain/models/teacher.dart';

/// وهمي TeacherRepository لاختبارات شاشة مفتاح المساعد — مساحة
/// عمل واحدة بمالك قابل للضبط (افتراضيًا `owner-uid`).
/// (F3-T12: `extraWorkspaces` لمساحات إضافية في لقطات المراكز،
/// و`errorToThrow`/`failCurrentWorkspaceTimes` لسيناريوهات
/// الخطأ ونافذة السماح.)
class FakeTeacherRepository implements TeacherRepository {
  FakeTeacherRepository({
    this.ownerUserId = 'owner-uid',
    this.handle,
    this.extraWorkspaces = const [],
    this.errorToThrow,
    this.failCurrentWorkspaceTimes = 0,
  });

  final String ownerUserId;

  /// الاسم العام (0085) — null = لم يُدَّعَ بعد (F3-T5: يُمرَّر
  /// `me_tagryby` لمطابقة صف الديمو الحي).
  final String? handle;

  /// خطأ يرميه `currentWorkspace()` — null = ينجح (F3-T10:
  /// فشل التحميل الأول قبل تحديد الملكية — حاجب QA #187).
  AppError? workspaceError;

  /// مساحات إضافية تُلحق بقائمة `listWorkspaces` (عضويات).
  final List<Teacher> extraWorkspaces;

  /// خطأ يُرمى من `currentWorkspace`/`switchWorkspace`/
  /// `createAccountProfile` (null = بلا خطأ).
  Object? errorToThrow;

  /// عدد مرات فشل `currentWorkspace` بـ`noTeacher` قبل النجاح
  /// (محاكاة ملف يظهر أثناء نافذة السماح).
  int failCurrentWorkspaceTimes;

  Teacher get workspace => Teacher(
        id: 'fake-teacher',
        ownerUserId: ownerUserId,
        displayName: 'مدرّس تجريبي',
        handle: handle,
        createdAt: DateTime(2026, 11, 28),
        updatedAt: DateTime(2026, 11, 28),
      );

  @override
  Future<Teacher> currentWorkspace() async {
    final error = workspaceError;
    if (error != null) throw error;
    if (failCurrentWorkspaceTimes > 0) {
      failCurrentWorkspaceTimes--;
      throw AppError.noTeacher();
    }
    final e = errorToThrow;
    if (e != null) throw e;
    return workspace;
  }

  @override
  Stream<String> get workspaceChanged => const Stream.empty();

  @override
  Future<Teacher?> managedCentre() async => workspace;

  /// عضوية قابلة للضبط في الاختبارات — null = مالك (الافتراضي).
  TeacherMember? membership;

  @override
  Future<TeacherMember?> currentMembership() async => membership;

  @override
  Future<List<Teacher>> listWorkspaces() async => [
        workspace,
        ...extraWorkspaces,
      ];

  @override
  Future<void> switchWorkspace(String teacherId) async {
    final e = errorToThrow;
    if (e != null) throw e;
  }

  @override
  Future<List<TeacherMember>> listMembers(String teacherId) async =>
      const [];

  @override
  Future<Teacher> createAccountProfile({required String displayName}) async {
    final e = errorToThrow;
    if (e != null) throw e;
    return workspace;
  }

  @override
  Future<Teacher> ensureOwnProfile({
    required String displayName,
    String? phone,
    String? handle,
  }) async {
    final e = errorToThrow;
    if (e != null) throw e;
    return workspace;
  }

  @override
  Future<DateTime?> accountDeletedAt() async => null;

  @override
  Future<void> savePendingHandle(String teacherId, String handle) async {}

  @override
  Future<void> applyPendingHandleIfActivated(Teacher teacher) async {}
}

/// وهمي AuthGateway لاختبارات شاشة مفتاح المساعد — معرّف
/// المستخدم الحالي قابل للضبط (افتراضيًا `owner-uid` = المالك)،
/// والبريد قابل للضبط لكشف الديمو (افتراضيًا null = غير ديمو).
class FakeAuthGateway implements AuthGateway {
  FakeAuthGateway({
    this.currentUserId = 'owner-uid',
    this.currentUserEmail,
    this.currentUserCreatedAt,
  });

  @override
  Future<void> signInWithGoogle() async {}

  @override
  final String? currentUserId;

  @override
  final String? currentUserEmail;

  @override
  final DateTime? currentUserCreatedAt;

  @override
  Future<void> signInWithPassword({
    required String email,
    required String password,
  }) async {}

  @override
  Future<void> signOut() async {}

  @override
  Future<void> resetPasswordForEmail(String email) async {}

  @override
  Future<void> signInWithPhoneOtp(String phoneE164) async {}

  @override
  Future<void> verifyPhoneOtp({
    required String phoneE164,
    required String code,
  }) async {}

  @override
  Future<void> linkPhone(String phoneE164) async {}

  @override
  Future<void> confirmPhoneLink({
    required String phoneE164,
    required String code,
  }) async {}


  @override
  Future<void> verifyRecoveryCode({
    required String email,
    required String code,
  }) async {}

  @override
  Future<void> adoptRecoverySession(String refreshToken) async {}

  @override
  Future<void> exchangeRecoveryCode(String code) async {}

  @override
  Future<void> updatePassword(String newPassword) async {}

  @override
  bool get hasSession => currentUserId != null;
  @override
  Future<SignUpGatewayResult> signUpWithPassword({
    required String email,
    required String password,
    required String displayName,
    String? phone,
  }) async =>
      (hasSession: true, userId: 'user-1');

  @override
  Future<String?> verifySignUpCode({
    required String email,
    required String code,
  }) async =>
      'user-1';

  @override
  Future<void> resendSignUpConfirmation(String email) async {}

  @override
  Map<String, dynamic>? get currentUserMetadata => null;

  @override
  String? get currentUserPhone => null;

  @override
  Stream<bool> get authStateChanges => Stream.value(currentUserId != null);
}
