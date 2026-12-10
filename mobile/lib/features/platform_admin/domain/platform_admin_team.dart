// فريق أدمن المنصة (0120) — مرآة `platform-admin/team.ts` في الويب:
// القائمة من `platform_admin_team()` وحدها (الجدول بلا أي سياسة
// عميل فلا قراءة مباشرة)، والمنح/السحب عبر RPCs موثّقة خادميًا
// بسطور `admin_granted`/`admin_revoked`. حارس الأدمن الأخير خادمي؛
// [canRevokeAdmin] مرآة عرض فقط حتى لا تعرض الواجهة زرًا محكومًا
// بالرفض — الحسم للخادم دائمًا.

/// عضو فريق الأدمن كما يرجع من `platform_admin_team()`.
class PlatformAdminMember {
  const PlatformAdminMember({
    required this.userId,
    required this.email,
    this.grantedBy,
    this.grantedByEmail,
    this.note,
    this.createdAt = '',
    this.isSelf = false,
  });

  final String userId;
  final String email;
  final String? grantedBy;
  final String? grantedByEmail;
  final String? note;

  /// لحظة المنح ISO — فارغة عند غيابها/تشوّهها (العرض «—»).
  final String createdAt;
  final bool isSelf;
}

String? _asText(Object? value) =>
    value is String && value.isNotEmpty ? value : null;

/// تحويل حمولة `platform_admin_team` الخام إلى شكل العميل — صف بلا
/// `user_id` أو بريد يُتخطى، وأي قيمة مشوّهة تسقط لقيمة آمنة بدل
/// كسر القائمة كلها (مرآة `parsePlatformAdminTeam` في الويب).
List<PlatformAdminMember> parsePlatformAdminTeam(
  List<Map<String, dynamic>> rows,
) {
  final out = <PlatformAdminMember>[];
  for (final row in rows) {
    final userId = row['user_id'];
    final email = row['email'];
    if (userId is! String || userId.isEmpty) continue;
    if (email is! String || email.isEmpty) continue;
    final createdAt = row['created_at'];
    out.add(
      PlatformAdminMember(
        userId: userId,
        email: email,
        grantedBy: _asText(row['granted_by']),
        grantedByEmail: _asText(row['granted_by_email']),
        note: _asText(row['note']),
        createdAt: createdAt is String ? createdAt : '',
        isSelf: row['is_self'] == true,
      ),
    );
  }
  return out;
}

/// هل يمكن سحب عضو؟ مرآة عرض لحارس الخادم: العدّ الكلي ≤ 1 ⇒ لا
/// سحب لأحد (الأخير لا يُسحب أبدًا — ومنه سحب النفس عندما تكون
/// الأخير). الخادم يعيد الفحص داخل المعاملة فلا سباق يكسر الحارس.
bool canRevokeAdmin(int totalAdmins) => totalAdmins > 1;

/// تصنيف خطأ المنح لرسالة مصممة — أي خطأ آخر يبقى عامًا.
/// التصنيف على رسالة الخادم قبل أن تفقدها طبقة الأخطاء المركزية
/// (مرآة `classifyGrantError` في الويب حرفيًا).
enum GrantAdminErrorKind { notFound, alreadyAdmin, generic }

GrantAdminErrorKind classifyGrantError(String? message) {
  final text = message ?? '';
  if (text.contains('already a platform admin')) {
    return GrantAdminErrorKind.alreadyAdmin;
  }
  if (text.contains('user not found')) return GrantAdminErrorKind.notFound;
  return GrantAdminErrorKind.generic;
}

/// تصنيف خطأ السحب لرسالة مصممة — حارس الأخير له رسالته الخاصة
/// (مرآة `classifyRevokeError` في الويب حرفيًا).
enum RevokeAdminErrorKind { lastAdmin, generic }

RevokeAdminErrorKind classifyRevokeError(String? message) {
  final text = message ?? '';
  if (text.contains('cannot revoke the last platform admin')) {
    return RevokeAdminErrorKind.lastAdmin;
  }
  return RevokeAdminErrorKind.generic;
}
