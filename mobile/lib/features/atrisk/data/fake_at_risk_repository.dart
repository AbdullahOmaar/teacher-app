import 'package:mister/core/data/fake_database.dart';
import 'package:mister/features/atrisk/data/at_risk_repository.dart';
import 'package:mister/features/atrisk/domain/models/at_risk.dart';

/// تنفيذ وهمي لـ AtRiskRepository بنفس واجهة عقد v2.0 §8-2 حرفيًا —
/// لوضع تطوير الواجهة (USE_FAKE_DATA) فقط. قاعدة الاشتقاق الحقيقية
/// (غياب متتالٍ/متأخرات ممتدة + إخفاء المتابعة) في Domain التنفيذ
/// الحقيقي؛ الوهمي يعيد قائمة مزروعة ويسجّل المتابعة بإخفاء الطالب.
class FakeAtRiskRepository implements AtRiskRepository {
  FakeAtRiskRepository([FakeDatabase? db]) : _db = db ?? FakeDatabase.instance;

  final FakeDatabase _db;

  Future<void> _delay() =>
      Future<void>.delayed(const Duration(milliseconds: 250));

  @override
  Future<AtRiskResult> fetch(String teacherId) async {
    await _delay();
    return AtRiskResult(students: List.of(_db.atRiskStudents));
  }

  @override
  Future<void> markFollowedUp(String teacherId, String studentId) async {
    await _delay();
    _db.atRiskStudents.removeWhere((s) => s.studentId == studentId);
  }
}
