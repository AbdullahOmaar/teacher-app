// مؤشرات الرئيسية وهدف تحصيل الشهر — مرآة `KpiCard`/`DeltaLine`
// وبطاقة الهدف في `HomePage.tsx` بالويب: شبكة عمودين عند 375px،
// البطاقات المالية للمالك فقط، وكل مؤشر بدلتا نفس أيام الشهر
// الماضي عدا «غير المسددة» فتحمل تعريفها/تقسيمها.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/features/home/domain/home_calc.dart';
import 'package:mister/features/home/ui/home_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

class HomeKpiGrid extends StatelessWidget {
  const HomeKpiGrid({required this.data, super.key});

  final HomeData data;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final snapshot = data.snapshot;
    final deltas = snapshot.deltas;
    final attRate = snapshot.monthAttendance.rate;
    final arrears = data.arrears;

    final cards = <Widget>[
      _KpiCard(
        route: '/students',
        value: '${snapshot.activeStudentsCount}',
        label: l10n.home_kpi_active_students,
        delta: _DeltaLine(
          delta: kpiDelta(deltas.joinsCur, deltas.joinsPrev),
          formatAbs: (n) => l10n.home_kpi_new_students(n.round()),
          goodWhenUp: true,
        ),
      ),
      _KpiCard(
        route: '/students',
        value: attRate == null ? '—' : '${formatAmount(attRate)}%',
        label: l10n.home_kpi_attendance_rate,
        sub: attRate == null
            ? l10n.home_kpi_no_attendance
            : l10n.home_kpi_attended_of(
                '${snapshot.monthAttendance.attended}',
                '${snapshot.monthAttendance.marked}',
              ),
        valueColor: attRate == null
            ? null
            : attRate >= 80
                ? colors.okText
                : colors.warnText,
        delta: _DeltaLine(
          delta: attRate != null && deltas.attPrev.rate != null
              ? _withoutPct(kpiDelta(attRate, deltas.attPrev.rate!))
              : null,
          formatAbs: (n) => l10n.home_kpi_points(_countText(n)),
          goodWhenUp: true,
        ),
      ),
      if (data.isOwner) ...[
        _KpiCard(
          // الويب يقود لـ/money — شاشات المال في PR #383 عند QA؛
          // حتى دمجها تقود البطاقة للفواتير بدل مسار مجهول،
          // وتُضبط عند ريباز ما بعد الدمج (فجوة مسماة في الـPR).
          route: '/invoices',
          value: formatMoney(l10n, snapshot.collectedMonth ?? 0),
          label: l10n.home_kpi_collected_month,
          sub: l10n.home_kpi_today_line(
            formatMoney(l10n, snapshot.collectedToday ?? 0),
          ),
          valueColor: colors.okText,
          delta: _DeltaLine(
            delta: deltas.collectedPrev != null
                ? kpiDelta(snapshot.collectedMonth ?? 0, deltas.collectedPrev!)
                : null,
            formatAbs: (n) => formatMoney(l10n, n),
            goodWhenUp: true,
          ),
        ),
        _KpiCard(
          route: '/invoices',
          value: '${arrears.unpaidCount}',
          label: l10n.home_kpi_unpaid_invoices,
          sub: arrears.unpaidCount > 0
              ? l10n.home_kpi_unpaid_total(
                  formatMoney(l10n, arrears.arrearsTotal),
                )
              : l10n.home_kpi_no_arrears,
          valueColor: arrears.unpaidCount > 0 ? colors.warnText : null,
          delta: Text(
            arrears.unpaidCount > 0
                ? l10n.home_kpi_arrears_split(
                    '${arrears.dueThisMonthCount}',
                    formatMoney(l10n, arrears.dueThisMonthTotal),
                    '${arrears.overdueCount}',
                    formatMoney(l10n, arrears.overdueTotal),
                  )
                : l10n.home_kpi_unpaid_definition,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, color: colors.muted),
          ),
        ),
      ],
    ];

    // شبكة عمودين بارتفاع صف تلقائي كالويب (لا نسبة ثابتة —
    // سطر تقسيم المتأخرات يلتف عند 375px فيطول الصف).
    return Column(
      children: [
        for (var i = 0; i < cards.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 8),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: cards[i]),
                const SizedBox(width: 8),
                Expanded(
                  child: i + 1 < cards.length
                      ? cards[i + 1]
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  static KpiDelta _withoutPct(KpiDelta delta) =>
      KpiDelta(abs: delta.abs, pct: null, direction: delta.direction);

  static String _countText(double n) =>
      n == n.truncateToDouble() ? '${n.toInt()}' : '$n';
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.route,
    required this.value,
    required this.label,
    this.sub,
    this.delta,
    this.valueColor,
  });

  final String route;
  final String value;
  final String label;
  final String? sub;
  final Widget? delta;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return AppCard(
      padding: const EdgeInsets.all(12),
      onTap: () => context.push(route),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w700,
              height: 1.2,
              color: valueColor ?? colors.text,
            ),
          ),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: colors.muted,
            ),
          ),
          if (sub != null)
            Text(
              sub!,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: colors.muted),
            ),
          if (delta != null) ...[
            const SizedBox(height: 2),
            delta!,
          ],
        ],
      ),
    );
  }
}

/// سطر دلتا المؤشر — سطران مكدّسان (القيمة ثم مرجع المقارنة)
/// ملوّنًا باتجاه المعنى لا الاتجاه الحسابي؛ null = «لا مقارنة
/// بعد» كما الويب.
class _DeltaLine extends StatelessWidget {
  const _DeltaLine({
    required this.delta,
    required this.formatAbs,
    required this.goodWhenUp,
  });

  final KpiDelta? delta;
  final String Function(double) formatAbs;
  final bool goodWhenUp;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final delta = this.delta;
    if (delta == null) {
      return Text(
        l10n.home_kpi_no_comparison,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 11.5, color: colors.muted),
      );
    }
    final good = delta.direction != KpiDeltaDirection.flat &&
        (delta.direction == KpiDeltaDirection.up) == goodWhenUp;
    final color = delta.direction == KpiDeltaDirection.flat
        ? colors.muted
        : good
            ? colors.okText
            : colors.badText;
    final icon = switch (delta.direction) {
      KpiDeltaDirection.up => Icons.trending_up,
      KpiDeltaDirection.down => Icons.trending_down,
      KpiDeltaDirection.flat => Icons.remove,
    };
    final pctText =
        delta.pct != null && delta.direction != KpiDeltaDirection.flat
            ? ' (${delta.pct!.abs()}%)'
            : '';
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                '${formatAbs(delta.abs.abs())}$pctText',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ),
          ],
        ),
        Text(
          l10n.home_kpi_delta_vs,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11.5, color: colors.muted),
        ),
      ],
    );
  }
}

/// هدف تحصيل الشهر — يظهر فقط عند وجود فواتير صادرة للشهر
/// وللمالك فقط (الويب).
class HomeGoalCard extends StatelessWidget {
  const HomeGoalCard({required this.data, super.key});

  final HomeData data;

  @override
  Widget build(BuildContext context) {
    final pct = data.goalPct;
    if (pct == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  l10n.home_goal_title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '$pct%',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: colors.okText,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: pct / 100,
                minHeight: 8,
                backgroundColor: colors.soft,
                valueColor: AlwaysStoppedAnimation(colors.ok),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.home_goal_line(
                formatMoney(l10n, data.snapshot.collectedMonth ?? 0),
                formatMoney(l10n, data.monthIssuedTotal),
              ),
              style: TextStyle(fontSize: 13.5, color: colors.muted),
            ),
          ],
        ),
      ),
    );
  }
}
