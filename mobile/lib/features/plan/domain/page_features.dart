/// مفاتيح فيتشرز الصفحات الـ25 — مرآة `PAGE_FEATURE_KEYS` في سجل
/// الويب (`src/lib/features/registry.ts` — 0100) بنفس الترتيب:
/// قائمة «مزايا باقتك» في بطاقة الباقة تُرسم بهذا الترتيب،
/// والمخفية (`hidden`) لا تُذكر أصلًا (طبقة عرض فقط).
const List<String> pageFeatureKeys = [
  'home',
  'attendance',
  'students',
  'groups',
  'schedule',
  'homework',
  'grades',
  'invoices',
  'money',
  'analytics',
  'at_risk',
  'activity_log',
  'ai_assistant',
  'portal_links',
  'notifications',
  'announcements',
  'personal_page',
  'booking_page',
  'export',
  'backup',
  'feedback',
  'support',
  'team_accounts',
  'multi_centre',
  'whatsapp_settings',
];

/// حالة فيتشر محسومة خادميًا (0100): `working`/`plan_locked`/
/// `hidden` — أي قيمة أخرى/غياب ⇒ `working` (تدهور آمن نحو
/// السلوك الحالي، مرآة `parseFeatureStates` في الويب).
String featureStateOf(Map<String, String> states, String key) {
  final state = states[key];
  return switch (state) {
    'plan_locked' || 'hidden' => state!,
    _ => 'working',
  };
}

/// حالة الصفحة الشخصية — قبل 0100 (لا حقل states) الاشتقاق
/// الموروث الوحيد في الويب: `features.personal_page` ليست true
/// ⇒ مقفولة بباقة؛ وبعدها الحالة المحسومة خادميًا حرفيًا.
String personalPageState({
  required bool statesAvailable,
  required Map<String, String> states,
  required bool personalPageFeature,
}) {
  if (!statesAvailable) {
    return personalPageFeature ? 'working' : 'plan_locked';
  }
  return featureStateOf(states, 'personal_page');
}
