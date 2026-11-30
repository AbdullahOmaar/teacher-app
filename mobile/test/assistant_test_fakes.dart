import 'dart:async';

import 'package:mister/features/auth/data/auth_gateway.dart';
import 'package:mister/features/auth/data/teacher_repository.dart';
import 'package:mister/features/auth/domain/models/teacher.dart';

/// وهمي TeacherRepository لاختبارات شاشة مفتاح المساعد — مساحة
/// عمل واحدة بمالك قابل للضبط (افتراضيًا `owner-uid`).
class FakeTeacherRepository implements TeacherRepository {
  FakeTeacherRepository({this.ownerUserId = 'owner-uid'});

  final String ownerUserId;

  Teacher get workspace => Teacher(
        id: 'fake-teacher',
        ownerUserId: ownerUserId,
        displayName: 'مدرّس تجريبي',
        createdAt: DateTime(2026, 11, 28),
        updatedAt: DateTime(2026, 11, 28),
      );

  @override
  Future<Teacher> currentWorkspace() async => workspace;

  @override
  Future<List<Teacher>> listWorkspaces() async => [workspace];

  @override
  Future<void> switchWorkspace(String teacherId) async {}

  @override
  Future<List<TeacherMember>> listMembers(String teacherId) async =>
      const [];

  @override
  Future<void> createAccountProfile({required String displayName}) async {}
}

/// وهمي AuthGateway لاختبارات شاشة مفتاح المساعد — معرّف
/// المستخدم الحالي قابل للضبط (افتراضيًا `owner-uid` = المالك)،
/// والبريد قابل للضبط لكشف الديمو (افتراضيًا null = غير ديمو).
class FakeAuthGateway implements AuthGateway {
  FakeAuthGateway({this.currentUserId = 'owner-uid', this.currentUserEmail});

  @override
  final String? currentUserId;

  @override
  final String? currentUserEmail;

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
  Stream<bool> get authStateChanges => Stream.value(currentUserId != null);
}
