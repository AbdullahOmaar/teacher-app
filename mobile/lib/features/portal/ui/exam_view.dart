// شاشة أداء الامتحان — عقود v2.1 §8-5 (مرآة ExamPage.tsx في الويب).
// التصحيح كله خادمي؛ العميل يعرض فقط ويجمع الإجابات. المؤقّت التنازلي
// عرضٌ من deadline_at (بلا مؤقّت عندما null)؛ التسليم التلقائي عند
// الصفر مرة واحدة. لا Supabase مباشر — الريبو هو SSOT.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/portal/domain/models/exam.dart';
import 'package:mister/features/portal/ui/portal_access_widgets.dart';
import 'package:mister/features/portal/ui/exam_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';

/// شاشة أداء الامتحان — التوكن الخام من المسار `/exam/:token`.
class ExamView extends ConsumerWidget {
  const ExamView({required this.rawToken, super.key});

  final String rawToken;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final provider = examViewModelProvider(rawToken);
    final state = ref.watch(provider);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.exams_page_shell_fallback_title),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: l10n.shell_back,
          onPressed: () => context.pop(),
        ),
      ),
      body: switch (state) {
        UiLoading<ExamData>() || UiInitial<ExamData>() => const LoadingState(),
        UiError<ExamData>(:final error) => ErrorState(
            message: localizeAppError(l10n, error),
            onRetry: () => ref.read(provider.notifier).load(),
          ),
        UiData<ExamData>(:final value) =>
          _ExamBody(data: value, provider: provider),
      },
    );
  }
}

class _ExamBody extends StatelessWidget {
  const _ExamBody({required this.data, required this.provider});

  final ExamData data;
  final NotifierFamilyProvider<ExamViewModel, UiState<ExamData>, String>
      provider;

  @override
  Widget build(BuildContext context) {
    return switch (data.step) {
      ExamStep.intro => _ExamIntro(data: data, provider: provider),
      ExamStep.answering => _ExamAnswering(data: data, provider: provider),
      ExamStep.result => _ExamResult(data: data, provider: provider),
    };
  }
}

/// مقدمة الامتحان: العنوان + الشارات + كود الطالب + زر البدء.
class _ExamIntro extends ConsumerStatefulWidget {
  const _ExamIntro({required this.data, required this.provider});

  final ExamData data;
  final NotifierFamilyProvider<ExamViewModel, UiState<ExamData>, String>
      provider;

  @override
  ConsumerState<_ExamIntro> createState() => _ExamIntroState();
}

class _ExamIntroState extends ConsumerState<_ExamIntro> {
  final _code = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(widget.provider.notifier).start(_code.text);
    } on AppError catch (e) {
      if (mounted) {
        setState(
          () => _error = localizeAppError(AppLocalizations.of(context), e),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final info = widget.data.info;
    // الامتحان غير منشور / خارج نافذته — رسائل مصممة بلا بدء.
    if (info.status != OnlineExamStatus.published) {
      return EmptyState(
        icon: Icons.lock_clock,
        title: l10n.exams_page_not_published,
      );
    }
    final now = DateTime.now();
    final startsAt =
        info.startsAt == null ? null : DateTime.tryParse(info.startsAt!);
    final endsAt = info.endsAt == null ? null : DateTime.tryParse(info.endsAt!);
    if (startsAt != null && now.isBefore(startsAt)) {
      return EmptyState(
        icon: Icons.schedule,
        title: l10n.exams_page_starts_at(
          info.startsAt!.length >= 10
              ? info.startsAt!.substring(0, 10)
              : info.startsAt!,
        ),
      );
    }
    if (endsAt != null && now.isAfter(endsAt)) {
      return EmptyState(
        icon: Icons.schedule,
        title: l10n.exams_page_window_closed,
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsetsDirectional.only(
        start: 16,
        end: 16,
        top: 16,
        bottom: 32,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  info.groupName == null
                      ? info.title
                      : l10n.exams_page_group_prefix(info.groupName!) +
                          info.title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    AppBadge(
                      label: info.durationMinutes == null
                          ? l10n.exams_page_no_time_limit
                          : l10n.exams_page_duration_chip(
                              info.durationMinutes.toString(),
                            ),
                    ),
                    AppBadge(
                      label: l10n.exams_page_attempts_chip(
                        info.maxAttempts,
                      ),
                    ),
                    AppBadge(
                      label: l10n.exams_page_questions_summary(
                        info.questionsCount,
                        formatAmount(info.totalPoints),
                      ),
                    ),
                    if (info.endsAt != null)
                      AppBadge(
                        label: l10n.exams_page_deadline_chip(
                          info.endsAt!.length >= 10
                              ? info.endsAt!.substring(0, 10)
                              : info.endsAt!,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.exams_page_intro_note,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: colors.muted,
                      ),
                ),
                const SizedBox(height: 16),
                AppTextField(
                  controller: _code,
                  label: l10n.exams_page_code_label,
                  hint: l10n.exams_page_code_placeholder,
                  onChanged: (_) => setState(() {}),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  FieldError(message: _error!),
                ],
                const SizedBox(height: 16),
                AppButton(
                  label: _busy
                      ? l10n.exams_page_starting
                      : l10n.exams_page_start_exam,
                  onPressed: _busy || _code.text.trim().isEmpty ? null : _start,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _ExamAccountCard(data: widget.data, provider: widget.provider),
        ],
      ),
    );
  }
}

/// بطاقة الدخول بحساب الطالب (0121): نفس نموذج دخول البوابة ونفس
/// جلستها — جلسة قائمة تعرض زر المتابعة وتبديل الحساب، وبلا جلسة
/// نموذج الدخول (ومنتقي السنتر عند تعدد المطابقات 0099).
class _ExamAccountCard extends ConsumerStatefulWidget {
  const _ExamAccountCard({required this.data, required this.provider});

  final ExamData data;
  final NotifierFamilyProvider<ExamViewModel, UiState<ExamData>, String>
      provider;

  @override
  ConsumerState<_ExamAccountCard> createState() => _ExamAccountCardState();
}

class _ExamAccountCardState extends ConsumerState<_ExamAccountCard> {
  String? _error;
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on AppError catch (e) {
      if (mounted) {
        setState(
          () => _error = localizeAppError(AppLocalizations.of(context), e),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final notifier = ref.read(widget.provider.notifier);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.login, size: 19, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.exams_page_account_title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            l10n.exams_page_account_hint,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: colors.muted,
                ),
          ),
          const SizedBox(height: 16),
          if (widget.data.choices.isNotEmpty)
            PortalCentrePicker(
              choices: widget.data.choices,
              onChoose: notifier.chooseCentre,
              onBack: notifier.backFromCentrePicker,
            )
          else if (widget.data.sessionStudentName != null) ...[
            AppButton(
              label: _busy
                  ? l10n.exams_page_starting
                  : l10n.exams_page_account_continue(
                      widget.data.sessionStudentName!,
                    ),
              onPressed: _busy ? null : () => _run(notifier.startWithAccount),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: _busy ? null : () => _run(notifier.switchAccount),
                child: Text(l10n.exams_page_account_switch),
              ),
            ),
          ] else
            PortalLoginFormFields(
              usernameLabel: l10n.portal_login_username_code,
              usernamePlaceholder: l10n.portal_login_username_code_placeholder,
              onSubmit: notifier.loginWithAccount,
            ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            FieldError(message: _error!),
          ],
        ],
      ),
    );
  }
}

/// أداء الامتحان: المؤقّت + التقدم + الأسئلة + التسليم (بتأكيد).
class _ExamAnswering extends ConsumerStatefulWidget {
  const _ExamAnswering({required this.data, required this.provider});

  final ExamData data;
  final NotifierFamilyProvider<ExamViewModel, UiState<ExamData>, String>
      provider;

  @override
  ConsumerState<_ExamAnswering> createState() => _ExamAnsweringState();
}

class _ExamAnsweringState extends ConsumerState<_ExamAnswering> {
  Timer? _timer;
  Duration? _remaining;
  bool _autoSubmitted = false;
  bool _autoSubmitFailed = false;
  bool _submitting = false;
  String? _error;

  ExamStartResult? get _start => widget.data.startResult;

  @override
  void initState() {
    super.initState();
    _remaining = _computeRemaining();
    _timer = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => _tick(),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Duration? _computeRemaining() {
    final deadline = _start?.deadlineAt;
    if (deadline == null) return null;
    final end = DateTime.tryParse(deadline);
    if (end == null) return null;
    return end.difference(DateTime.now());
  }

  void _tick() {
    if (!mounted) return;
    final left = _computeRemaining();
    setState(() => _remaining = left);
    if (left != null && left <= Duration.zero) _autoSubmit();
  }

  Future<void> _autoSubmit() async {
    if (_autoSubmitted) return;
    _autoSubmitted = true;
    _timer?.cancel();
    try {
      await ref.read(widget.provider.notifier).submit();
    } on AppError {
      if (mounted) setState(() => _autoSubmitFailed = true);
    }
  }

  Future<void> _confirmAndSubmit() async {
    final l10n = AppLocalizations.of(context);
    final total = widget.data.totalQuestions;
    final unanswered = total - widget.data.answeredCount;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          unanswered > 0
              ? l10n.exams_page_confirm_unanswered(unanswered)
              : l10n.exams_page_confirm_submit,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.grades_cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.exams_page_submit_exam),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await ref.read(widget.provider.notifier).submit();
    } on AppError catch (e) {
      if (mounted) {
        setState(
          () => _error = localizeAppError(AppLocalizations.of(context), e),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  /// المتبقي بصيغة MM:SS (أرقام لاتينية) — null = بلا مؤقّت.
  String? _timerText() {
    final left = _remaining;
    if (left == null) return null;
    final seconds = left.inSeconds.clamp(0, 359999);
    final minutes = seconds ~/ 60;
    final secs = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final start = _start;
    if (start == null) return const LoadingState();
    final total = widget.data.totalQuestions;
    final timerText = _timerText();
    final urgent = _remaining != null && _remaining!.inSeconds <= 60;
    return SingleChildScrollView(
      padding: const EdgeInsetsDirectional.only(
        start: 16,
        end: 16,
        top: 16,
        bottom: 32,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.exams_page_attempt_header(
                          start.studentName,
                          start.attemptNo.toString(),
                        ),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    AppBadge(
                      label: timerText ?? l10n.exams_page_no_timer,
                      tone: urgent ? AppBadgeTone.bad : AppBadgeTone.neutral,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.exams_page_answered_progress(
                    widget.data.answeredCount.toString(),
                    total.toString(),
                  ),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: colors.muted,
                      ),
                ),
                if (start.resumed) ...[
                  const SizedBox(height: 8),
                  Text(
                    l10n.exams_page_resumed_note,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: colors.warnText,
                        ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < start.presentation.length; i++) ...[
            _QuestionCard(
              index: i,
              question: start.presentation[i],
              chosen: widget.data.answers[start.presentation[i].id],
              onChoose: (option) => ref
                  .read(widget.provider.notifier)
                  .setAnswer(start.presentation[i].id, option),
            ),
            const SizedBox(height: 12),
          ],
          if (_autoSubmitFailed)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                l10n.exams_page_auto_submit_failed,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colors.badText,
                    ),
              ),
            ),
          if (_error != null) ...[
            FieldError(message: _error!),
            const SizedBox(height: 8),
          ],
          AppButton(
            label: _submitting
                ? l10n.exams_page_submitting
                : l10n.exams_page_submit_exam,
            onPressed: _submitting ? null : _confirmAndSubmit,
          ),
          const SizedBox(height: 8),
          Text(
            l10n.exams_page_submit_footer,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colors.muted,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.exams_page_footer_note,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colors.muted,
                ),
          ),
        ],
      ),
    );
  }
}

/// بطاقة سؤال واحد: نص السؤال + النقاط + الاختيارات (نقرة تختار).
class _QuestionCard extends StatelessWidget {
  const _QuestionCard({
    required this.index,
    required this.question,
    required this.chosen,
    required this.onChoose,
  });

  final int index;
  final ExamPresentationQuestion question;
  final String? chosen;
  final ValueChanged<String> onChoose;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.exams_page_question_line(
              (index + 1).toString(),
              question.text,
            ),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 2),
          Text(
            l10n.exams_page_question_points(
              formatAmount(question.points),
            ),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colors.muted,
                ),
          ),
          const SizedBox(height: 8),
          for (final option in question.options)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => onChoose(option),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 12,
                    ),
                    decoration: BoxDecoration(
                      color: chosen == option ? colors.soft : null,
                      border: Border.all(
                        color:
                            chosen == option ? colors.primary : colors.border,
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            option,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                        if (chosen == option)
                          Icon(
                            Icons.check_circle,
                            size: 20,
                            color: colors.primary,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// نتيجة التسليم: الدرجة + النسبة + المراجعة (إن سُمح بها) + إعادة المحاولة.
class _ExamResult extends ConsumerWidget {
  const _ExamResult({required this.data, required this.provider});

  final ExamData data;
  final NotifierFamilyProvider<ExamViewModel, UiState<ExamData>, String>
      provider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final result = data.submitResult;
    if (result == null) return const LoadingState();
    final pct = result.pct?.round();
    final review = result.review;
    return SingleChildScrollView(
      padding: const EdgeInsetsDirectional.only(
        start: 16,
        end: 16,
        top: 16,
        bottom: 32,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.exams_page_result_done +
                      (result.alreadySubmitted
                          ? l10n.exams_page_result_already_suffix
                          : ''),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                if (result.passed == true) ...[
                  const SizedBox(height: 4),
                  Text(
                    l10n.exams_page_result_passed,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: colors.okText,
                        ),
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        result.score == null || result.maxScore == null
                            ? ''
                            : l10n.student_portal_page_score_of(
                                formatAmount(result.maxScore!),
                                formatAmount(result.score!),
                              ),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    if (pct != null)
                      AppBadge(
                        label: '$pct%',
                        tone: pct >= 50 ? AppBadgeTone.ok : AppBadgeTone.bad,
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.exams_page_result_attempt_line(
                    data.startResult?.studentName ?? '',
                    result.attemptNo.toString(),
                  ),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: colors.muted,
                      ),
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.exams_page_result_recorded_note,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.muted,
                      ),
                ),
              ],
            ),
          ),
          if (data.info.allowReview && review != null && review.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              l10n.exams_page_review_title,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < review.length; i++)
                    Container(
                      padding: const EdgeInsetsDirectional.only(
                        start: 14,
                        end: 14,
                        top: 10,
                        bottom: 10,
                      ),
                      decoration: BoxDecoration(
                        border: i == review.length - 1
                            ? null
                            : Border(
                                bottom: BorderSide(color: colors.border),
                              ),
                      ),
                      child: _ReviewRow(
                        item: review[i],
                        questionText: _questionText(data, review[i]),
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (result.attemptsLeft > 0) ...[
            const SizedBox(height: 16),
            AppButton(
              variant: AppButtonVariant.soft,
              label: l10n.exams_page_retry_attempt(
                result.attemptsLeft.toString(),
                data.info.maxAttempts.toString(),
              ),
              onPressed: () => ref.read(provider.notifier).retry(),
            ),
          ],
        ],
      ),
    );
  }

  String _questionText(ExamData data, ExamReviewItem item) {
    final start = data.startResult;
    if (start == null) return '';
    for (final q in start.presentation) {
      if (q.id == item.questionId) return q.text;
    }
    return '';
  }
}

/// صف مراجعة واحد: نص السؤال + إجابتك + الصحيحة + شارة صح/غلط.
class _ReviewRow extends StatelessWidget {
  const _ReviewRow({required this.item, required this.questionText});

  final ExamReviewItem item;
  final String questionText;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                questionText,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            AppBadge(
              label: item.isCorrect
                  ? l10n.grades_tf_option_true
                  : l10n.grades_tf_option_false,
              tone: item.isCorrect ? AppBadgeTone.ok : AppBadgeTone.bad,
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          l10n.exams_page_your_answer(
            item.chosen ?? l10n.exams_page_no_answer,
          ),
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colors.muted,
              ),
        ),
        if (item.correctAnswer != null)
          Text(
            l10n.exams_page_correct_answer(item.correctAnswer!),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colors.okText,
                ),
          ),
      ],
    );
  }
}
