// قواعد صفحة إدارة روابط البوابة النقية — مرآة
// `PortalManagePage.tsx` في الويب حرفيًا (بلا شبكة ولا واجهة).
import 'package:mister/features/portal/domain/models/portal.dart';
import 'package:mister/features/portal/domain/portal_helpers.dart';
import 'package:mister/features/students/domain/models/student.dart';

/// خريطة طالب ← تاريخ انتهاء رابطه النشط (`activeByStudent` في
/// الويب): أول رابط نشط لكل طالب بترتيب القائمة؛ الملغى والمنتهي
/// لا يدخلان — فغياب الطالب من الخريطة يعني «لا يوجد رابط».
Map<String, String> activeLinkExpiryByStudent(
  List<GuardianAccessToken> tokens, {
  DateTime? now,
}) {
  final map = <String, String>{};
  for (final token in tokens) {
    if (map.containsKey(token.studentId)) continue;
    final status = tokenStatusOf(
      revokedAt: token.revokedAt,
      expiresAt: DateTime.parse(token.expiresAt),
      now: now,
    );
    if (status == TokenStatus.active) {
      map[token.studentId] = token.expiresAt;
    }
  }
  return map;
}

/// طلاب الصفحة: النشطون فقط (الموقوفون خارجها كما الويب)، ثم
/// تصفية البحث الفوري بنفس حقول قائمة طلاب الويب (اسم/كود/موبايل
/// الطالب وولي أمره/الصف) — مطابقة جزئية بلا حساسية لحالة الأحرف.
List<Student> filterPortalManageStudents(
  List<Student> students,
  String query,
) {
  final active = students.where((s) => !s.paused).toList();
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return active;
  return active.where((s) {
    final haystack = [
      s.name,
      s.publicCode,
      s.phone ?? '',
      s.guardianPhone ?? '',
      s.grade ?? '',
    ].join(' ').toLowerCase();
    return haystack.contains(q);
  }).toList();
}
