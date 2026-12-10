import 'package:mister/core/phone/egyptian_phone.dart';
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


/// طريقة إضافة عضو موجود — مرآة `addMethod` في TeamPage بالويب.
enum TeamAddMethod { handle, phone }

/// نتيجة حلّ يوزرنيم/تليفون لحساب — مرآة `FoundAccount` في الويب.
/// المعرّف داخلي فقط ولا يُعرض في أي واجهة.
class FoundAccount {
  const FoundAccount({
    required this.found,
    this.accountId,
    this.displayName,
    this.handle,
  });

  final bool found;
  final String? accountId;
  final String? displayName;
  final String? handle;
}

/// محلّل صارم لحمولة find_account_by_handle/phone — أي تشوّه null
/// (مرآة `parseFindAccountByHandle` في الويب حرفيًا).
FoundAccount? parseFoundAccount(Object? data) {
  if (data is! Map) return null;
  final found = data['found'];
  if (found is! bool) return null;
  if (!found) return const FoundAccount(found: false);
  final accountId = data['account_id'];
  final handle = data['handle'];
  if (accountId is! String || handle is! String) return null;
  final displayName = data['display_name'];
  return FoundAccount(
    found: true,
    accountId: accountId,
    displayName: displayName is String ? displayName : null,
    handle: handle,
  );
}

/// هوية عرض عضو من دليل الفريق (0108).
class TeamDirectoryEntry {
  const TeamDirectoryEntry({this.displayName, this.handle});

  final String? displayName;
  final String? handle;
}

/// تحليل حمولة my_team_directory لخريطة member_id → هوية؛ أي
/// شكل غير متوقع = خريطة فاضية (تدهور آمن، لا معرّف خام أبدًا).
Map<String, TeamDirectoryEntry> parseTeamDirectory(Object? raw) {
  final out = <String, TeamDirectoryEntry>{};
  if (raw is! List) return out;
  for (final row in raw) {
    if (row is! Map) continue;
    final memberId = row['member_id'];
    if (memberId is! String) continue;
    final displayName = row['display_name'];
    final handle = row['handle'];
    out[memberId] = TeamDirectoryEntry(
      displayName: displayName is String ? displayName : null,
      handle: handle is String ? handle : null,
    );
  }
  return out;
}

/// تطبيع رقم تليفون مصري لصيغة وطنية 01xxxxxxxxx — مرآة
/// `normalizeEgPhoneInput` في الويب (أرقام عربية → لاتينية، حذف
/// غير الأرقام، شيل 0020/20، إرجاع الصفر الأول).
String normalizeEgPhoneInput(String raw) {
  var d = toLatinDigits(raw).replaceAll(RegExp(r'\D'), '');
  if (d.startsWith('0020')) {
    d = d.substring(4);
  } else if (d.startsWith('20') && d.length == 12) {
    d = d.substring(2);
  }
  if (d.length == 10 && d.startsWith('1')) d = '0$d';
  return d;
}

/// رقم موبايل مصري صحيح الشكل بعد التطبيع — مرآة `isValidEgPhone`.
bool isValidEgPhone(String raw) =>
    RegExp(r'^01[0125]\d{8}$').hasMatch(normalizeEgPhoneInput(raw));
