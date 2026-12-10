import 'package:mister/features/groups/domain/models/group.dart';

/// منطق توليد الحصص النقي — مرآة `src/features/schedule/api.ts` في الويب
/// (D132-ب): نافذة الشهور، أرضية تاريخ الإنشاء، وذاكرة جلسة الشهور
/// المضمونة. التوليد نفسه RPC خادمي (`generate_teacher_sessions` ‏0022)
/// والعميل يضمن فقط أن الشهور المطلوبة طُلبت مرة واحدة في الجلسة.

/// بداية شهر التاريخ بصيغة 'YYYY-MM-01'.
String monthStartStr(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-01';

/// بداية شهر مزاح بعدد الشهور [n] عن شهر [monthStart] ('YYYY-MM-01').
String addMonthsStr(String monthStart, int n) {
  final parts = monthStart.split('-');
  final shifted = DateTime(int.parse(parts[0]), int.parse(parts[1]) + n);
  return monthStartStr(shifted);
}

/// آخر يوم في شهر [monthStart] بصيغة 'YYYY-MM-DD'.
String monthEndStr(String monthStart) {
  final parts = monthStart.split('-');
  final end = DateTime(int.parse(parts[0]), int.parse(parts[1]) + 1, 0);
  return '${end.year.toString().padLeft(4, '0')}-${end.month.toString().padLeft(2, '0')}-${end.day.toString().padLeft(2, '0')}';
}

/// بدايات الشهور التي يغطيها المدى [from]..[to] شاملاً الطرفين —
/// مرآة `monthsCovering` في الويب.
List<String> monthsCovering(DateTime from, DateTime to) {
  final out = <String>[];
  var cur = monthStartStr(from);
  final last = monthStartStr(to);
  while (cur.compareTo(last) <= 0) {
    out.add(cur);
    cur = addMonthsStr(cur, 1);
  }
  return out;
}

/// نافذة التوليد الافتراضية حول اليوم: الماضي + الحالي + القادم —
/// مرآة `generationWindowMonths` في الويب (تخدم الرئيسية والحضور
/// والفوترة الشهرية، وتتوسع لشهور مدى العرض عند التنقّل).
List<String> generationWindowMonths(DateTime today) {
  final cur = monthStartStr(today);
  return [addMonthsStr(cur, -1), cur, addMonthsStr(cur, 1)];
}

/// تاريخ اللحظة بتوقيت القاهرة بصيغة 'YYYY-MM-DD' — مرآة `cairoDateStr`
/// في الويب (Intl/Africa/Cairo). مصر: UTC+2، وصيفي UTC+3 من آخر جمعة
/// في أبريل حتى آخر خميس في أكتوبر (من 2023).
String cairoDateStr(DateTime instant) {
  final utc = instant.toUtc();
  final cairo = utc.add(Duration(hours: _cairoOffsetHours(utc)));
  return '${cairo.year.toString().padLeft(4, '0')}-${cairo.month.toString().padLeft(2, '0')}-${cairo.day.toString().padLeft(2, '0')}';
}

int _cairoOffsetHours(DateTime utc) {
  if (utc.year < 2023) return 2;
  // بداية الصيفي: آخر جمعة في أبريل 00:00 محلي (UTC+2) = الخميس 22:00Z.
  final dstStart = _lastWeekdayOfMonth(utc.year, 4, DateTime.friday)
      .subtract(const Duration(hours: 2));
  // نهاية الصيفي: آخر خميس في أكتوبر 24:00 محلي (UTC+3) = الخميس 21:00Z.
  final dstEnd = _lastWeekdayOfMonth(utc.year, 10, DateTime.thursday)
      .add(const Duration(hours: 21));
  return !utc.isBefore(dstStart) && utc.isBefore(dstEnd) ? 3 : 2;
}

/// منتصف ليل UTC لآخر يوم [weekday] (ترقيم Dart: الاثنين=1..الأحد=7)
/// في الشهر المعطى.
DateTime _lastWeekdayOfMonth(int year, int month, int weekday) {
  var d = DateTime.utc(year, month + 1, 0);
  while (d.weekday != weekday) {
    d = d.subtract(const Duration(days: 1));
  }
  return d;
}

/// المجموعات التي يستحق جدولها التوليد: نشطة (غير مؤرشفة) ولها أيام
/// جدول — مرآة مرشح `ensureSessionsGenerated` في الويب
/// (`groupSlotsOf(g).length > 0 && archived_at == null`). نموذج فلاتر
/// يقرأ مرآة `days` القديمة لا عمود `slots`، فالأيام غير الخالية هي
/// المقابل المتاح هنا.
List<Group> schedulableGroups(List<Group> groups) => groups
    .where((g) => g.days.isNotEmpty && g.archivedAt == null)
    .toList();

/// شهور تستحق التوليد (MR-D25): شهر ينتهي قبل إنشاء كل المجموعات
/// النشطة لا يُطلب إطلاقاً — لا حصة قبل يوم إنشاء المجموعة بتوقيت
/// القاهرة. بلا مجموعات نشطة تُعاد الشهور كما هي (الويب حرفيًا).
/// مرآة `monthsToGenerate` في الويب؛ `created_at` في فلاتر إلزامي
/// دائماً فلا فرع «مجموعة بلا تاريخ إنشاء» كما في الويب.
List<String> monthsToGenerate(List<Group> groups, List<String> monthStarts) {
  final active = groups.where((g) => g.archivedAt == null).toList();
  if (active.isEmpty) return monthStarts;
  final earliest = active.map((g) => cairoDateStr(g.createdAt)).toList()
    ..sort();
  return monthStarts
      .where((m) => monthEndStr(m).compareTo(earliest.first) >= 0)
      .toList();
}

/// ذاكرة جلسة التوليد — مرآة `ensuredKeys` في الويب: مفاتيح
/// (مدرس، مجموعة، شهر) اكتمل توليدها فلا يتكرر RPC لها داخل نفس
/// جلسة التطبيق. زر «تحديث الحصص» يمسحها لإعادة توليد كاملة.
/// تعيش في نسخة الريبو الواحدة (provider) طوال عمر التطبيق.
class GenerationCache {
  final Set<String> _ensuredKeys = {};

  /// الشهور المطلوبة التي لم تُضمَن بعد لأي مجموعة نشطة واحدة على
  /// الأقل — مرآة حساب `pendingMonths` في الويب.
  List<String> pendingMonths(
    String teacherId,
    List<Group> active,
    List<String> wantedMonths,
  ) {
    return wantedMonths
        .where(
          (month) => active.any(
            (g) => !_ensuredKeys.contains('$teacherId|${g.id}|$month'),
          ),
        )
        .toList();
  }

  /// تعليم الشهور مضمونة لكل المجموعات النشطة — بعد نجاح RPC فقط؛
  /// عند الخطأ لا يُعلَّم شيء فتعيد المحاولة القادمة الاستدعاء كاملاً.
  void markEnsured(
    String teacherId,
    List<Group> active,
    List<String> months,
  ) {
    for (final g in active) {
      for (final month in months) {
        _ensuredKeys.add('$teacherId|${g.id}|$month');
      }
    }
  }

  /// مسح الذاكرة — زر التحديث اليدوي (مرآة `resetGenerationCache`).
  void reset() => _ensuredKeys.clear();
}
