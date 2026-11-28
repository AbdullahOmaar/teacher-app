import 'package:mister/features/atrisk/domain/models/at_risk.dart';

/// عقود فيز 2 v2.0 (§8-2) — واجهة AtRiskRepository (atrisk/api.ts).
abstract class AtRiskRepository {
  /// fetchAtRisk في الويب.
  Future<AtRiskResult> fetch(String teacherId);

  /// markAtRiskFollowedUp في الويب.
  Future<void> markFollowedUp(String teacherId, String studentId);
}
