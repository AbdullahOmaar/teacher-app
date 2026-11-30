// تنفيذ وهمي لخدمة «ما الجديد» — لوضع تطوير الواجهة واختباراتها فقط.
// حالة «شوهدت» في ذاكرة؛ `seen` الافتراضية فارغة (كل الخصائص
// غير مشاهَدة — فبطاقات التعريف والشارات تظهر).
import 'package:mister/features/new_features/data/new_features_service.dart';
import 'package:mister/features/new_features/domain/new_features.dart';

class FakeNewFeaturesService implements NewFeaturesService {
  FakeNewFeaturesService({Set<String>? seen}) : _seen = Set.of(seen ?? const {});

  final Set<String> _seen;

  Set<String> get liveSeen => Set.unmodifiable(_seen);

  @override
  List<NewFeatureDef> registry() => newFeaturesRegistry;

  @override
  Future<Set<String>> seenIds() async => Set.of(_seen);

  @override
  Future<void> markSeen(String id) async {
    _seen.add(id);
  }
}
