// سجل «ما الجديد» — عقود v3.0 §9-5.
// مرآة `features/newFeatures/registry.ts` حرفيًا: المعرّفات +
// أول إصدار + مسارات الدخول + مفاتيح نص بطاقة التعريف.
// مفاتيح النص هنا أسماء مفاتيح ARB للموبايل (`whatsnew_*`)؛
// مفاتيح الويب المقابلة (`whatsNew.*`) موثّقة في التعليقات.

/// تعريف خاصية مسجلة — مرآة `NewFeatureDef` في الويب.
class NewFeatureDef {
  const NewFeatureDef({
    required this.id,
    required this.sinceVersion,
    required this.path,
    required this.titleArbKey,
    required this.bodyArbKey,
  });

  /// معرّف ثابت لا يتغير أبدًا بعد النشر (مفتاح حالة «شوهدت»).
  final String id;

  /// أول إصدار ظهرت فيه الخاصية — توثيقي.
  final String sinceVersion;

  /// مسار الدخول الرئيسي — الشارة تظهر على مداخله.
  final String path;

  /// اسم مفتاح ARB لعنوان بطاقة التعريف.
  final String titleArbKey;

  /// اسم مفتاح ARB لجسم بطاقة التعريف.
  final String bodyArbKey;
}

/// خصائص إصدار 2.0 (فيز 2) — البذرة الأولى للسجل (مرآة `NEW_FEATURES`).
const List<NewFeatureDef> newFeaturesRegistry = [
  NewFeatureDef(
    id: 'assistant-deterministic',
    sinceVersion: '2.0',
    path: '/assistant',
    // الويب: whatsNew.assistantTitle / whatsNew.assistantBody
    titleArbKey: 'whatsnew_assistant_title',
    bodyArbKey: 'whatsnew_assistant_body',
  ),
  NewFeatureDef(
    id: 'platform-announcements',
    sinceVersion: '2.0',
    path: '/announcements',
    // الويب: whatsNew.announcementsTitle / whatsNew.announcementsBody
    titleArbKey: 'whatsnew_announcements_title',
    bodyArbKey: 'whatsnew_announcements_body',
  ),
  NewFeatureDef(
    id: 'support-tickets',
    sinceVersion: '2.0',
    path: '/support',
    // الويب: whatsNew.supportTitle / whatsNew.supportBody
    titleArbKey: 'whatsnew_support_title',
    bodyArbKey: 'whatsnew_support_body',
  ),
  NewFeatureDef(
    id: 'teacher-feedback',
    sinceVersion: '2.0',
    path: '/feedback',
    // الويب: whatsNew.feedbackTitle / whatsNew.feedbackBody
    titleArbKey: 'whatsnew_feedback_title',
    bodyArbKey: 'whatsnew_feedback_body',
  ),
];

/// مرآة `featureById` في الويب.
NewFeatureDef? featureById(String id) {
  for (final def in newFeaturesRegistry) {
    if (def.id == id) return def;
  }
  return null;
}

/// مرآة `featureForPath` في الويب — مطابقة تامة للمسار الأساسي
/// (بلا استعلام).
NewFeatureDef? featureForPath(String path) {
  final base = path.split('?').first;
  for (final def in newFeaturesRegistry) {
    if (def.path == base) return def;
  }
  return null;
}

/// مرآة `unseenFeatures` في الويب — المسجلة التي لم تُشاهَد بعد.
List<NewFeatureDef> unseenFeatures(Set<String> seenIds) {
  return newFeaturesRegistry.where((f) => !seenIds.contains(f.id)).toList();
}
