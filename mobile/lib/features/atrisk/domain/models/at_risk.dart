/// موديلات «معرّضون للفقد» — عقود فيز 2 v2.0 (§8-2). منقولة من
/// `src/features/atrisk/api.ts` في الويب (قاعدة الاشتقاق في Domain
/// عند التنفيذ الحقيقي — هذا الموديل يحمل نتيجتها فقط).
///
/// انحراف موثّق عن شكل الويب: سبب الخطر في الويب (AtRiskReason) يحمل
/// `text` — نصًا عربيًا مُنسَّقًا مسبقًا بدوال t() وقت الاشتقاق. في
/// الموبايل لا نصوص جاهزة في الموديلات: السبب يحمل معاملاته فقط
/// (streak/groupName/monthsSpan/amount) والواجهة تُركّب النص من نفس
/// مفاتيح ARB ‏(atrisk_reason_absence / atrisk_reason_overdue /
/// atrisk_sessions / atrisk_months_span). الحقول نفسها من الويب حرفيًا.
enum AtRiskReasonKind { absence, overdue }

class AtRiskReason {
  const AtRiskReason({
    required this.kind,
    required this.eventAt,
    this.streak,
    this.groupName,
    this.monthsSpan,
    this.amount,
  });

  final AtRiskReasonKind kind;

  /// ميعاد أحدث حدث خطر في هذا السبب — مرجع مقارنة المتابعة في الويب.
  final DateTime eventAt;

  /// [absence] طول سلسلة الغياب المتتالي.
  final int? streak;

  /// [absence] اسم مجموعة السلسلة الأسوأ.
  final String? groupName;

  /// [overdue] امتداد المتأخرات بالشهور (شامل الطرفين).
  final int? monthsSpan;

  /// [overdue] مجموع أرصدة الفواتير المتأخرة فقط.
  final double? amount;
}

/// طالب معرّض — AtRiskStudent في الويب: الطالب (RosterStudent =
/// id/name/public_code/phone/guardian_name/guardian_phone) مسطّحًا هنا
/// كما في موديلات الموبايل، + أسبابه + مفاتيح ترتيبه + جهة اتصال ولي
/// الأمر المحلولة (GuardianContact: name/phone).
class AtRiskStudent {
  const AtRiskStudent({
    required this.studentId,
    required this.studentName,
    required this.studentCode,
    this.phone,
    this.guardianName,
    this.guardianPhone,
    required this.reasons,
    required this.absenceStreak,
    required this.overdueAmount,
    this.contactName,
    this.contactPhone,
  });

  final String studentId;
  final String studentName;

  /// public_code.
  final String studentCode;
  final String? phone;
  final String? guardianName;
  final String? guardianPhone;
  final List<AtRiskReason> reasons;

  /// أطول سلسلة غياب (0 عند غياب السبب) — مفتاح ترتيب في الويب.
  final int absenceStreak;

  /// مجموع المتأخرات (0 عند غياب السبب) — مفتاح ترتيب في الويب.
  final double overdueAmount;

  /// جهة اتصال ولي الأمر من guardians (GuardianContact في الويب).
  final String? contactName;
  final String? contactPhone;
}

/// نتيجة جلب المعرّضين — عقود §8-2 (`AtRiskRepository.fetch`).
/// ملاحظة عقد: الويب يعيد List<AtRiskStudent> مباشرة (fetchAtRisk)؛
/// العقد v2.0 يسمّي النوع AtRiskResult — فهذا غلاف رفيع حول القائمة
/// نفسها بلا حقول إضافية.
class AtRiskResult {
  const AtRiskResult({required this.students});

  final List<AtRiskStudent> students;
}
