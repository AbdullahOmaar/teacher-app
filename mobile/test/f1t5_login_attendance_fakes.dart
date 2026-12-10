import 'dart:async';

import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/attendance/data/attendance_repository.dart';
import 'package:mister/features/attendance/domain/models/attendance.dart';
import 'package:mister/features/auth/data/auth_repository.dart';
import 'package:mister/features/schedule/domain/models/session.dart';

/// وهميات F1-T5/F1-T7 لاختبارات الدخول والحضور — بنفس واجهات
/// العقد حرفيًا، وبلا أي خادم (نمط وهميات المشروع).

/// ريبو مصادقة وهمي: نجاح افتراضي، وفشل قابل للضبط، وتيار جلسة
/// يبثّ عند الدخول/الخروج.
class FakeAuthRepository implements AuthRepository {
  AppError? signInError;
  AppError? resetError;
  String? lastEmail;
  String? lastResetEmail;
  bool signedIn = false;

  final StreamController<bool> _authChanges =
      StreamController<bool>.broadcast();

  @override
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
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
  Stream<bool> get authStateChanges => _authChanges.stream;

  @override
  Future<void> claimPendingInvites() async {}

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
  Future<void> linkPhone(String phoneE164) async =>
      throw AppError.unknown();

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
      (i) => i.key == QueuedAttendanceItem.keyFor(teacherId, sessionId, studentId),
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
  }
}
