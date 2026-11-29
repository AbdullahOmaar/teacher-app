import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/components.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/analytics/domain/models/analytics.dart';
import 'package:mister/features/analytics/ui/analytics_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شاشة التحليلات — مؤشرات شهرية للقراءة فقط.
///
/// لا أي حساب رصيد/حالة في العميل (قواعد عقد §8 الحاكمة): كل
/// الأرقام أرصدة/إحصائيات واردة من الريبو كما هي؛ و«أكبر تغيّر في
/// التحصيل» مقروء من `insights.biggestCollectionChange` لا محسوبة
/// في الواجهة. المدخول الشهري يرجعه الريبو ضمن `months` (مجموع
/// الشهر = الرصيد الوارد نفسه، لا حساب إضافي).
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
    final colors = context.appColors;
    final theme = Theme.of(context);
    final state = ref.watch(analyticsViewModelProvider(_monthStart));
    return Scaffold(
      appBar: AppBar(title: Text(l10n.shell_title_analytics)),
      body: SafeArea(
        child: state.when(
          loading: () => const LoadingState(),
          error: (e) => ErrorState(
            message: e.message,
            onRetry: () => ref
                .read(analyticsViewModelProvider(_monthStart).notifier)
                .load(),
          ),
          data: (data) => _AnalyticsContent(
            data: data,
            monthStart: _monthStart,
            monthLabel: _monthLabel(l10n, _monthStart),
            onPrevious: () => _shift(-1),
            onNext: () => _shift(1),
            l10n: l10n,
            colors: colors,
            theme: theme,
          ),
        ),
      ),
    );
  }
}

class _AnalyticsContent extends StatelessWidget {
  const _AnalyticsContent({
    required this.data,
    required this.monthStart,
    required this.monthLabel,
    required this.onPrevious,
    required this.onNext,
    required this.l10n,
    required this.colors,
    required this.theme,
  });

  final AnalyticsData data;
  final String monthStart;
  final String monthLabel;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final AppLocalizations l10n;
  final AppColors colors;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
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
        label: l10n.analytics_kpi_active_students,
        value: '${data.activeStudents}',
      ),
    ];
    final insights = _insightLines();
    final hasInsights = insights.isNotEmpty;
    final hasAnyChart = data.months.isNotEmpty;
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 32),
      children: [
        Row(
          children: [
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
          childAspectRatio: 1.55,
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
        if (hasAnyChart)
          _BarChart(
            rows: data.months
                .map(
                  (m) => _BarRowData(
                    label: _monthLabel(l10n, m.monthStart),
                    value: m.collected,
                  ),
                )
                .toList(),
          )
        else
          _EmptyChart(text: l10n.analytics_chart_no_records),
        const SizedBox(height: 24),
        PageToolBar(title: l10n.analytics_chart_attendance_title),
        Text(
          l10n.analytics_chart_attendance_hint,
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        if (hasAnyChart)
          _BarChart(
            rows: data.months
                .map(
                  (m) => _BarRowData(
                    label: _monthLabel(l10n, m.monthStart),
                    value: m.attendancePct,
                    suffix: '%',
                  ),
                )
                .toList(),
          )
        else
          _EmptyChart(text: l10n.analytics_chart_no_records),
        const SizedBox(height: 24),
        PageToolBar(title: l10n.analytics_chart_overdue_title),
        Text(
          l10n.analytics_chart_overdue_hint,
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        if (hasAnyChart)
          _BarChart(
            rows: data.months
                .map(
                  (m) => _BarRowData(
                    label: _monthLabel(l10n, m.monthStart),
                    value: m.overdue,
                  ),
                )
                .toList(),
          )
        else
          _EmptyChart(text: l10n.analytics_chart_no_records),
        const SizedBox(height: 24),
        PageToolBar(title: l10n.analytics_chart_growth_title),
        Text(
          l10n.analytics_chart_growth_hint,
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        if (hasAnyChart)
          _BarChart(
            rows: data.months
                .map(
                  (m) => _BarRowData(
                    label: _monthLabel(l10n, m.monthStart),
                    value: m.newStudents.toDouble(),
                    suffix: ' +${m.cumulativeStudents}',
                  ),
                )
                .toList(),
          )
        else
          _EmptyChart(text: l10n.analytics_chart_no_records),
        const SizedBox(height: 24),
        PageToolBar(title: l10n.analytics_insights_title),
        if (hasInsights)
          ...insights.map(
            (line) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.lightbulb_outline,
                      size: 18, color: colors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(line, style: theme.textTheme.bodyMedium),
                  ),
                ],
              ),
            ),
          )
        else
          Text(
            l10n.analytics_empty_title,
            style: theme.textTheme.bodyMedium,
          ),
      ],
    );
  }

  List<String> _insightLines() {
    final lines = <String>[];
    final insights = data.insights;
    if (insights.topOverdueGroup != null) {
      final group = insights.topOverdueGroup!;
      lines.add(
        '${l10n.analytics_insight_overdue_pre} ${group.groupName}'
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
          _monthLabel(l10n, change.fromMonth),
          '${change.pct.abs()}',
          _monthLabel(l10n, change.toMonth),
        ),
      );
    }
    if (insights.mostAbsentGroup != null) {
      final group = insights.mostAbsentGroup!;
      final student = group.mostAbsentStudent == null
          ? ''
          : l10n.analytics_insight_absence_student(
              group.mostAbsentStudent!.count,
              group.mostAbsentStudent!.name,
            );
      lines.add(
        '${l10n.analytics_insight_absence_pre} ${group.groupName} '
        '${l10n.analytics_insight_absence_post(group.count)}$student',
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
    this.suffix,
  });
  final String label;
  final double value;
  final String? suffix;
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
                          widthFactor: max <= 0
                              ? 0
                              : (row.value / max).clamp(0.0, 1.0),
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
                      formatAmount(row.value) + (row.suffix ?? ''),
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

class _EmptyChart extends StatelessWidget {
  const _EmptyChart({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(text, style: Theme.of(context).textTheme.bodySmall),
    );
  }
}
