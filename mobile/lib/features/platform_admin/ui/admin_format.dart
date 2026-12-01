// تنسيقات عرض لوحة الأدمن — أرقام لاتينية دائمًا (قرار الويب
// الموثّق `ar-EG-u-nu-latn` — نفس قاعدة `core/ui/format.dart`)،
// وتُبنى يدويًا بلا `DateFormat` (درس F2-T6: بيانات locale غير
// مهيأة خارج الويدجت).

/// تاريخ قصير `d/m/yyyy` من لحظة ISO — غائب/مشوّه ⇒ `—`.
String formatAdminDate(String? iso) {
  final parsed = _parse(iso);
  if (parsed == null) return '—';
  return '${parsed.day}/${parsed.month}/${parsed.year}';
}

/// تاريخ + وقت قصير `d/m/yyyy h:mm ص/م` — غائب/مشوّه ⇒ `—`.
String formatAdminDateTime(String? iso) {
  final parsed = _parse(iso);
  if (parsed == null) return '—';
  var hour = parsed.hour;
  final suffix = hour >= 12 ? 'م' : 'ص';
  hour = hour % 12;
  if (hour == 0) hour = 12;
  final minute = parsed.minute.toString().padLeft(2, '0');
  return '${parsed.day}/${parsed.month}/${parsed.year} $hour:$minute $suffix';
}

DateTime? _parse(String? iso) {
  if (iso == null || iso.isEmpty) return null;
  final parsed = DateTime.tryParse(iso);
  return parsed?.toLocal();
}

/// نهاية اليوم المحلي بصيغة ISO — مرآة `dateInputToIso` في الويب
/// (تاريخ الحقل ⇒ `T23:59:59` محلي ثم ISO) لضبط نهاية التجربة.
String dateInputToIso(DateTime date) =>
    DateTime(date.year, date.month, date.day, 23, 59, 59)
        .toUtc()
        .toIso8601String();

/// حقل تاريخ ISO إلى `DateTime` محلي لمنتقي التاريخ — null ⇒ null.
DateTime? isoToDate(String? iso) => _parse(iso);
