import 'dart:async';

import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/attendance/data/attendance_repository.dart';
import 'package:mister/features/attendance/domain/models/attendance.dart';
import 'package:mister/features/auth/data/auth_repository.dart';
import 'package:mister/features/schedule/domain/models/session.dart';
import 'package:mister/features/auth/data/google_provider_gate.dart';

/// وهميات F1-T5/F1-T7 لاختبارات الدخول والحضور — بنفس واجهات
/// العقد حرفيًا، وبلا أي خادم (نمط وهميات المشروع).

/// ريبو مصادقة وهمي: نجاح افتراضي، وفشل قابل للضبط، وتيار جلسة
/// يبثّ عند الدخول/الخروج.
class FakeAuthRepository implements AuthRepository {
  @override
  Future<void> signInWithGoogle() async {}

  @override
  Future<GoogleGateState> googleGateState() async =>
      GoogleGateState.unavailable;

  int signInCalls = 0;
  AppError? signInError;
  AppError? confirmSignUpError;
  AppError? resetError;
  AppError? recoveryCodeError;
  AppError? adoptLinkError;
  AppError? updatePasswordError;
  String? lastEmail;
  String? lastResetEmail;
  String? lastRecoveryCode;
  String? lastAdoptedLink;
  String? lastNewPassword;
  bool signedIn = false;

  final StreamController<bool> _authChanges =
      StreamController<bool>.broadcast();

  @override
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    signInCalls++;
    final error = signInError;
    if (error != null) throw error;
    lastEmail = email;
    signedIn = true;
    _authChanges.add(true);
  }

  @override
  Future<void> signOut() async {
    signedIn = false;
    _authChanges.add(false);
  }

  @override
  Future<void> requestPasswordResetEmail(String email) async {
    final error = resetError;
    if (error != null) throw error;
    lastResetEmail = email;
  }

  @override
  Future<void> confirmRecoveryWithCode({
    required String email,
    required String code,
  }) async {
    final error = recoveryCodeError;
    if (error != null) throw error;
    lastRecoveryCode = code;
    signedIn = true;
    _authChanges.add(true);
  }

  @override
  Future<void> adoptRecoveryLink(String rawLink) async {
    final error = adoptLinkError;
    if (error != null) throw error;
    lastAdoptedLink = rawLink;
    signedIn = true;
    _authChanges.add(true);
  }

  @override
  Future<void> updatePassword(String newPassword) async {
    final error = updatePasswordError;
    if (error != null) throw error;
    lastNewPassword = newPassword;
  }

  @override
  bool get isSignedIn => signedIn;

  @override
  Stream<bool> get authStateChanges => _authChanges.stream;

  SignUpOutcome signUpOutcome = SignUpOutcome.entered;
  AppError? signUpError;
  String? lastSignUpEmail;
  String? lastConfirmedCode;
  int resendCalls = 0;

  @override
  Future<SignUpOutcome> signUpWithEmail({
    required String email,
    required String password,
    required String displayName,
    String? phone,
  }) async {
    final error = signUpError;
    if (error != null) throw error;
    lastSignUpEmail = email;
    if (signUpOutcome == SignUpOutcome.entered) {
      signedIn = true;
      _authChanges.add(true);
    }
    return signUpOutcome;
  }

  @override
  Future<void> confirmSignUpCode({
    required String email,
    required String code,
    String displayName = '',
    String? phone,
  }) async {
    final error = confirmSignUpError;
    if (error != null) throw error;
    lastConfirmedCode = code;
    signedIn = true;
    _authChanges.add(true);
  }

  @override
  Future<void> resendSignUpConfirmation(String email) async {
    resendCalls++;
  }

  @override
  Future<void> signInWithPhoneOtp(String phoneE164) async =>
      throw AppError.unknown();

  @override
  Future<void> verifyPhoneOtp({
    required String phoneE164,
    required String code,
  }) async =>
      throw AppError.unknown();

  @override
  Future<void> linkPhone(String phoneE164) async => throw AppError.unknown();

  @override
  Future<void> confirmPhoneLink({
    required String phoneE164,
    required String code,
  }) async =>
      throw AppError.unknown();

  @override
  Future<void> requestWhatsappRecovery(String phoneE164) async =>
      throw AppError.unknown();

  @override
  Future<void> verifyWhatsappRecovery({
    required String phoneE164,
    required String code,
    required String newPassword,
  }) async =>
      throw AppError.unknown();
}

/// ريبو حضور وهمي: سجلات وطابور في الذاكرة، وحفظ يسجّل القيم
/// للفحص، ومزامنة تصرّف الطابور في الحفظ.
class FakeAttendanceRepository implements AttendanceRepository {
  List<AttendanceRecord> rosterRows = [];
  final List<QueuedAttendanceItem> queue = [];
  final Map<String, AttendanceValue> saved = {};
  final List<String> leftMarked = [];
  AppError? saveError;

  @override
  Future<List<Session>> todaySessions(String teacherId) async => const [];

  @override
  Future<List<AttendanceRecord>> roster(
    String teacherId,
    String sessionId,
  ) async =>
      List.of(rosterRows);

  @override
  Future<void> saveValue(
    String teacherId,
    String sessionId,
    String studentId,
    AttendanceValue value,
  ) async {
    final error = saveError;
    if (error != null) throw error;
    saved[studentId] = value;
  }

  @override
  Future<void> enqueue(
    String teacherId,
    String sessionId,
    String studentId,
    AttendanceValue value,
  ) async {
    queue.removeWhere(
      (i) =>
          i.key == QueuedAttendanceItem.keyFor(teacherId, sessionId, studentId),
    );
    queue.add(
      QueuedAttendanceItem(
        key: QueuedAttendanceItem.keyFor(teacherId, sessionId, studentId),
        teacherId: teacherId,
        sessionId: sessionId,
        studentId: studentId,
        value: value,
        queuedAt: DateTime(2026, 1, 1),
      ),
    );
  }

  @override
  Future<List<QueuedAttendanceItem>> pendingQueue() async => List.of(queue);

  @override
  Future<SyncResult> syncNow() async {
    var synced = 0;
    for (final item in List.of(queue)) {
      saved[item.studentId] = item.value;
      queue.remove(item);
      synced++;
    }
    return SyncResult(synced: synced, failed: 0);
  }

  @override
  Stream<SyncStatus> get syncStatus => Stream.value(SyncStatus.idle);

  @override
  Future<void> markLeft(
    String teacherId,
    String sessionId,
    String studentId,
  ) async {
    leftMarked.add(studentId);
    rosterRows = [
      for (final r in rosterRows)
        if (r.studentId == studentId)
          AttendanceRecord(
            teacherId: r.teacherId,
            sessionId: r.sessionId,
            studentId: r.studentId,
            value: r.value,
            leftAt: DateTime(2026, 11, 28, 19),
            createdAt: r.createdAt,
            updatedAt: r.updatedAt,
          )
        else
          r,
    ];
  }

  final List<String> leftCleared = [];

  @override
  Future<void> clearLeft(
    String teacherId,
    String sessionId,
    String studentId,
  ) async {
    leftCleared.add(studentId);
    rosterRows = [
      for (final r in rosterRows)
        if (r.studentId == studentId)
          AttendanceRecord(
            teacherId: r.teacherId,
            sessionId: r.sessionId,
            studentId: r.studentId,
            value: r.value,
            createdAt: r.createdAt,
            updatedAt: r.updatedAt,
          )
        else
          r,
    ];
  }

  /// جهات اتصال قابلة للضبط — فارغة افتراضيًا (سقوط لحقول الطالب).
  Map<String, GuardianContact> contacts = {};
  bool hasInvoices = false;

  @override
  Future<Map<String, GuardianContact>> guardianContacts(
    String teacherId,
    List<String> studentIds,
  ) async =>
      Map.of(contacts);

  @override
  Future<bool> monthHasInvoices(
    String teacherId,
    String groupId,
    DateTime sessionDate,
  ) async =>
      hasInvoices;
}
