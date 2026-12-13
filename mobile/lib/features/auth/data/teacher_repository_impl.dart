import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/auth/data/app_lock_service.dart';
import 'package:mister/features/auth/data/teacher_repository.dart';
import 'package:mister/features/auth/domain/models/teacher.dart';
import 'package:mister/features/auth/domain/workspace_selection.dart';
import 'package:mister/features/profile/data/handle_service.dart';
import 'package:mister/features/profile/data/profile_validators.dart';

/// تنفيذ TeacherRepository — أعمدة الويب حرفيًا (features/auth/api.ts).
/// مساحات العمل = سناتر يملكها المستخدم + سناتر هو عضو نشط فيها (0016).
/// الافتراضي قاعدة `pickActiveTeacher` (§9-9 v3.4 — سيناريو 46)؛
/// الاختيار يُحفظ آمنًا (مفتاح الويب `'teacher-app-active-teacher'`
/// حرفيًا) + حدث تغيير مساحة عمل؛ وبلا مساحة عمل ⇒ حالة
/// «no-teacher» المصممة (`AppErrorKind.noTeacher`) لا خطأ عامًا.
/// نافذة السماح 45ث للحساب الجديد (useCurrentTeacher) تخص طبقة
/// العرض — الريبو يقرأ مرة واحدة ويرد فورًا؛ والفيوموديل يعيد
/// المحاولة داخل النافذة (F3-T12).
///
/// ادّعاء الدعوات (D132-أ — مرآة `useCurrentTeacher.ts` بعد إصلاح
/// الويب `6dd0727`): الادّعاء يعيش هنا في حلّ الهوية لا في الدخول،
/// فيمرّ به الدخول الصريح والجلسة المستعادة معًا، وينطلق بالتوازي
/// مع قراءتي المملوكة والعضويات بدل حبس الدخول/الإقلاع عليه
/// تسلسليًا. مرة واحدة لكل uid في عمر الريبو؛ فشله غير قاتل
/// (نكمل بالحالة الحالية وتُرفع علامة المحاولة فيُعاد عند الحلّ
/// التالي)؛ وإن ادّعى دعوة فعلية (`claimed > 0`) تُعاد قراءة
/// العضويات مرة واحدة لأن القراءة المتوازية سبقت تحوّل الدعوة
/// لعضوية.
class TeacherRepositoryImpl implements TeacherRepository {
  TeacherRepositoryImpl(
    this._service, {
    SecureKeyValueStore? store,
    HandleService? handleService,
  })  : _store = store,
        _handleService = handleService ?? HandleServiceImpl(_service);

  final SupabaseService _service;
  final HandleService _handleService;

  /// مخزن الاختيار الآمن — null = ذاكرة فقط (الاختبارات)؛
  /// الإنتاج يمرّر `secureStorageServiceProvider` (providers.dart).
  final SecureKeyValueStore? _store;

  String? _currentTeacherId;
  final _workspaceChangedController = StreamController<String>.broadcast();

  /// uidات جرت محاولة ادّعاء دعواتها في عمر هذا الريبو — نظير
  /// `claimAttemptedFor` في الويب (الريبو مفرد عبر
  /// `teacherRepositoryProvider` فيعيش بعمر الجلسة).
  final Set<String> _claimAttemptedFor = {};

  @override
  Stream<String> get workspaceChanged => _workspaceChangedController.stream;

  /// مفتاح الاختيار المحفوظ — حرفيًا من `src/lib/activeTeacher.ts`.
  static const String _activeTeacherKey = 'teacher-app-active-teacher';

  /// أعمدة الويب حرفيًا (features/auth/api.ts — TEACHER_COLS):
  /// القاعدة + `account_activated` (0091) + `deleted_at` (0075)
  /// + `handle` (0085 — آخر عمود كما في الويب).
  static const String teacherCols =
      'id, owner_user_id, display_name, avatar_url, phone, created_at, updated_at, account_activated, deleted_at, handle';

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

  /// ادّعاء دعوات البريد المعلّقة (0006 — تطابق بريد JWT وحده،
  /// آمن التكرار) — يعيد عدد المُدّعى. لا يرمي أبدًا: فشل الادّعاء
  /// (شبكة/خادم) لا يكسر حلّ الهوية، وتُرفع علامة المحاولة حتى
  /// يُعاد الادّعاء عند الحلّ التالي (مرآة الويب حرفيًا).
  Future<int> _claimPendingInvites(String uid) async {
    try {
      final result = await _service.rpc('claim_teacher_invites', const {});
      final claimed = result?['claimed'];
      return claimed is num ? claimed.toInt() : 0;
    } catch (e) {
      _claimAttemptedFor.remove(uid);
      if (kDebugMode) {
        debugPrint(
            '[identity] invite claim failed, will retry on next resolution: $e',);
      }
      return 0;
    }
  }

  /// الاستعلامات الثلاثة للقوائم: المملوكة (`owner_user_id = uid`
  /// مرتبة `created_at` تصاعديًا) + العضويات النشطة
  /// (`user_id = uid` و`status = 'active'` مرتبة `created_at`
  /// تصاعديًا) + صفوف المدرّسين للعضويات (غير المملوكة).
  ///
  /// (D132-أ) الادّعاء والمملوكة والعضويات تنطلق معًا — ثلاث جولات
  /// شبكة متوازية لا متسلسلة؛ وصفوف مدرّسي العضويات وحدها تنتظر
  /// لأنها معتمدة على نتيجتي المملوكة والعضويات.
  Future<
      ({
        List<Teacher> owned,
        List<TeacherMember> memberships,
        List<Teacher> memberTeachers,
      })> _fetchWorkspaces() async {
    final uid = _uid;
    final shouldClaim = !_claimAttemptedFor.contains(uid);
    if (shouldClaim) _claimAttemptedFor.add(uid);
    final claimFuture =
        shouldClaim ? _claimPendingInvites(uid) : Future<int>.value(0);
    final ownedFuture = _withHandleColumns(
      (columns) => _service.select('teachers',
          columns: columns, filters: {'owner_user_id': uid},),
    );
    Future<List<Map<String, dynamic>>> membersQuery() => _service.select(
        'teacher_members',
        columns: memberCols,
        filters: {'user_id': uid, 'status': 'active'},);
    final (claimed, ownedRows, firstMembershipRows) =
        await (claimFuture, ownedFuture, membersQuery()).wait;
    // الدعوة صارت عضوية الآن، والقراءة المتوازية سبقتها — نعيدها مرة.
    final membershipRows =
        claimed > 0 ? await membersQuery() : firstMembershipRows;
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

  /// مفتاح الاسم المعلّق — حرفيًا من `src/features/auth/pendingHandle.ts`.
  static const String _pendingHandleKey = 'teacher-app-pending-handle-v1';

  @override
  Future<DateTime?> accountDeletedAt() async {
    try {
      final uid = _service.currentUserId;
      if (uid == null) return null;
      final rows = await _service.selectUnordered(
        'teachers',
        columns: 'deleted_at',
        filters: {'id': uid},
      );
      if (rows.isEmpty) return null;
      final raw = rows.first['deleted_at'];
      return raw is String ? DateTime.tryParse(raw) : null;
    } catch (_) {
      // متسامحة عمدًا (مرآة الويب): غياب العمود قبل 0075 أو أي
      // فشل قراءة لا يحبس المستخدم — حظر الخادم هو الحارس.
      return null;
    }
  }

  /// صف المدرّس الأساسي للمستخدم الحالي أو null — مرآة
  /// `fetchOwnTeacher` في الويب (قراءة متسامحة الأعمدة).
  Future<Teacher?> _fetchOwnTeacher() async {
    final uid = _uid;
    final rows = await _withHandleColumns(
      (columns) => _service.selectUnordered(
        'teachers',
        columns: columns,
        filters: {'id': uid},
      ),
    );
    return rows.isEmpty ? null : Teacher.fromJson(rows.first);
  }

  @override
  Future<Teacher> ensureOwnProfile({
    required String displayName,
    String? phone,
    String? handle,
  }) async {
    final uid = _uid;
    // المسار الأول: RPC البوابة (0057) — ينشئ الملف غير مفعّل
    // ويرفض المسجّل المرفوض خادميًا؛ غياب الدالة قبل تطبيق
    // المهاجرة (`common_schema_missing`) يسقط للمسار القديم.
    // (D121/0115) الاسم المختار يمرّ داخل RPC الإنشاء نفسه
    // فيُحفظ مع الصف قبل التفعيل.
    Teacher? viaRpc;
    try {
      final data = await _service.rpc('create_teacher_profile_for_self', {
        'p_display_name': displayName.trim(),
        'p_phone': phone?.trim() ?? '',
        'p_handle': (handle?.trim().isEmpty ?? true) ? null : handle!.trim(),
      });
      if (data != null && data['id'] is String) {
        viaRpc = Teacher.fromJson(data);
      }
    } on AppError catch (e) {
      if (e.arbKey != 'common_schema_missing') rethrow;
    }
    if (viaRpc != null) {
      return _ensureGeneratedHandle(
        await _claimHandleBestEffort(viaRpc, handle),
        displayName,
      );
    }
    var existing = await _fetchOwnTeacher();
    if (existing == null) {
      try {
        await _service.insertRow('teachers', {
          'id': uid,
          'owner_user_id': uid,
          'display_name': displayName.trim(),
          'phone': (phone?.trim().isEmpty ?? true) ? null : phone!.trim(),
        });
      } on AppError catch (e) {
        // 23505 = أنشأه طلب متزامن آخر — نتجاهله ونكمل (مرآة الويب).
        if (e.arbKey != 'common_duplicate_entry') rethrow;
      }
    }
    await _service.upsertRow(
      'teacher_settings',
      {'teacher_id': uid},
      onConflict: 'teacher_id',
    );
    existing = await _fetchOwnTeacher();
    if (existing == null) {
      throw const AppError(
          kind: AppErrorKind.unknown,
          arbKey: 'auth_auth_api_teacher_profile_failed',);
    }
    return _ensureGeneratedHandle(
      await _claimHandleBestEffort(existing, handle),
      displayName,
    );
  }

  /// ادعاء الاسم الاختياري بعد إنشاء الملف — بأفضل جهد: فشل
  /// الادعاء (سباق/0085 غائبة/بوابة تفعيل) لا يكسر إنشاء الملف
  /// أبدًا؛ شاشة الإكمال تدّعي صراحةً وتُظهر سبب الرفض.
  Future<Teacher> _claimHandleBestEffort(
    Teacher teacher,
    String? handle,
  ) async {
    final wanted = handle == null ? '' : normalizeHandleInput(handle);
    if (wanted.isEmpty || teacher.handle == wanted) return teacher;
    try {
      final claimed = await _handleService.claimHandle(teacher.id, wanted);
      return _withHandle(teacher, claimed);
    } catch (_) {
      return teacher;
    }
  }

  /// ضمان اسم مستخدم لكل حساب جديد (MR-D121): مرشّحون من الاسم
  /// (نقل صوتي للعربية) ثم لاحقة عشوائية — الخادم الحكم الأخير
  /// بفهرس التفرد، فالنتيجة اسم فريد أو لا شيء (0085 غائبة).
  Future<Teacher> _ensureGeneratedHandle(
    Teacher teacher,
    String displayName,
  ) async {
    if (teacher.handle != null) return teacher;
    final claimed = await _claimFirstAvailableHandle(
      handleCandidates(displayName, null, 6),
      teacher.id,
    );
    return claimed == null ? teacher : _withHandle(teacher, claimed);
  }

  /// أول مرشّح يُدّعى بنجاح — مرآة `claimFirstAvailableHandle`:
  /// يتخطى غير المتاح، ويجرّب التالي عند أي رفض، ثم 3 لواحق
  /// عشوائية. null إن فشل كل شيء.
  Future<String?> _claimFirstAvailableHandle(
    List<String> candidates,
    String teacherId,
  ) async {
    for (final candidate in candidates) {
      try {
        final availability =
            await _handleService.checkHandleAvailability(candidate);
        // null = دالة الفحص غائبة (0085 لم تُطبّق) — نجرّب الادعاء نفسه
        if (availability != null && !isAvailableReason(availability.reason)) {
          continue;
        }
        return await _handleService.claimHandle(teacherId, candidate);
      } catch (_) {
        // تصادم لحظي أو رفض — المرشّح التالي
      }
    }
    for (var i = 0; i < 3; i++) {
      try {
        final suffix = DateTime.now().microsecondsSinceEpoch
            .toRadixString(36)
            .padLeft(4, '0');
        return await _handleService.claimHandle(
          teacherId,
          'teacher_${suffix.substring(suffix.length - 4)}',
        );
      } catch (_) {
        // لاحقة أخرى
      }
    }
    return null;
  }

  Teacher _withHandle(Teacher t, String handle) => Teacher(
        id: t.id,
        ownerUserId: t.ownerUserId,
        displayName: t.displayName,
        avatarUrl: t.avatarUrl,
        phone: t.phone,
        handle: handle,
        accountActivated: t.accountActivated,
        deletedAt: t.deletedAt,
        createdAt: t.createdAt,
        updatedAt: t.updatedAt,
      );

  @override
  Future<void> savePendingHandle(String teacherId, String handle) async {
    await _store?.write(
      _pendingHandleKey,
      '$teacherId|${normalizeHandleInput(handle)}',
    );
  }

  @override
  Future<void> applyPendingHandleIfActivated(Teacher teacher) async {
    try {
      if (!teacher.accountActivated) return;
      final raw = await _store?.read(_pendingHandleKey);
      if (raw == null) return;
      final parts = raw.split('|');
      if (parts.length != 2 || parts[0] != teacher.id) return;
      if (teacher.handle == parts[1]) {
        await _store?.delete(_pendingHandleKey);
        return;
      }
      await _handleService.claimHandle(teacher.id, parts[1]);
      await _store?.delete(_pendingHandleKey);
    } catch (_) {
      // بأفضل جهد: الفشل يبقي المعلّق للمحاولة التالية عند حلّ
      // الهوية — لا خطأ يصل للواجهة من مسار خلفي.
    }
  }
}
