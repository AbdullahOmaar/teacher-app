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
  /// إنشاء/ضمان ملف المدرّس الأساسي للمستخدم الحالي — مرآة
  /// `ensureTeacherProfile` في الويب: RPC بوابة التسجيل
  /// `create_teacher_profile_for_self` أولًا (0057 — غيابها يسقط
  /// للمسار القديم insert بمعرّف المستخدم + إعدادات افتراضية)،
  /// ثم ادعاء الاسم الاختياري بأفضل جهد + توليد اسم مضمون
  /// (MR-D121) إن بقي بلا اسم. رفض البوابة يصعد مصممًا
  /// (`auth_registration_invite_only`) — لا رجوع صامت.
  Future<Teacher> ensureOwnProfile({
    required String displayName,
    String? phone,
    String? handle,
  });

  /// تاريخ حذف حساب المستخدم الحالي (0075 — مرآة
  /// `useAccountDeletedAt` في الويب): قراءة مستقلة متسامحة —
  /// أي خطأ (عمود غائب قبل 0075/شبكة/لا جلسة) يرجع null فلا
  /// حبس؛ الحارس الحقيقي حظر الخادم وقطع الجلسات.
  Future<DateTime?> accountDeletedAt();

  /// حفظ اسم مستخدم معلّق لما بعد التفعيل (D121/0091 — مرآة
  /// `savePendingHandle` في الويب، مفتاح
  /// `teacher-app-pending-handle-v1` حرفيًا): بوابة التفعيل ترفض
  /// كتابة الاسم قبل موافقة الإدارة فلا يضيع اختيار المستخدم.
  Future<void> savePendingHandle(String teacherId, String handle);

  /// تطبيق الاسم المعلّق إن صار الحساب مفعّلًا (مرآة تطبيق
  /// الويب عند حلّ الهوية): ادعاء + مسح عند النجاح؛ أي فشل يبقي
  /// المعلّق للمحاولة التالية — بأفضل جهد ولا يرمي أبدًا.
  Future<void> applyPendingHandleIfActivated(Teacher teacher);
}
