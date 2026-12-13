import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/list_row.dart';
import 'package:mister/core/widgets/mascot_image.dart';
import 'package:mister/core/widgets/page_tool_bar.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/home/data/home_repository.dart';
import 'package:mister/features/home/domain/home_calc.dart';
import 'package:mister/features/home/ui/at_risk_card.dart';
import 'package:mister/features/home/ui/home_kpi_cards.dart';
import 'package:mister/features/home/ui/home_today_sessions.dart';
import 'package:mister/features/home/ui/home_view_model.dart';
import 'package:mister/features/home/ui/pending_proofs_card.dart';
import 'package:mister/features/schedule/domain/models/session.dart';
import 'package:mister/l10n/app_localizations.dart';

/// الرئيسية — مرآة `HomePage` في الويب عند 375px: ترحيب دُفّي
/// اليومي، إجراءات سريعة، «ابدأ هنا»، هيرو الحصة القادمة، بطاقتا
/// الإجراء المطلوب، KPIs بدلتاتها، هدف التحصيل، حصص اليوم —
/// ثم قسما روابط التدريس والمالية (بديل «المزيد» المقصود).
class HomeView extends ConsumerWidget {
  const HomeView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(homeViewModelProvider);
    final vm = ref.read(homeViewModelProvider.notifier);
    return switch (state) {
      UiLoading<HomeData>() || UiInitial<HomeData>() => const LoadingState(),
      UiError<HomeData>(:final error) => error.kind == AppErrorKind.noTeacher
          ? const Center(child: NoTeacherProfile())
          : Center(
              child: ErrorState(
                message: localizeAppError(AppLocalizations.of(context), error),
                onRetry: vm.load,
              ),
            ),
      UiData<HomeData>(:final value) => RefreshIndicator(
          onRefresh: vm.load,
          child: _HomeBody(data: value, vm: vm),
        ),
    };
  }
}

class _HomeBody extends StatelessWidget {
  const _HomeBody({required this.data, required this.vm});

  final HomeData data;
  final HomeViewModel vm;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 24),
      children: [
        if (data.showWelcome) ...[
          _WelcomeCard(data: data, onHide: vm.dismissWelcome),
            const SizedBox(height: 12),
          ],
        _QuickActions(isOwner: data.isOwner),
        const SizedBox(height: 12),
        if (data.showStartHere) ...[
          _StartHereCard(data: data, onHide: vm.dismissStartHere),
          const SizedBox(height: 12),
        ],
        _HeroCard(data: data),
        const SizedBox(height: 12),
        // بطاقتا الإجراء المطلوب تبدآن بالتوازي مع الأساسي في
        // الويب — هنا مزوّداهما المستقلان بنفس الدلالة.
        const AtRiskCard(),
        const PendingProofsCard(),
        const SizedBox(height: 4),
        HomeKpiGrid(data: data),
        HomeGoalCard(data: data),
        const SizedBox(height: 16),
        HomeTodaySessions(data: data, onRetryProgress: vm.retryProgress),
        const SizedBox(height: 8),
        // مداخل التدريس الموسّع — لا تبويب خامس (قاعدة المالك:
        // لا صفحة «المزيد»).
        PageToolBar(title: l10n.shell_title_teaching),
        const SizedBox(height: 8),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              AppListRow(
                leading: const Icon(Icons.fact_check_outlined),
                title: l10n.attendance_title,
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () => context.push('/attendance'),
              ),
              AppListRow(
                leading: const Icon(Icons.assignment_turned_in_outlined),
                title: l10n.shell_title_homework,
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () => context.push('/homework'),
              ),
              AppListRow(
                leading: const Icon(Icons.grading_outlined),
                title: l10n.shell_title_grades,
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () => context.push('/grades'),
              ),
              AppListRow(
                leading: const Icon(Icons.menu_book_outlined),
                title: l10n.settings_more_quran,
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () => context.push('/quran'),
              ),
              AppListRow(
                leading: const Icon(Icons.warning_amber_outlined),
                title: l10n.shell_title_atrisk,
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () => context.push('/at-risk'),
              ),
              AppListRow(
                leading: const Icon(Icons.history),
                title: l10n.shell_title_activity,
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () => context.push('/activity'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        PageToolBar(title: l10n.home_finance_title),
        const SizedBox(height: 8),
        AppCard(
          padding: EdgeInsets.zero,
          child: AppListRow(
            leading: const Icon(Icons.receipt_long_outlined),
            title: l10n.shell_title_invoices,
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () => context.push('/invoices'),
          ),
        ),
      ],
    );
  }
}

/// ترحيب دُفّي اليومي — أول دخول كل يوم فقط، وزر الإخفاء يطويه
/// لبقية اليوم (MASCOT-PLAN §٦ في الويب).
class _WelcomeCard extends StatelessWidget {
  const _WelcomeCard({required this.data, required this.onHide});

  final HomeData data;
  final VoidCallback onHide;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final greeting = data.now.hour < 12
        ? l10n.home_welcome_morning
        : l10n.home_welcome_evening;
    final name = data.teacherName.isEmpty
        ? l10n.home_welcome_teacher_fallback
        : data.teacherName;
    return AppCard(
      child: Row(
        children: [
          const MascotImage(pose: MascotPose.welcome, size: 58),
          const SizedBox(width: 12),
          Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
                  greeting,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
          ),
                ),
                const SizedBox(height: 2),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: name,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: colors.text,
                        ),
                      ),
                      TextSpan(text: ' — ${l10n.home_welcome_subtitle}'),
                    ],
                  ),
                  style: TextStyle(fontSize: 13, color: colors.muted),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onHide,
            tooltip: l10n.home_welcome_hide,
            icon: const Icon(Icons.close, size: 18),
            color: colors.muted,
          ),
        ],
      ),
    );
  }
}

/// شبكة الإجراءات السريعة الأربعة — تختلف بين المالك والمساعد
/// كما الويب. إجراء الحضور يقود للجدول حتى دمج منتقي الحضور
/// (#378 عند QA) ثم يُضبط لـ/attendance (فجوة مسماة في الـPR).
class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.isOwner});

  final bool isOwner;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final actions = <({String route, IconData icon, String label})>[
      (route: '/students', icon: Icons.add, label: l10n.home_quick_new_student),
      (
        route: '/groups',
        icon: Icons.groups_outlined,
        label: l10n.home_quick_groups
      ),
      (
        route: '/schedule',
        icon: Icons.fact_check_outlined,
        label: l10n.home_quick_attendance,
      ),
      if (isOwner)
        (
          route: '/invoices',
          icon: Icons.receipt_long_outlined,
          label: l10n.home_quick_invoices,
        )
      else
        (
          route: '/schedule',
          icon: Icons.calendar_month_outlined,
          label: l10n.home_quick_schedule,
        ),
    ];
    return Row(
      children: [
        for (var i = 0; i < actions.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Material(
              color: colors.card,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                onTap: () => context.push(actions[i].route),
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: colors.border),
                  ),
                  child: Column(
                    children: [
                      Icon(actions[i].icon, size: 22, color: colors.primary),
          const SizedBox(height: 4),
          Text(
                        actions[i].label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
          ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// بطاقة «ابدأ هنا» — خطوات مرتبة تُعلَّم من البيانات الفعلية،
/// دُفّي الشارح يرافقها عند ظهور الماسكوت، وإخفاء نهائي.
class _StartHereCard extends StatelessWidget {
  const _StartHereCard({required this.data, required this.onHide});

  final HomeData data;
  final VoidCallback onHide;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final labels = {
      1: l10n.home_start_here_step1,
      2: l10n.home_start_here_step2,
      3: l10n.home_start_here_step3,
      4: l10n.home_start_here_step4,
    };
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
            Row(
              children: [
              if (data.showMascot) ...[
                const MascotImage(pose: MascotPose.explaining, size: 44),
                const SizedBox(width: 8),
              ],
              Icon(Icons.checklist_outlined, size: 20, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.home_start_here_title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                onPressed: onHide,
                tooltip: l10n.home_start_here_hide,
                icon: const Icon(Icons.close, size: 18),
                color: colors.muted,
              ),
            ],
          ),
          for (final step in data.startSteps)
            InkWell(
              // خطوة الحضور للجدول حتى دمج المنتقي (#378).
              onTap: () => context
                  .push(step.route == '/attendance' ? '/schedule' : step.route),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: colors.border.withValues(alpha: 0.6),
                    ),
                  ),
                ),
                child: Row(
                  children: [
                Icon(
                      step.done
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                  size: 20,
                      color: step.done ? colors.okText : colors.muted,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                        '${step.step}. ${labels[step.step]}',
                    style: TextStyle(
                          fontWeight:
                              step.done ? FontWeight.w400 : FontWeight.w600,
                      color: step.done ? colors.muted : colors.text,
                          decoration:
                              step.done ? TextDecoration.lineThrough : null,
                    ),
                  ),
                ),
              ],
            ),
              ),
            ),
            const SizedBox(height: 8),
          Text(
            l10n.home_start_here_note,
            style: TextStyle(fontSize: 12, color: colors.muted),
          ),
        ],
      ),
    );
  }
}

/// هيرو الحصة القادمة بتدرّج نيلي — أو حالة انتهاء اليوم/لا حصص
/// كما الويب.
class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.data});

  final HomeData data;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final hero = data.hero;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          colors: [colors.primary, colors.primaryDark],
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          ),
        boxShadow: colors.raisedShadow,
      ),
      child: hero == null ? _emptyHero(context) : _nextSession(context, hero),
    );
  }

  Widget _emptyHero(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final hasToday = data.todaySessions.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.home_hero_next_session,
          style: TextStyle(
            fontSize: 13.5,
            color: colors.onPrimary.withValues(alpha: 0.85),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          hasToday ? l10n.home_hero_thanks_today : l10n.home_hero_enjoy_day,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: colors.onPrimary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          data.snapshot.sessions.isEmpty
              ? l10n.home_hero_no_sessions_yet
              : l10n.home_hero_done_for_today,
          style: TextStyle(
            fontSize: 13.5,
            color: colors.onPrimary.withValues(alpha: 0.85),
          ),
        ),
      ],
    );
  }

  Widget _nextSession(BuildContext context, HomeSession hero) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final session = hero.session;
    final isToday = homeDateStr(session.sessionDate) == data.todayStr;
    final total = data.snapshot.progress?.activeCountsByGroup[session.groupId];
    final meta = [
      if (isToday) _relativeText(l10n, session),
      l10n.home_hero_at_time(formatTimeOfDay(session.startTime)),
      l10n.home_hero_minutes('${session.durationMinutes}'),
      if (hero.groupRoom != null && hero.groupRoom!.isNotEmpty) hero.groupRoom!,
      if (total != null) l10n.home_hero_students(total),
    ].join(' • ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${l10n.home_hero_next_session} • '
          '${isToday ? l10n.home_hero_today : l10n.home_hero_tomorrow}',
          style: TextStyle(
            fontSize: 13.5,
            color: colors.onPrimary.withValues(alpha: 0.85),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          hero.groupName,
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w700,
            color: colors.onPrimary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          meta,
          style: TextStyle(
            fontSize: 13.5,
            color: colors.onPrimary.withValues(alpha: 0.9),
          ),
        ),
        const SizedBox(height: 12),
        Material(
          color: colors.card,
          borderRadius: BorderRadius.circular(999),
          child: InkWell(
            onTap: () => context.push('/attendance/${session.id}'),
            borderRadius: BorderRadius.circular(999),
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.center,
              child: Text(
                l10n.home_hero_record_attendance,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: colors.primary,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  String _relativeText(AppLocalizations l10n, Session session) {
    final label = relativeSessionLabel(
      sessionDate: session.sessionDate,
      startTime: session.startTime,
      durationMinutes: session.durationMinutes,
      now: data.now,
    );
    return switch (label) {
      RelAfter(:final duration) =>
        l10n.home_api_after(_durationText(l10n, duration)),
      RelStartedAgo(:final duration) =>
        l10n.home_api_started_ago(_durationText(l10n, duration)),
      RelFinished() => l10n.home_api_finished,
    };
  }

  String _durationText(AppLocalizations l10n, DurationLabel label) {
    return switch (label) {
      DurationMinutes(:final mins) => l10n.home_api_minutes('$mins'),
      DurationHours(:final hours, :final minutes) => minutes == 0
          ? _hoursText(l10n, hours)
          : l10n.home_api_hours_and_minutes(
              _hoursText(l10n, hours),
              '$minutes',
            ),
    };
  }

  String _hoursText(AppLocalizations l10n, int hours) => switch (hours) {
        1 => l10n.home_api_hour_one,
        2 => l10n.home_api_hour_two,
        _ => l10n.home_api_hours('$hours'),
      };
}
