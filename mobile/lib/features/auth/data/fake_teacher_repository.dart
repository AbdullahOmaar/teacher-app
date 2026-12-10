import 'dart:async';

import 'package:mister/core/data/fake_database.dart';
import 'package:mister/features/auth/data/teacher_repository.dart';
import 'package:mister/features/auth/domain/models/teacher.dart';

/// تنفيذ وهمي لـ TeacherRepository — لوضع تطوير الواجهة
/// (USE_FAKE_DATA) فقط: مساحة عمل واحدة يملكها المستخدم الوهمي
/// (`owner-uid` — نفس افتراضي FakeAuthGateway) فتُحسم الملكية
/// والصلاحيات كما الإنتاج دون خادم.
class FakeTeacherRepository implements TeacherRepository {
  FakeTeacherRepository({List<TeacherMember>? members})
      : _members = members ?? const [];

  final List<TeacherMember> _members;
  final StreamController<String> _workspaceChanged =
      StreamController<String>.broadcast();

  static final Teacher workspace = Teacher(
    id: FakeDatabase.teacherId,
    ownerUserId: 'owner-uid',
    displayName: 'سنتر النور التعليمي',
    createdAt: DateTime(2026, 1, 5, 9),
    updatedAt: DateTime(2026, 1, 5, 9),
  );

  @override
  Future<List<Teacher>> listWorkspaces() async => [workspace];

  @override
  Future<Teacher> currentWorkspace() async => workspace;

  @override
  Future<void> switchWorkspace(String teacherId) async {
    _workspaceChanged.add(teacherId);
  }

  @override
  Future<List<TeacherMember>> listMembers(String teacherId) async =>
      List.of(_members);

  @override
  Future<Teacher> createAccountProfile({required String displayName}) async =>
      workspace;

  @override
  Stream<String> get workspaceChanged => _workspaceChanged.stream;

  @override
  Future<Teacher?> managedCentre() async => workspace;
}
