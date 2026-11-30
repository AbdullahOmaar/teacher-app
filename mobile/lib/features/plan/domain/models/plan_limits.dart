/// حدود الباقة الخمس — عقود §9-10 (0058/0059).
/// `null` = بلا حد. محلّل الويب `parsePlanLimits` حرفيًا:
/// مفتاح مشوّه ⇒ null لذلك المفتاح فقط.
class PlanLimits {
  const PlanLimits({
    this.maxStudents,
    this.maxMessagesMonth,
    this.maxStorageMb,
    this.maxTeamMembers,
    this.maxAiMessagesMonth,
  });

  factory PlanLimits.fromJson(Map<String, dynamic> json) => PlanLimits(
        maxStudents: _asInt(json['max_students']),
        maxMessagesMonth: _asInt(json['max_messages_month']),
        maxStorageMb: _asInt(json['max_storage_mb']),
        maxTeamMembers: _asInt(json['max_team_members']),
        maxAiMessagesMonth: _asInt(json['max_ai_messages_month']),
      );

  final int? maxStudents;
  final int? maxMessagesMonth;
  final int? maxStorageMb;
  final int? maxTeamMembers;
  final int? maxAiMessagesMonth;
}

/// عدد صحيح من JSON — غير رقمي ⇒ null (لا رمي).
int? _asInt(Object? value) => value is num ? value.toInt() : null;
