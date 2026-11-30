import 'package:mister/features/auth/domain/models/teacher.dart';

/// اشتقاقات نقية لاختيار مساحة العمل — عقود §9-9 (v3.4).
/// مرآة `useCurrentTeacher.ts` (الخطوات الأربع) + `useManagedCentre.ts:31`.

/// يختار المدرّس النشط:
/// (1) الاختيار المحفوظ إن ظل صالحًا؛ (2) أول عضوية نشطة
/// (سيناريو 46 — المساعد يفتح على سنتر المالك افتراضيًا حتى لو له
/// صف teachers خاص)؛ (3) السنتر المملوك الأساسي (`id == uid`) ثم
/// الأقدم مملوكًا؛ (4) وإلا null.
/// القوائم مرتبة `created_at` تصاعديًا من الاستعلامات، لكن الدالة
/// ترتّب نسخًا دفاعيًا فلا تعتمد على ترتيب المتصل.
/// ملحوظة RLS: كمساعد صف ملف المدرّس المضيف غير مقروء أحيانًا —
/// فالعضوية التي بلا صف مدرّس مقروء تُتخطى (لا يمكن إرجاع
/// Teacher غير موجود) ويُنتقل للخطوة التالية.
Teacher? pickActiveTeacher({
  required List<Teacher> owned,
  required List<Teacher> memberTeachers,
  required List<TeacherMember> memberships,
  required String userId,
  String? savedTeacherId,
}) {
  Teacher? byId(String id) {
    for (final teacher in owned) {
      if (teacher.id == id) return teacher;
    }
    for (final teacher in memberTeachers) {
      if (teacher.id == id) return teacher;
    }
    return null;
  }

  if (savedTeacherId != null) {
    final saved = byId(savedTeacherId);
    if (saved != null) return saved;
  }

  final sortedMemberships = [...memberships]
    ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  for (final membership in sortedMemberships) {
    if (membership.status != MemberStatus.active) continue;
    for (final teacher in memberTeachers) {
      if (teacher.id == membership.teacherId) return teacher;
    }
  }

  return _primaryOwned(owned, userId);
}

/// السنتر المُدار للكتابة في الإعدادات (مرآة `useManagedCentre.ts:31`):
/// المدرّس النشط إن كان مالكًا، وإلا المدرّس المملوك الأساسي؛
/// null ⇒ بلا سنتر مُدار (`managedCentreId = ''`).
Teacher? pickManagedCentre({
  required Teacher? activeTeacher,
  required List<Teacher> owned,
  required String userId,
}) {
  if (activeTeacher != null && activeTeacher.ownerUserId == userId) {
    return activeTeacher;
  }
  return _primaryOwned(owned, userId);
}

/// السنتر المملوك الأساسي (`id == uid`) ثم الأقدم مملوكًا؛
/// null بلا مملوك.
Teacher? _primaryOwned(List<Teacher> owned, String userId) {
  final sorted = [...owned]
    ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  for (final teacher in sorted) {
    if (teacher.id == userId) return teacher;
  }
  if (sorted.isNotEmpty) return sorted.first;
  return null;
}
