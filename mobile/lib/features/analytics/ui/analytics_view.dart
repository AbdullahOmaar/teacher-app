import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/page_tool_bar.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/analytics/domain/models/analytics.dart';
import 'package:mister/features/analytics/ui/analytics_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شاشة التحليلات — مؤشرات شهرية للقراءة فقط.
///
/// لا أي حساب رصيد/حالة في العميل (قواعد عقد §8 الحاكمة): كل
/// الأرقام أرصدة/إحصائيات واردة من الريبو كما هي؛ و«أكبر تغيّر في
/// التحصيل» مقروء من `insights.biggestCollectionChange` لا محسوبة
/// في الواجهة.
class AnalyticsView extends ConsumerStatefulWidget {
  const AnalyticsView({this.initialMonthStart, super.key});

  /// 'YYYY-MM-01' — يثبّت الشهر في الاختبارات الذهبية؛
  /// الافتراضي الشهر الحالي.
  final String? initialMonthStart;

  @override
  ConsumerState<AnalyticsView> createState() => _AnalyticsViewState();
}

class _AnalyticsViewState extends ConsumerState<AnalyticsView> {
  late String _monthStart;

  @override
  void initState() {
    super.initState();
    _monthStart = widget.initialMonthStart ?? _currentMonthStart();
  }

  static String _currentMonthStart() {
    final now = DateTime.now();
    return '${now.year}-'
        '${now.month.toString().padLeft(2, '0')}-01';
  }

  static String _shiftMonth(String monthStart, int delta) {
    final parts = monthStart.split('-');
    final year = int.parse(parts[0]);
    final month = int.parse(parts[1]);
    final shifted = DateTime(year, month + delta);
    return '${shifted.year}-'
        '${shifted.month.toString().padLeft(2, '0')}-01';
  }

  String _monthLabel(AppLocalizations l10n, String monthStart) {
    final parts = monthStart.split('-');
    final year = parts[0];
    final month = int.parse(parts[1]);
    final names = <String>[
      l10n.format_month_january,
      l10n.format_month_february,
      l10n.format_month_march,
      l10n.format_month_april,
      l10n.format_month_may,
      l10n.format_month_june,
      l10n.format_month_july,
      l10n.format_month_august,
      l10n.format_month_september,
      l10n.format_month_october,
      l10n.format_month_november,
      l10n.format_month_december,
    ];
    return '${names[month - 1]} $year';
  }

  void _shift(int delta) {
    setState(() => _monthStart = _shiftMonth(_monthStart, delta));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(analyticsViewModelProvider(_monthStart));
    final vm = ref.read(analyticsViewModelProvider(_monthStart).notifier);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.shell_title_analytics)),
      body: SafeArea(
        child: switch (state) {
          UiLoading<AnalyticsData>() ||
          UiInitial<AnalyticsData>() =>
            const LoadingState(),
          UiError<AnalyticsData>(:final error) => Center(
              child: ErrorState(
                message: localizeAppError(l10n, error),
                onRetry: vm.load,
              ),
            ),
          UiData<AnalyticsData>(:final value) => _AnalyticsContent(
              data: value,
              monthLabel: _monthLabel(l10n, _monthStart),
              onPrevious: () => _shift(-1),
              onNext: () => _shift(1),
              monthLabelFor: (month) => _monthLabel(l10n, month),
            ),
        },
      ),
    );
  }
}

class _AnalyticsContent extends StatelessWidget {
  const _AnalyticsContent({
    required this.data,
    required this.monthLabel,
    required this.onPrevious,
    required this.onNext,
    required this.monthLabelFor,
  });

  final AnalyticsData data;
  final String monthLabel;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final String Function(String month) monthLabelFor;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final theme = Theme.of(context);
    final range = data.months.length;
    final kpis = <_Kpi>[
      _Kpi(
        label: l10n.analytics_kpi_collected_range('$range'),
        value: formatAmount(data.totalCollected),
      ),
      _Kpi(
        label: l10n.analytics_kpi_avg_attendance,
        value: data.avgAttendance == null
            ? '—'
            : '${data.avgAttendance!.round()}%',
      ),
      _Kpi(
        label: l10n.analytics_kpi_current_overdue,
        value: formatAmount(data.currentOverdue),
      ),
      _Kpi(
        label: l10n.analytics_kpi_active_now,
        value: '${data.activeStudents}',
      ),
    ];
    final insights = _insightLines(l10n);
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 32),
      children: [
        Row(
          children: [
            // في RTL: السهم الأيمن = الشهر السابق، والأيسر = التالي.
            IconButton(
              icon: const Icon(Icons.chevron_right),
              onPressed: onPrevious,
            ),
            Expanded(
              child: Text(
                monthLabel,
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
            ),
            IconButton(
              icon: const Icon(Icons.chevron_left),
              onPressed: onNext,
            ),
          ],
        ),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          // ارتفاع ثابت (لا نسبة) — تسميات المؤشرات تصل لـ3 أسطر
          // ('المتأخرات الحالية (كل الشهور)')؛ و160 تترك هامشًا
          // لخط الاختبار البديل الأعرض من Plex.
          mainAxisExtent: 160,
          children: kpis
              .map(
                (kpi) => AppCard(
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        kpi.value,
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        kpi.label,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 24),
        PageToolBar(title: l10n.analytics_chart_collected_title),
        Text(
          l10n.analytics_chart_collected_hint,
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        _chartOrEmpty(
          context,
          l10n,
          rows: data.months
              .map(
                (m) => _BarRowData(
                  label: monthLabelFor(m.month),
                  value: m.collected,
                  valueText: formatAmount(m.collected),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 24),
        PageToolBar(title: l10n.analytics_chart_attendance_title),
        Text(
          l10n.analytics_chart_attendance_hint,
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        _chartOrEmpty(
          context,
          l10n,
          rows: data.months
              .map(
                (m) => _BarRowData(
                  label: monthLabelFor(m.month),
                  value: m.attendanceRate ?? 0,
                  valueText: m.attendanceRate == null
                      ? '—'
                      : '${m.attendanceRate!.round()}%',
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 24),
        PageToolBar(title: l10n.analytics_chart_overdue_title),
        Text(
          l10n.analytics_chart_overdue_hint,
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        _chartOrEmpty(
          context,
          l10n,
          rows: data.months
              .map(
                (m) => _BarRowData(
                  label: monthLabelFor(m.month),
                  value: m.overdue,
                  valueText: formatAmount(m.overdue),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 24),
        PageToolBar(title: l10n.analytics_chart_growth_title),
        Text(
          l10n.analytics_chart_growth_hint,
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        _chartOrEmpty(
          context,
          l10n,
          rows: data.months
              .map(
                (m) => _BarRowData(
                  label: monthLabelFor(m.month),
                  value: m.newStudents.toDouble(),
                  valueText: '${m.newStudents} (+${m.cumulativeStudents})',
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 24),
        PageToolBar(title: l10n.analytics_insights_title),
        if (insights.isNotEmpty)
          ...insights.map(
            (line) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.lightbulb_outline,
                    size: 18,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(line, style: theme.textTheme.bodyMedium),
                  ),
                ],
              ),
            ),
          )
        else if (!data.hasAnyData) ...[
          Text(
            l10n.analytics_empty_title,
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 4),
          Text(
            l10n.analytics_empty_hint,
            style: theme.textTheme.bodySmall,
          ),
        ],
      ],
    );
  }

  Widget _chartOrEmpty(
    BuildContext context,
    AppLocalizations l10n, {
    required List<_BarRowData> rows,
  }) {
    if (rows.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          l10n.analytics_chart_no_records,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      );
    }
    return _BarChart(rows: rows);
  }

  List<String> _insightLines(AppLocalizations l10n) {
    final lines = <String>[];
    final insights = data.insights;
    if (insights.topOverdueGroup != null) {
      final group = insights.topOverdueGroup!;
      lines.add(
        '${l10n.analytics_insight_overdue_pre} ${group.name}'
        '${l10n.analytics_insight_overdue_post(formatAmount(group.amount))}',
      );
    }
    if (insights.biggestCollectionChange != null) {
      final change = insights.biggestCollectionChange!;
      lines.add(
        l10n.analytics_insight_change(
          formatAmount(change.delta.abs()),
          change.pct >= 0
              ? l10n.analytics_change_up
              : l10n.analytics_change_down,
          monthLabelFor(change.fromMonth),
          '${change.pct.abs()}',
          monthLabelFor(change.toMonth),
        ),
      );
    }
    if (insights.mostAbsentGroup != null) {
      final group = insights.mostAbsentGroup!;
      final student = insights.mostAbsentStudent == null
          ? ''
          : l10n.analytics_insight_absence_student(
              insights.mostAbsentStudent!.absences,
              insights.mostAbsentStudent!.name,
            );
      lines.add(
        '${l10n.analytics_insight_absence_pre} ${group.name} '
        '${l10n.analytics_insight_absence_post(group.absences)}$student',
      );
    }
    return lines;
  }
}

class _Kpi {
  const _Kpi({required this.label, required this.value});
  final String label;
  final String value;
}

class _BarRowData {
  const _BarRowData({
    required this.label,
    required this.value,
    required this.valueText,
  });
  final String label;
  final double value;
  final String valueText;
}

class _BarChart extends StatelessWidget {
  const _BarChart({required this.rows});
  final List<_BarRowData> rows;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final theme = Theme.of(context);
    final max = rows.fold<double>(0, (m, r) => r.value > m ? r.value : m);
    return AppCard(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 12),
      child: Column(
        children: rows
            .map(
              (row) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    SizedBox(
                      width: 92,
                      child: Text(
                        row.label,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: FractionallySizedBox(
                          widthFactor:
                              max <= 0 ? 0 : (row.value / max).clamp(0.0, 1.0),
                          child: Container(
                            height: 12,
                            decoration: BoxDecoration(
                              color: colors.primary,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      row.valueText,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
  }
}
