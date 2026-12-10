import 'dart:async';

import 'package:mister/features/auth/domain/models/teacher.dart';

/// عقود F1-T1 v1.1 (§3) — واجهة TeacherRepository.
/// دلتا §9-9 (v3.4 — F3-T11): حفظ التبديل آمنًا + حدث تغيير
/// مساحة عمل + اشتقاق السنتر المُدار + حالة «no-teacher» المصممة.
abstract class TeacherRepository {
  /// سناتر المدرّس (0016).
  Future<List<Teacher>> listWorkspaces();
  Future<Teacher> currentWorkspace();
  Future<void> switchWorkspace(String teacherId);
  Future<List<TeacherMember>> listMembers(String teacherId);

  /// إكمال أول جلسة — مرآة `createCentre` في الويب (`api.ts:909`):
  /// ترجع السنتر المُنشأ حتى ينتقل إليه المتصل فورًا (مرآة
  /// `CentresPage` — الإنشاء الناجح ⇒ تبديل فوري للسنتر الجديد).
  Future<Teacher> createAccountProfile({required String displayName});

  /// حدث تغيير مساحة العمل (مرآة `teacher-workspace-changed` في
  /// الويب) — يُبث معرّف السنتر الجديد عند كل `switchWorkspace`
  /// ناجح؛ الواجهة تُبطل `currentTeacherIdProvider` عليه (F3-T12).
  Stream<String> get workspaceChanged;

  /// السنتر المُدار للكتابة في الإعدادات (§9-9 v3.4 — مرآة
  /// `useManagedCentre`): النشط إن كان مالكًا، وإلا المملوك
  /// الأساسي؛ null ⇒ بلا سنتر مُدار (`managedCentreId = ''`).
  Future<Teacher?> managedCentre();

  /// عضوية المستخدم الحالي في مساحة العمل النشطة — مرآة دور/صلاحيات
  /// `useCurrentTeacher` في الويب: null = مالك المساحة (لا عضوية
  /// مساعد)، وغير ذلك صف العضوية النشطة بدوره وصلاحياته الخمس.
  /// بوابات الواجهة (حضور المساعد بلا صلاحية مثلًا) تقرأ من هنا —
  /// والحجب الحقيقي RLS في القاعدة كما في الويب.
  Future<TeacherMember?> currentMembership();
}
