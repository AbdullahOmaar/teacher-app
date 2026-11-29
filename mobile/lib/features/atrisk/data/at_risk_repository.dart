import 'package:mister/features/atrisk/domain/models/at_risk.dart';

/// عقود فيز 2 v2.2 (§8-2) — واجهة AtRiskRepository (atrisk/api.ts).
abstract class AtRiskRepository {
  /// fetchAtRisk في الويب — القائمة مباشرة بلا غلاف (v2.2).
  Future<List<AtRiskStudent>> fetch(String teacherId);

  /// markAtRiskFollowedUp في الويب.
  Future<void> markFollowedUp(String teacherId, String studentId);
}
