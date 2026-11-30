import 'dart:math';

import 'package:mister/features/platform_admin/domain/models/platform_admin_core_models.dart';
import 'package:mister/features/platform_admin/domain/models/platform_admin_enums.dart';

/// اشتقاقات لوحة القيادة النقية — عقود §9-4 v3.9.
/// مرآة `platform-admin/dashboard.ts` حرفيًا.

/// ترجمة خيار التفعيل إلى باقة + نهاية تجربة: تجربة البرو = باقة pro
/// بنهاية بعد 30 يوماً من لحظة التفعيل، وباقي الخيارات باقة مباشرة
/// بلا نهاية تجربة. now قابل للحقن للاختبار الحتمي.
({String planSlug, String? trialEndsAt}) activationPlan(
  ActivationChoice choice, [
  DateTime? now,
]) {
  if (choice == ActivationChoice.proTrial) {
    final at = (now ?? DateTime.now())
        .add(const Duration(days: proTrialDays));
    return (planSlug: 'pro', trialEndsAt: at.toUtc().toIso8601String());
  }
  return (planSlug: choice.wire, trialEndsAt: null);
}

/// اتجاه عدّاد الشهر: جديد هذا الشهر مقابل جديد الشهر الماضي.
class MomChange {
  const MomChange({required this.direction, required this.pct});

  final MomChangeDirection direction;

  /// نسبة التغير — null عندما لا قاعدة للمقارنة (الماضي صفر والآن موجب).
  final int? pct;
}

/// قرار اتجاه الشهر النقي: الصعود/الهبوط من مقارنة العددين، والنسبة
/// محسوبة على أساس الشهر الماضي؛ ماضٍ صفري وآنٍ موجب = صعود بلا نسبة
/// (لا قسمة على صفر ولا نسبة مخترعة)، وصفر/صفر = ثبات بنسبة 0.
MomChange momChange(int thisMonth, int lastMonth) {
  if (thisMonth == lastMonth) {
    return const MomChange(direction: MomChangeDirection.flat, pct: 0);
  }
  if (thisMonth > lastMonth) {
    return MomChange(
      direction: MomChangeDirection.up,
      pct: lastMonth > 0
          ? ((thisMonth - lastMonth) / lastMonth * 100).round()
          : null,
    );
  }
  return MomChange(
    direction: MomChangeDirection.down,
    pct: ((lastMonth - thisMonth) / lastMonth * 100).round(),
  );
}

/// نقاط منحنى SVG جاهزة للرسم: خط التراكمي + مضلّع المساحة تحته.
class GrowthPolyline {
  const GrowthPolyline({
    required this.line,
    required this.area,
    required this.max,
  });

  final String line;
  final String area;
  final int max;
}

/// تنسيق عددي بمعنى JS (`String(number)`): الصحيح بلا `.0`.
String _fmtNum(num value) =>
    value == value.truncateToDouble()
        ? value.truncate().toString()
        : value.toString();

/// تقريب لمنزلة عشرية واحدة بمعنى JS (`Math.round(x * 10) / 10`).
double _round1(double value) => (value * 10).round() / 10;

/// تحويل سلسلة النمو إلى نقاط polyline داخل صندوق العرض: التراكمي
/// يُقاس على أعلى قيمة في السلسلة (بحد أدنى 1 حتى لا تنهار سلسلة
/// الأصفار)، والأيام موزعة بالتساوي أفقياً. سلسلة من يوم واحد ترسم
/// نقطة ممتدة أفقياً لا خطاً منحدراً مخترعاً.
GrowthPolyline growthPolyline(
  List<GrowthDay> growth,
  double width,
  double height,
  double padding,
) {
  final peak = growth.map((d) => d.cumulative).fold(1, (a, b) => a > b ? a : b);
  final innerW = max(0.0, width - padding * 2);
  final innerH = max(0.0, height - padding * 2);
  final stepX = growth.length > 1 ? innerW / (growth.length - 1) : 0.0;
  final points = <String>[];
  for (var i = 0; i < growth.length; i++) {
    final d = growth[i];
    final x = padding + (growth.length > 1 ? i * stepX : innerW / 2);
    final y = padding + innerH - (d.cumulative / peak) * innerH;
    points.add('${_fmtNum(_round1(x))},${_fmtNum(_round1(y))}');
  }
  final line = points.join(' ');
  final area = points.isNotEmpty
      ? '${_fmtNum(padding)},${_fmtNum(height - padding)} $line '
          '${_fmtNum(padding + (growth.length > 1 ? innerW : innerW / 2))},'
          '${_fmtNum(height - padding)}'
      : '';
  return GrowthPolyline(line: line, area: area, max: peak);
}

/// طلبات التفعيل المعلّقة: مساحات بلا تفعيل حساب، الأقدم أولاً (أقدم
/// انتظاراً يُعالج أولاً) — مصدر زر التفعيل الفوري في لوحة القيادة.
List<PlatformWorkspace> pendingActivations(
  List<PlatformWorkspace> workspaces,
) {
  final pending =
      workspaces.where((w) => !w.accountActivated).toList();
  pending.sort((a, b) => a.createdAt.compareTo(b.createdAt));
  return pending;
}

/// أحدث المسجلين: الأحدث إنشاءً أولاً بحدّ العدد المطلوب.
List<PlatformWorkspace> latestRegistrants(
  List<PlatformWorkspace> workspaces,
  int limit,
) {
  final sorted = [...workspaces]
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  final take = limit < 0 ? 0 : limit;
  return sorted.take(take).toList();
}

/// مرشّح بحث صفحة المدرسين: مطابقة جزئية بلا حساسية لحالة الأحرف على
/// الاسم والهاندل والبريد؛ استعلام فارغ يرجع القائمة كما هي.
List<PlatformWorkspace> filterWorkspaces(
  List<PlatformWorkspace> workspaces,
  String query,
) {
  final q = query.trim().toLowerCase();
  if (q == '') return workspaces;
  return workspaces
      .where(
        (w) =>
            w.displayName.toLowerCase().contains(q) ||
            (w.handle ?? '').toLowerCase().contains(q) ||
            w.ownerEmail.toLowerCase().contains(q),
      )
      .toList();
}

/// أساس تمديد التجربة النقي (مرآة قاعدة 0090): التمديد يبدأ من
/// الأبعد من النهاية الحالية والآن — نهاية مستقبلية تُمدَّد من
/// نهايتها، ومنقضية/غائبة من الآن. now قابل للحقن للاختبار.
DateTime trialExtensionBase(String? currentEnd, [DateTime? now]) {
  final at = now ?? DateTime.now();
  if (currentEnd == null || currentEnd.isEmpty) return at;
  final end = DateTime.tryParse(currentEnd);
  if (end == null || end.isBefore(at)) return at;
  return end;
}
