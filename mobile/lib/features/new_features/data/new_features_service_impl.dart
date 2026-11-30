// التنفيذ الحقيقي لخدمة «ما الجديد» — عقود v3.0 §9-5.
// حالة «شوهدت» في SharedPreferences (تفضيل جهاز) تحت مفتاح
// واحد بقائمة سلاسل — ليست جلسة ولا أسرار (قاعدة MASVS:
// الجلسة والتوكنات في secure_storage حصرًا).
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mister/features/new_features/data/new_features_service.dart';
import 'package:mister/features/new_features/domain/new_features.dart';

class NewFeaturesServiceImpl implements NewFeaturesService {
  NewFeaturesServiceImpl(Future<SharedPreferences> prefs) : _prefs = prefs;

  /// مفتاح التخزين الوحيد — قائمة معرّفات مشاهَدة.
  static const String seenKey = 'new_features_seen_ids';

  final Future<SharedPreferences> _prefs;

  @override
  List<NewFeatureDef> registry() => newFeaturesRegistry;

  @override
  Future<Set<String>> seenIds() async {
    final prefs = await _prefs;
    return prefs.getStringList(seenKey)?.toSet() ?? const {};
  }

  @override
  Future<void> markSeen(String id) async {
    final prefs = await _prefs;
    final seen = prefs.getStringList(seenKey)?.toSet() ?? <String>{};
    if (seen.add(id)) {
      await prefs.setStringList(seenKey, seen.toList()..sort());
    }
  }
}
