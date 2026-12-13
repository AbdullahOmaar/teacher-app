import 'dart:async';

import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/auth/data/app_lock_service.dart';
import 'package:mister/features/auth/data/teacher_repository.dart';
import 'package:mister/features/auth/domain/models/teacher.dart';
import 'package:mister/features/auth/domain/workspace_selection.dart';

/// تنفيذ TeacherRepository — أعمدة الويب حرفيًا (features/auth/api.ts).
/// مساحات العمل = سناتر يملكها المستخدم + سناتر هو عضو نشط فيها (0016).
/// الافتراضي قاعدة `pickActiveTeacher` (§9-9 v3.4 — سيناريو 46)؛
/// الاختيار يُحفظ آمنًا (مفتاح الويب `'teacher-app-active-teacher'`
/// حرفيًا) + حدث تغيير مساحة عمل؛ وبلا مساحة عمل ⇒ حالة
/// «no-teacher» المصممة (`AppErrorKind.noTeacher`) لا خطأ عامًا.
/// نافذة السماح 45ث للحساب الجديد (useCurrentTeacher) تخص طبقة
/// العرض — الريبو يقرأ مرة واحدة ويرد فورًا؛ والفيوموديل يعيد
/// المحاولة داخل النافذة (F3-T12).
class TeacherRepositoryImpl implements TeacherRepository {
  TeacherRepositoryImpl(this._service, {SecureKeyValueStore? store})
      : _store = store;

  final SupabaseService _service;

  /// مخزن الاختيار الآمن — null = ذاكرة فقط (الاختبارات)؛
  /// الإنتاج يمرّر `secureStorageServiceProvider` (providers.dart).
  final SecureKeyValueStore? _store;

  String? _currentTeacherId;
  final _workspaceChangedController = StreamController<String>.broadcast();

  @override
  Stream<String> get workspaceChanged => _workspaceChangedController.stream;

  /// مفتاح الاختيار المحفوظ — حرفيًا من `src/lib/activeTeacher.ts`.
  static const String _activeTeacherKey = 'teacher-app-active-teacher';

  /// أعمدة الويب حرفيًا (features/auth/api.ts — TEACHER_COLS):
  /// القاعدة + `handle` (0085 — آخر عمود كما في الويب).
  static const String teacherCols =
      'id, owner_user_id, display_name, avatar_url, phone, created_at, updated_at, handle';

  /// حزمة الأعمدة قبل 0085 — للسقوط الآمن عند غياب عمود handle.
  static const String teacherColsLegacy =
      'id, owner_user_id, display_name, avatar_url, phone, created_at, updated_at';
  static const String memberCols =
      'id, teacher_id, user_id, invited_email, role, permissions, status, created_at, updated_at';

  /// تحمّل 0073 (نمط portal_repository_impl): غياب عمود handle
  /// (قبل 0085) ينهار لـ `common_unexpected_error` (PGRST204) —
  /// تُعاد القراءة بالأعمدة القديمة؛ أي خطأ آخر يُعاد كما هو.
  Future<T> _withHandleColumns<T>(
    Future<T> Function(String columns) call,
  ) async {
    try {
      return await call(teacherCols);
    } on AppError catch (e) {
      if (e.arbKey != 'common_unexpected_error') rethrow;
      return await call(teacherColsLegacy);
    }
  }

  String get _uid {
    final uid = _service.currentUserId;
    if (uid == null) {
      throw const AppError(
          kind: AppErrorKind.auth, arbKey: 'common_session_expired',);
    }
    return uid;
  }

  /// الاستعلامات الثلاثة للقوائم: المملوكة (`owner_user_id = uid`
  /// مرتبة `created_at` تصاعديًا) + العضويات النشطة
  /// (`user_id = uid` و`status = 'active'` مرتبة `created_at`
  /// تصاعديًا) + صفوف المدرّسين للعضويات (غير المملوكة).
  Future<
      ({
        List<Teacher> owned,
        List<TeacherMember> memberships,
        List<Teacher> memberTeachers,
      })> _fetchWorkspaces() async {
    final uid = _uid;
    final ownedRows = await _withHandleColumns(
      (columns) => _service.select('teachers',
          columns: columns, filters: {'owner_user_id': uid},),
    );
    final membershipRows = await _service.select('teacher_members',
        columns: memberCols, filters: {'user_id': uid, 'status': 'active'},);
    final memberships = membershipRows.map(TeacherMember.fromJson).toList();
    final owned = ownedRows.map(Teacher.fromJson).toList();
    final memberTeacherIds = memberships
        .map((m) => m.teacherId)
        .toSet()
      ..removeWhere((id) => owned.any((t) => t.id == id));
    final memberTeachers = <Teacher>[];
    if (memberTeacherIds.isNotEmpty) {
      final rows = await _withHandleColumns(
        (columns) => _service.selectIn(
          'teachers',
          columns: columns,
          filters: const {},
          inColumn: 'id',
          inValues: memberTeacherIds.toList(),
        ),
      );
      memberTeachers.addAll(rows.map(Teacher.fromJson));
    }
    return (
      owned: owned,
      memberships: memberships,
      memberTeachers: memberTeachers,
    );
  }

  /// الاختيار المحفوظ (ذاكرة ثم مخزن آمن) — null = بلا اختيار بعد.
  Future<String?> _savedTeacherId() async {
    _currentTeacherId ??= await _store?.read(_activeTeacherKey);
    return _currentTeacherId;
  }

  /// المدرّس النشط + قائمة المملوكة — الاختيار المشترك بين
  /// `currentWorkspace` و`managedCentre`.
  Future<({Teacher? active, List<Teacher> owned})> _activeAndOwned() async {
    final uid = _uid;
    final data = await _fetchWorkspaces();
    final active = pickActiveTeacher(
      owned: data.owned,
      memberTeachers: data.memberTeachers,
      memberships: data.memberships,
      userId: uid,
      savedTeacherId: await _savedTeacherId(),
    );
    return (active: active, owned: data.owned);
  }

  @override
  Future<List<Teacher>> listWorkspaces() async {
    final data = await _fetchWorkspaces();
    return [...data.owned, ...data.memberTeachers];
  }

  @override
  Future<Teacher> currentWorkspace() async {
    final active = (await _activeAndOwned()).active;
    if (active == null) throw AppError.noTeacher();
    return active;
  }

  @override
  Future<void> switchWorkspace(String teacherId) async {
    _currentTeacherId = teacherId;
    await _store?.write(_activeTeacherKey, teacherId);
    _workspaceChangedController.add(teacherId);
  }

  @override
  Future<Teacher?> managedCentre() async {
    final result = await _activeAndOwned();
    return pickManagedCentre(
      activeTeacher: result.active,
      owned: result.owned,
      userId: _uid,
    );
  }

  @override
  Future<TeacherMember?> currentMembership() async {
    final uid = _uid;
    final data = await _fetchWorkspaces();
    final active = pickActiveTeacher(
      owned: data.owned,
      memberTeachers: data.memberTeachers,
      memberships: data.memberships,
      userId: uid,
      savedTeacherId: await _savedTeacherId(),
    );
    if (active == null) throw AppError.noTeacher();
    // مالك المساحة النشطة لا عضوية له فيها — الدور مالك ضمنيًا.
    if (active.ownerUserId == uid) return null;
    for (final m in data.memberships) {
      if (m.teacherId == active.id) return m;
    }
    return null;
  }

  @override
  Future<List<TeacherMember>> listMembers(String teacherId) async {
    final rows = await _service.select('teacher_members',
        columns: memberCols, filters: {'teacher_id': teacherId},);
    return rows.map(TeacherMember.fromJson).toList();
  }

  @override
  Future<Teacher> createAccountProfile({required String displayName}) async {
    // مرآة `createCentre` (api.ts:909): insert في teachers ثم
    // upsert صف teacher_settings بتجاهل التكرار. إعادة المحاولة
    // بتسامح 0073 لا تنطبق هنا: `insertRow` لا ينتقي أعمدة صريحة
    // (`.select()` بلا أعمدة) فمسار PGRST204 الذي يعيد الويب
    // محاولته لا ينشأ أصلًا؛ والتسامح يعيش في `_withHandleColumns`
    // على جانب القراءة.
    final row = await _service.insertRow(
        'teachers', {'owner_user_id': _uid, 'display_name': displayName},);
    final teacherId = row['id'];
    if (teacherId is! String) throw AppError.unknown();
    await _service.upsertRow(
      'teacher_settings',
      {'teacher_id': teacherId},
      onConflict: 'teacher_id',
    );
    return Teacher.fromJson(row);
  }
}
