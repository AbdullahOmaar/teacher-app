// خدمة «ما الجديد» — عقود v3.0 §9-5.
// السجل مرآة `registry.ts` حرفيًا (انظر `new_features.dart`)؛
// وحالة «شوهدت» تخزين محلي في تفضيل جهاز — مش جلسة ومش خادم
// (انحراف مقصود عن الويب: الويب يخزنها خادميًا في
// `teacher_feature_seen`؛ والعقد هنا يلزم التخزين المحلي).
import 'package:mister/features/new_features/domain/new_features.dart';

abstract class NewFeaturesService {
  /// السجل كاملًا — مرآة `NEW_FEATURES` في الويب.
  List<NewFeatureDef> registry();

  /// معرّفات الخصائص المشاهَدة على هذا الجهاز.
  Future<Set<String>> seenIds();

  /// ختم خاصية «شوهدت» على هذا الجهاز (idempotent).
  Future<void> markSeen(String id);
}
