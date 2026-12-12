/// سجل الفيتشرز — مرآة `src/lib/features/registry.ts` في الويب.
///
/// ٢٥ مفتاحاً، كلها قابلة للقفل بالباقة عدا الرئيسية (قرار الويب:
/// `lockable: key !== 'home'`). كل مفتاح يحرس بادئة مسار أو أكثر.
///
/// **لا حالة هنا.** الحالة تأتي بيانات من الخادم (`effective_entitlements`)
/// وتُرسم كما هي؛ السجل يعرّف المفاتيح والمسارات فقط.
library;

/// الحالة الثلاثية لعنصر — مرآة `FeatureState` في الويب.
enum FeatureState { working, planLocked, hidden }

/// تعريف عنصر واحد: مفتاحه، بادئات المسارات التي يحرسها، وهل يقبل القفل.
class FeatureDef {
  const FeatureDef({
    required this.key,
    required this.paths,
    this.lockable = true,
  });

  final String key;
  final List<String> paths;
  final bool lockable;
}

/// الجدول الحرفي لـ`FEATURE_DEFS` في الويب.
const List<FeatureDef> featureRegistry = [
  FeatureDef(key: 'home', paths: ['/'], lockable: false),
  FeatureDef(key: 'attendance', paths: ['/attendance']),
  FeatureDef(key: 'students', paths: ['/students']),
  FeatureDef(key: 'groups', paths: ['/groups']),
  FeatureDef(key: 'schedule', paths: ['/schedule']),
  FeatureDef(key: 'homework', paths: ['/homework']),
  FeatureDef(key: 'grades', paths: ['/grades', '/assessments']),
  FeatureDef(key: 'invoices', paths: ['/invoices']),
  FeatureDef(key: 'money', paths: ['/money']),
  FeatureDef(key: 'analytics', paths: ['/analytics']),
  FeatureDef(key: 'at_risk', paths: ['/at-risk']),
  FeatureDef(key: 'activity_log', paths: ['/activity-log']),
  FeatureDef(key: 'ai_assistant', paths: ['/assistant']),
  FeatureDef(key: 'portal_links', paths: ['/portal-links']),
  FeatureDef(key: 'notifications', paths: ['/notifications']),
  FeatureDef(key: 'announcements', paths: ['/announcements']),
  FeatureDef(key: 'personal_page', paths: ['/profile-page']),
  FeatureDef(key: 'booking_page', paths: ['/settings/booking-link']),
  FeatureDef(key: 'export', paths: ['/export']),
  FeatureDef(key: 'backup', paths: ['/backup']),
  FeatureDef(key: 'feedback', paths: ['/feedback']),
  FeatureDef(key: 'support', paths: ['/support']),
  FeatureDef(key: 'team_accounts', paths: ['/settings/team']),
  FeatureDef(key: 'multi_centre', paths: ['/settings/centres']),
  FeatureDef(key: 'whatsapp_settings', paths: ['/settings/whatsapp']),
];

/// مفتاح الفيتشر الذي يحرس مساراً — أو null إن لم يكن محروساً.
/// مطابقة الويب: `/` بالمساواة فقط، وغيرها بالمساواة أو بادئة بشرطة.
String? featureKeyForPath(String pathname) {
  for (final def in featureRegistry) {
    for (final prefix in def.paths) {
      if (prefix == '/') {
        if (pathname == '/') return def.key;
      } else if (pathname == prefix || pathname.startsWith('$prefix/')) {
        return def.key;
      }
    }
  }
  return null;
}
