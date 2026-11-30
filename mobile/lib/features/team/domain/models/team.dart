import 'package:mister/features/auth/domain/models/teacher.dart';

/// عضو الفريق = صف `teacher_members` — مرآة `TeacherMemberRow`
/// في الويب. النموذج موجود أصلًا في طبقة المصادقة (`TeacherMember`
/// — نفس الصف ونفس محلّل `MEMBER_COLS`) فيُعاد استخدامه بالاسم
/// العقدي `TeamMember` بلا تكرار.
typedef TeamMember = TeacherMember;

/// حدود الفريق — مرآة `TeamLimitState` في `teamLimits.ts`.
class TeamLimits {
  const TeamLimits({
    required this.used,
    required this.limit,
    required this.atLimit,
  });

  /// مرآة `resolveTeamLimitState`: `used` = كل الصفوف (فعّال +
  /// معلّق + موقوف — الموقوف يشغل مقعدًا)؛ حدّ null ⇒ بلا حد
  /// وبلا بلوغ.
  factory TeamLimits.resolve({
    required int used,
    required int? maxTeamMembers,
  }) =>
      TeamLimits(
        used: used,
        limit: maxTeamMembers,
        atLimit: maxTeamMembers != null && used >= maxTeamMembers,
      );

  /// كل صفوف الفريق (فعّال + معلّق + موقوف).
  final int used;

  /// الحد الأقصى من الباقة — null = بلا حد، فيُخفى سطر الحد
  /// (مرآة `teamLimit.limit != null` في `TeamSection.tsx`).
  final int? limit;

  /// `used >= limit` (false دائمًا عند غياب الحد).
  final bool atLimit;
}

/// مدخل الدعوة — عقد v3.6 §9-8: `{userId?, email?, permissions}`
/// مع واحد فقط من الاثنين؛ المسار يُشتق من الحقل الحاضر، والـViewModel
/// لا يبني الاثنين معًا أبدًا (المُنشئان المسمّيان يفرضان ذلك).
class InviteInput {
  InviteInput.byId({required this.userId, required this.permissions})
      : email = null;

  InviteInput.byEmail({required this.email, required this.permissions})
      : userId = null;

  /// معرّف حساب المساعد (UUID) — مسار الإضافة الفورية.
  final String? userId;

  /// بريد المساعد — مسار الدعوة المعلّقة.
  final String? email;

  final MemberPermissions permissions;

  bool get isById => userId != null;
}

/// تطبيع بريد الدعوة — مرآة `normalizeInviteEmail` في الويب
/// (`auth/api.ts:1136`): قصّ + أحرف صغيرة.
String normalizeInviteEmail(String raw) => raw.trim().toLowerCase();

/// صيغة البريد — مرآة `INVITE_EMAIL_RE` في الويب
/// (`auth/api.ts:1120`).
final inviteEmailRe = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

/// معرّف الحساب الكامل — مرآة `UUID_RE` في `TeamPage.tsx:31`.
final uuidRe = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  caseSensitive: false,
);

/// اختصار معرّف الحساب للعرض — مرآة `shortId` في الويب
/// (`settings/sections/helpers.ts`): أول 8 أحرف … آخر 4.
String shortId(String id) =>
    id.length <= 12 ? id : '${id.substring(0, 8)}…${id.substring(id.length - 4)}';
