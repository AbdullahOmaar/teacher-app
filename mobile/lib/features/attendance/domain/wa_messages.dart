import 'package:mister/features/atrisk/domain/whatsapp.dart';
import 'package:mister/features/attendance/domain/models/attendance.dart';
import 'package:mister/features/students/domain/models/student.dart';

/// رسائل واتساب الحضور (وصل/غادر/غياب) — مرآة `features/attendance/
/// api.ts` في الويب حرفيًا: نفس حلّ ولي الأمر ونفس تركيب النصوص،
/// وإرسال يدوي فردي عبر wa.me — لا تلقائية أبدًا (تنبيه البوابة
/// يتولد في القاعدة أصلًا).
///
/// الدوال نقية (بلا l10n مباشر): النصوص المترجمة يمرّرها المتصل
/// جاهزة من مفاتيح ARB ‏(attendance_*_wa_message) — نصوص الويب
/// حرفيًا — فيُختبر الرابط بلا ويدجت (نمط atrisk/domain/whatsapp).

/// بيانات ولي الأمر الفعّالة لطالب: المرتبط (guardians) أولًا ثم
/// حقول الطالب — مرآة `resolveGuardian` في الويب.
({String name, String? phone}) resolveGuardianForStudent(
  Student student,
  GuardianContact? contact, {
  required String Function(String firstName) guardianFallback,
}) {
  final firstName = student.name.trim().split(RegExp(r'\s+')).first;
  final name = contact?.name ??
      ((student.guardianName?.trim().isNotEmpty ?? false)
          ? student.guardianName!
          : guardianFallback(firstName).trim());
  final phone = contact?.phone ?? student.guardianPhone ?? student.phone;
  return (name: name, phone: phone);
}

/// سياق رسائل وصل/غادر الموحّدة — مرآة `ArrivalWaContext` في الويب.
class AttendanceWaContext {
  const AttendanceWaContext({
    required this.sessionDate,
    required this.groupName,
    this.centreName,
  });

  /// تاريخ الحصة بصيغة المخطط YYYY-MM-DD كما في الويب.
  final String sessionDate;
  final String groupName;

  /// اسم السنتر من الهوية البيضاء — null يسقط لصياغة بلا اسم سنتر.
  final String? centreName;
}

/// نصّا قالبَي الوصول/المغادرة جاهزان من l10n — [place] هو مقطع
/// « إلى {centre}»/« من {centre}» أو فارغ عند غياب اسم السنتر.
typedef AttendanceWaTexts = ({
  String Function({
    required String guardian,
    required String name,
    required String place,
    required String group,
    required String date,
  }) arrivalMessage,
  String Function({
    required String guardian,
    required String name,
    required String place,
    required String group,
    required String date,
  }) departureMessage,
  String Function(String centre) arrivalPlace,
  String Function(String centre) departurePlace,
  String Function(String firstName) guardianFallback,
});

String arrivalMessageText(
  Student student,
  GuardianContact? contact,
  AttendanceWaContext ctx,
  AttendanceWaTexts texts,
) {
  final guardian = resolveGuardianForStudent(
    student,
    contact,
    guardianFallback: texts.guardianFallback,
  );
  final place =
      ctx.centreName != null ? texts.arrivalPlace(ctx.centreName!) : '';
  return texts.arrivalMessage(
    guardian: guardian.name,
    name: student.name,
    place: place,
    group: ctx.groupName,
    date: ctx.sessionDate,
  );
}

String departureMessageText(
  Student student,
  GuardianContact? contact,
  AttendanceWaContext ctx,
  AttendanceWaTexts texts,
) {
  final guardian = resolveGuardianForStudent(
    student,
    contact,
    guardianFallback: texts.guardianFallback,
  );
  final place =
      ctx.centreName != null ? texts.departurePlace(ctx.centreName!) : '';
  return texts.departureMessage(
    guardian: guardian.name,
    name: student.name,
    place: place,
    group: ctx.groupName,
    date: ctx.sessionDate,
  );
}

String? _waUrl(String? phone, String message) {
  final base = buildWaLink(phone);
  if (base == null) return null;
  return '$base?text=${Uri.encodeComponent(message)}';
}

String? arrivalWaUrl(
  Student student,
  GuardianContact? contact,
  AttendanceWaContext ctx,
  AttendanceWaTexts texts,
) {
  final guardian = resolveGuardianForStudent(
    student,
    contact,
    guardianFallback: texts.guardianFallback,
  );
  return _waUrl(
    guardian.phone,
    arrivalMessageText(student, contact, ctx, texts),
  );
}

String? departureWaUrl(
  Student student,
  GuardianContact? contact,
  AttendanceWaContext ctx,
  AttendanceWaTexts texts,
) {
  final guardian = resolveGuardianForStudent(
    student,
    contact,
    guardianFallback: texts.guardianFallback,
  );
  return _waUrl(
    guardian.phone,
    departureMessageText(student, contact, ctx, texts),
  );
}

/// رابط إبلاغ الغياب عبر واتساب — مرآة `absenceWaUrl` في الويب.
/// [message] نص `attendance_absence_wa_message` جاهزًا من l10n.
String? absenceWaUrl(
  Student student,
  GuardianContact? contact, {
  required String Function(String firstName) guardianFallback,
  required String Function({
    required String guardian,
    required String name,
    required String date,
  }) message,
  required String sessionDate,
}) {
  final guardian = resolveGuardianForStudent(
    student,
    contact,
    guardianFallback: guardianFallback,
  );
  return _waUrl(
    guardian.phone,
    message(
      guardian: guardian.name,
      name: student.name,
      date: sessionDate,
    ),
  );
}

/// رابط خارجي آمن للعرض/الفتح — مرآة `safeExternalUrl` في الويب
/// (`lib/format.ts`): http/https فقط، وغير ذلك null (لا يُعرض).
String? safeExternalUrl(String raw) {
  final t = raw.trim();
  if (t.isEmpty) return null;
  final uri = Uri.tryParse(t);
  if (uri == null) return null;
  return (uri.scheme == 'https' || uri.scheme == 'http') ? t : null;
}
