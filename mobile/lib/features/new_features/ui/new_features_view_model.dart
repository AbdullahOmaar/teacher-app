// فيوموديل «ما الجديد» — حالة «شوهدت» لهذا الجهاز.
// مرآة `useNewFeatures` في الويب مع فرق العقد (§9-5): الحالة
// محلية (تفضيل جهاز) لا خادمية.
//
// رهنا الويب المقصودان محفوظان: حتى تُعرَف حالة «شوهدت» لا
// تُعرض أي شارة/بطاقة (الحالة null = غير معروفة بعد)؛ والختم
// تفاؤلي محليًا — الشارة والبطاقة تختفيان فور الضغط، والكتابة
// في الخلفية.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';

class NewFeaturesViewModel extends Notifier<Set<String>?> {
  @override
  Set<String>? build() {
    Future.microtask(load);
    return null;
  }

  Future<void> load() async {
    try {
      state = await ref.read(newFeaturesServiceProvider).seenIds();
    } catch (_) {
      // فشل قراءة التفضيل = لا شارات إطلاقاً (مرآة الويب قبل 0073).
    }
  }

  bool isUnseen(String id) {
    final seen = state;
    return seen != null && !seen.contains(id);
  }

  /// ختم خاصية «شوهدت» — يختفي فورًا محليًا؛ فشل الكتابة يُبقي
  /// الحالة التفاؤلية للجلسة (قد تعود الشارة بعد إعادة التشغيل).
  Future<void> markSeen(String id) async {
    final seen = state;
    if (seen == null || seen.contains(id)) return;
    state = {...seen, id};
    try {
      await ref.read(newFeaturesServiceProvider).markSeen(id);
    } catch (_) {
      // بلا مسار خطأ للمستخدم — الختم محلي بالأساس.
    }
  }
}

final newFeaturesViewModelProvider =
    NotifierProvider<NewFeaturesViewModel, Set<String>?>(
  NewFeaturesViewModel.new,
);
