import 'package:mister/features/platform_admin/domain/models/platform_admin_core_models.dart';

/// دوال حالة النظام النقية — عقود §9-4 v3.9.
/// مرآة `platform-admin/systemStatus.ts` حرفيًا (بلا فحوص حية —
/// الفحصان الحيان في التنفيذ).

/// مفتاح آخر نسخة ليلية ناجحة في platform_settings — عقد آلية النسخ.
const String lastBackupKey = 'last_backup_at';

/// مفتاح قفل التسجيل في platform_settings — عقد 0057/0066.
const String registrationOpenKey = 'registration_open';

/// مهلة فحوص السلامة الحية (3A-954) — 5ث.
const int healthProbeTimeoutMs = 5000;

/// تنقية قيمة رابط البرودكشن الخام من الإعداد: نص http(s) مقصوص أو
/// null. أي قيمة بلا بروتوكول ويب تُرفض — لا يُعرض رابط مشوّه أبداً.
String? resolveProductionUrl(String? raw) {
  final value = (raw ?? '').trim();
  if (value.isEmpty) return null;
  if (!value.startsWith('https://') && !value.startsWith('http://')) {
    return null;
  }
  return value.replaceAll(RegExp(r'/+$'), '');
}

/// بناء الروابط الثلاثة من أصل البيئة الجارية ورابط البرودكشن المضبوط.
/// الأصل هنا غير فارغ دائمًا (التنفيذ لا يستدعيها بأصل فارغ — انظر
/// `systemLinks()` في التنفيذ: الأصل الفارغ ⇒ ديمو/حجز null).
SystemLinks buildSystemLinks(String origin, String? production) {
  final base = origin.replaceAll(RegExp(r'/+$'), '');
  return SystemLinks(
    production: production,
    demo: base,
    booking: '$base/book',
  );
}

/// تحويل قيمة last_backup_at الخام (jsonb) إلى لحظة ISO: نص تاريخ
/// صالح فقط؛ أي شكل آخر (غائب/رقم/نص مشوّه) = null فتُعرض حالة
/// «لسه مش مفعّلة» بدل لحظة مخترعة.
String? parseBackupValue(Object? value) {
  if (value is! String || value.isEmpty) return null;
  return DateTime.tryParse(value) == null ? null : value;
}
