// شاشة وضع البوابات — عقود v2.1 §8-5 (مرآة PortalPage.tsx /
// StudentPortalPage.tsx في الويب). آلة الحالات في PortalModeViewModel؛
// الـView رفيع: يعرض الخطوة الحالية فقط. لا Supabase مباشر.
// Push/FCM خارج النطاق (متوقف بقرار المالك) — بلا واجهة اشتراك.
// اختيار لقطة إثبات الدفع عبر ProofImagePicker (image_picker خلف
// واجهة ضيقة) — مرآة نموذج الويب: معاينة + إرسال + بانر نجاح.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/widgets/app_chip.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/app_toast.dart';
import 'package:mister/core/widgets/field_error.dart';
import 'package:mister/core/widgets/list_row.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/finance/domain/models/payment.dart';
import 'package:mister/features/finance/domain/models/payment_proof.dart';
import 'package:mister/features/portal/data/proof_image_picker.dart';
import 'package:mister/features/portal/domain/models/portal.dart';
import 'package:mister/features/portal/domain/portal_calendar.dart';
import 'package:mister/features/portal/ui/portal_mode_view_model.dart';
import 'package:mister/features/portal/ui/teacher_rating_card.dart';
import 'package:mister/features/profile/ui/published_course_card.dart';
import 'package:mister/l10n/app_localizations.dart';

/// خطأ مؤقت قابل لإعادة المحاولة (مجهول/شبكة/مهلة) — مرآة
/// retryable في portalErrorInfo بالويب.
bool _isTemporary(AppError error) =>
    error.kind == AppErrorKind.unknown ||
    error.kind == AppErrorKind.network ||
    error.kind == AppErrorKind.timeout;

/// شاشة وضع البوابة — الدور + معرّف الطالب + التوكن الخام من المسار.
class PortalModeView extends ConsumerWidget {
  const PortalModeView({
    required this.role,
    this.studentId,
    this.rawToken,
    super.key,
  });

  final PortalAccountRole role;
  final String? studentId;
  final String? rawToken;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final provider = portalModeViewModelProvider(
      (role: role, studentId: studentId, rawToken: rawToken),
    );
    final state = ref.watch(provider);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          role == PortalAccountRole.guardian
              ? l10n.shell_title_portal
              : l10n.student_portal_page_title,
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: l10n.shell_back,
          onPressed: () => context.pop(),
        ),
      ),
      body: switch (state) {
        UiLoading<PortalModeData>() ||
        UiInitial<PortalModeData>() =>
          const LoadingState(),
        UiError<PortalModeData>(:final error) => ErrorState(
            // D147: الخطأ المجهول (شبكة/مؤقت) عنوانه «حصلت مشكلة
            // مؤقتة» والرابط سليم — إعادة محاولة، لا ادعاء موت الرابط.
            title: _isTemporary(error)
                ? l10n.portal_api_error_temporary_title
                : null,
            message: _isTemporary(error)
                ? l10n.portal_api_error_temporary_hint
                : localizeAppError(l10n, error),
            onRetry: () => ref.read(provider.notifier).load(),
          ),
        UiData<PortalModeData>(:final value) =>
          _PortalModeBody(data: value, provider: provider),
      },
    );
  }
}

class _PortalModeBody extends ConsumerWidget {
  const _PortalModeBody({required this.data, required this.provider});

  final PortalModeData data;
  final NotifierFamilyProvider<PortalModeViewModel, UiState<PortalModeData>, PortalModeArgs>
      provider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return switch (data.step) {
      PortalModeStep.login => SingleChildScrollView(
          padding: const EdgeInsetsDirectional.only(
            start: 16,
            end: 16,
            top: 16,
            bottom: 32,
          ),
          child: _LoginCard(data: data, provider: provider),
        ),
      PortalModeStep.picker => _StudentPicker(data: data, provider: provider),
      PortalModeStep.message => _PortalMessage(data: data, provider: provider),
      PortalModeStep.overview =>
        _OverviewScroll(data: data, provider: provider),
    };
  }
}

/// بطاقة الدخول بحساب (اسم دخول + كلمة سر) — مرآة PortalLoginForm.
class _LoginCard extends ConsumerStatefulWidget {
  const _LoginCard({required this.data, required this.provider});

  final PortalModeData data;
  final NotifierFamilyProvider<PortalModeViewModel, UiState<PortalModeData>, PortalModeArgs>
      provider;

  @override
  ConsumerState<_LoginCard> createState() => _LoginCardState();
}

class _LoginCardState extends ConsumerState<_LoginCard> {
  final _username = TextEditingController();
  final _password = TextEditingController();
  String? _error;
  bool _busy = false;
  List<PortalLoginChoice> _choices = const [];
  String? _choosingId;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final choices = await ref.read(widget.provider.notifier).login(
            _username.text.trim(),
            _password.text,
          );
      if (mounted) setState(() => _choices = choices);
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

  Future<void> _chooseCentre(PortalLoginChoice choice) async {
    if (_choosingId != null) return;
    setState(() => _choosingId = choice.accountId);
    try {
      await ref.read(widget.provider.notifier).chooseCentre(
        _username.text.trim(), _password.text, choice.accountId,
      );
    } on AppError catch (error) {
      if (!mounted) return;
      setState(() {
        _choices = const [];
        _error = localizeAppError(AppLocalizations.of(context), error);
      });
    } finally {
      if (mounted) setState(() => _choosingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (_choices.isNotEmpty) {
      return AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.portal_login_choose_centre_title,
                style: Theme.of(context).textTheme.titleMedium,),
            const SizedBox(height: 4),
            Text(l10n.portal_login_choose_centre_hint),
            const SizedBox(height: 12),
            for (final choice in _choices)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: Colors.transparent,
                  shape: RoundedRectangleBorder(
                    side: BorderSide(color: context.appColors.border),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    key: ValueKey(choice.accountId),
                    title: Text(choice.teacherName),
                    subtitle: choice.studentName == null || choice.studentName!.isEmpty
                        ? null
                        : Text(l10n.portal_login_choose_student_name(choice.studentName!)),
                    trailing: _choosingId == choice.accountId
                        ? Text(l10n.portal_login_logging_in)
                        : const Icon(LucideIcons.chevron_left, size: 18),
                    enabled: _choosingId == null,
                    onTap: () => _chooseCentre(choice),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            AppButton(
              variant: AppButtonVariant.ghost,
              label: l10n.portal_login_choose_back,
              onPressed: _choosingId == null
                  ? () => setState(() => _choices = const []) : null,
            ),
          ],
        ),
      );
    }
    final guardian = widget.data.role == PortalAccountRole.guardian;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.portal_login_title,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            l10n.portal_login_intro,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: context.appColors.muted,
                ),
          ),
          const SizedBox(height: 16),
          AppTextField(
            controller: _username,
            label: guardian
                ? l10n.portal_login_username_guardian
                : l10n.portal_login_username_code,
            hint: guardian
                ? l10n.portal_login_username_guardian_placeholder
                : l10n.portal_login_username_code_placeholder,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          AppField(
            label: l10n.portal_login_password,
            child: TextField(
              controller: _password,
              obscureText: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            FieldError(message: _error!),
          ],
          const SizedBox(height: 16),
          AppButton(
            label:
                _busy ? l10n.portal_login_logging_in : l10n.portal_login_submit,
            onPressed: _busy ||
                    _username.text.trim().isEmpty ||
                    _password.text.isEmpty
                ? null
                : _submit,
          ),
        ],
      ),
    );
  }
}

/// منتقي الطالب — جلسة ولي أمر متعددة الأبناء.
class _StudentPicker extends ConsumerWidget {
  const _StudentPicker({required this.data, required this.provider});

  final PortalModeData data;
  final NotifierFamilyProvider<PortalModeViewModel, UiState<PortalModeData>, PortalModeArgs>
      provider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return ListView.separated(
      padding: const EdgeInsetsDirectional.only(
        start: 16,
        end: 16,
        top: 16,
        bottom: 32,
      ),
      itemCount: data.sessionStudents.length + 1,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        if (index == 0) {
          return Text(
            l10n.portal_picker_title,
            style: Theme.of(context).textTheme.titleMedium,
          );
        }
        final student = data.sessionStudents[index - 1];
        return AppCard(
          padding: EdgeInsets.zero,
          onTap: () => ref.read(provider.notifier).pickStudent(student.id),
          child: AppListRow(
            title: student.name,
            subtitle: student.code,
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
          ),
        );
      },
    );
  }
}

/// رسالة مصممة بلا بيانات: رابط ناقص / حساب بلا طلاب / رابط ميت
/// (مرآة PortalMessage في الويب).
class _PortalMessage extends StatelessWidget {
  const _PortalMessage({required this.data, required this.provider});

  final PortalModeData data;
  final NotifierFamilyProvider<PortalModeViewModel, UiState<PortalModeData>,
      PortalModeArgs> provider;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final guardian = data.role == PortalAccountRole.guardian;
    return switch (data.message) {
      PortalModeMessage.incompleteLink => EmptyState(
          icon: Icons.link_off,
          title: l10n.portal_page_incomplete_link_title,
          hint: l10n.portal_page_incomplete_link_hint,
        ),
      // D147: الرابط الميت يوصل لباب الدخول — عنوان «الرابط منتهي
      // أو ملغي» + تلميح الإغلاق بعد تعيين كلمة سر + بطاقة الدخول.
      // مرآة الويب: ولي الأمر بلا جلسة فقط يرى البطاقة؛ الطالب
      // يراها دائمًا عند موت الاعتماد.
      PortalModeMessage.deadLink => SingleChildScrollView(
          padding: const EdgeInsetsDirectional.only(
            start: 16,
            end: 16,
            top: 16,
            bottom: 32,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              EmptyState(
                icon: Icons.schedule,
                title: guardian
                    ? l10n.portal_api_error_expired_title
                    : l10n.student_portal_api_error_expired_title,
                hint: guardian
                    ? l10n.portal_api_error_expired_hint
                    : l10n.student_portal_api_error_expired_hint,
              ),
              if (!guardian || !data.hasSession) ...[
                const SizedBox(height: 16),
                _LoginCard(data: data, provider: provider),
              ],
            ],
          ),
        ),
      PortalModeMessage.noStudents || null => EmptyState(
          icon: Icons.link_off,
          title: l10n.portal_login_title,
          hint: l10n.portal_session_no_students,
        ),
    };
  }
}

/// تمرير النظرة (ولي/طالب) + بطاقة الحساب + التذييل.
class _OverviewScroll extends ConsumerWidget {
  const _OverviewScroll({required this.data, required this.provider});

  final PortalModeData data;
  final NotifierFamilyProvider<PortalModeViewModel, UiState<PortalModeData>, PortalModeArgs>
      provider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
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
          if (data.role == PortalAccountRole.guardian &&
              data.guardianOverview != null)
            _GuardianOverview(data: data, provider: provider)
          else if (data.role == PortalAccountRole.student &&
              data.studentOverview != null)
            _StudentOverview(data: data),
          // بطاقة تقييم المدرس (0074) — بوضع الرابط فقط كما الويب
          // (TeacherRatingCard بتوكن خام)؛ خطأ جلبها يخفيها بصمت.
          if (data.rawToken != null &&
              data.rawToken!.isNotEmpty &&
              (data.role == PortalAccountRole.student ||
                  data.studentId != null)) ...[
            const SizedBox(height: 24),
            TeacherRatingCard(
              mode: data.role,
              rawToken: data.rawToken!,
              studentId: data.studentId,
            ),
          ],
          const SizedBox(height: 24),
          _AccountCard(data: data, provider: provider),
          const SizedBox(height: 16),
          Text(
            data.role == PortalAccountRole.guardian
                ? l10n.portal_page_footer_note
                : l10n.student_portal_page_footer,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: context.appColors.muted,
                ),
          ),
        ],
      ),
    );
  }
}

/// عنوان قسم بسيط (نمط العناوين في الشاشات — بلا ويدجت مشترك).
class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// سطر قائمة موحّد داخل بطاقة بلا حشوة (فاصل بين الصفوف).
class _CardRow extends StatelessWidget {
  const _CardRow({required this.child, required this.last});

  final Widget child;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsetsDirectional.only(
        start: 14,
        end: 14,
        top: 10,
        bottom: 10,
      ),
      decoration: BoxDecoration(
        border: last
            ? null
            : Border(
                bottom: BorderSide(color: context.appColors.border),
              ),
      ),
      child: child,
    );
  }
}

/// أول 10 أحرف من تاريخ ISO (YYYY-MM-DD).
String _dateOnly(String iso) => iso.length >= 10 ? iso.substring(0, 10) : iso;

/// وقت حدث التنبيه (ISO) بصيغة ساعة 12 — التاريخ يأتي من الحصة نفسها.
String _eventTime(String iso) {
  if (iso.length < 19) return '';
  try {
    return formatTimeOfDay(iso.substring(11, 19));
  } catch (_) {
    return '';
  }
}

/// وقت بداية حصة بصيغة ساعة 12 من 'HH:MM:SS'.
String _clockTime(String value) {
  try {
    return formatTimeOfDay(value);
  } catch (_) {
    return value;
  }
}

/// نسبة الحضور للعرض (92.0 → '92%').
String _rateText(double? rate) {
  if (rate == null) return '';
  return rate == rate.truncateToDouble()
      ? '${rate.toInt()}%'
      : '$rate%';
}

/// تسمية شهر 'YYYY-MM' — مرآة periodLabel في الويب (اسم الشهر + السنة).
String _periodLabel(AppLocalizations l10n, String periodMonth) {
  final parts = periodMonth.split('-');
  if (parts.length < 2) return periodMonth;
  final year = parts[0];
  final month = int.tryParse(parts[1]);
  final name = switch (month) {
    1 => l10n.format_month_january,
    2 => l10n.format_month_february,
    3 => l10n.format_month_march,
    4 => l10n.format_month_april,
    5 => l10n.format_month_may,
    6 => l10n.format_month_june,
    7 => l10n.format_month_july,
    8 => l10n.format_month_august,
    9 => l10n.format_month_september,
    10 => l10n.format_month_october,
    11 => l10n.format_month_november,
    12 => l10n.format_month_december,
    _ => null,
  };
  if (name == null) return periodMonth;
  return '$name $year';
}

/// تسمية طريقة دفع الإثبات من مفاتيح `portal_api_proof_method_*`.
String _methodLabel(AppLocalizations l10n, PaymentMethod method) =>
    switch (method) {
      PaymentMethod.vodafoneCash => l10n.portal_api_proof_method_vodafone,
      PaymentMethod.instapay => l10n.portal_api_proof_method_instapay,
      PaymentMethod.bankTransfer => l10n.portal_api_proof_method_bank,
      PaymentMethod.cash => l10n.portal_api_proof_method_bank,
    };

/// تسمية نوع التقييم (امتحان/واجب) — الأنواع الأخرى تظهر خامًا كما في الويب.
String _gradeTypeLabel(AppLocalizations l10n, String type) => switch (type) {
      'exam' => l10n.grades_type_exam,
      'homework' => l10n.grades_type_homework,
      _ => type,
    };

/// نظرة ولي الأمر: بانر KPIs + تبديل الطالب + الأقسام حسب `sections`.
class _GuardianOverview extends ConsumerWidget {
  const _GuardianOverview({required this.data, required this.provider});

  final PortalModeData data;
  final NotifierFamilyProvider<PortalModeViewModel, UiState<PortalModeData>, PortalModeArgs>
      provider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overview = data.guardianOverview!;
    final sections = overview.sections;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _GuardianBanner(overview: overview),
        if (data.sessionStudents.length > 1) ...[
          const SizedBox(height: 12),
          AppChipRow(
            children: [
              for (final s in data.sessionStudents)
                AppChip(
                  label: s.name,
                  selected: s.id == data.pickedStudentId,
                  onSelected: (_) =>
                      ref.read(provider.notifier).pickStudent(s.id),
                ),
            ],
          ),
        ],
        if (sections[GuardianSectionKey.attendance] ?? true) ...[
          const SizedBox(height: 16),
          _NotificationsSection(data: data, provider: provider),
        ],
        if (sections[GuardianSectionKey.money] ?? true) ...[
          const SizedBox(height: 16),
          _ProofSection(data: data, provider: provider),
        ],
        if (sections[GuardianSectionKey.groups] ?? true) ...[
          const SizedBox(height: 16),
          _GuardianGroupsSection(groups: overview.groups),
        ],
        if (sections[GuardianSectionKey.scores] ?? true &&
            overview.latestScores.isNotEmpty) ...[
          const SizedBox(height: 16),
          _GuardianScoresSection(scores: overview.latestScores),
        ],
        if (sections[GuardianSectionKey.notes] ?? true &&
            overview.notes.isNotEmpty) ...[
          const SizedBox(height: 16),
          _GuardianNotesSection(notes: overview.notes),
        ],
        if (sections[GuardianSectionKey.attendance] ?? true &&
            overview.recentAttendance.isNotEmpty) ...[
          const SizedBox(height: 16),
          _GuardianAttendanceSection(rows: overview.recentAttendance),
        ],
      ],
    );
  }
}

/// بانر ولي الأمر: الاسم + الكود + الصف + KPI الحضور والرصيد.
class _GuardianBanner extends StatelessWidget {
  const _GuardianBanner({required this.overview});

  final PortalOverview overview;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final rate = overview.attendanceRate;
    final money = portalMoneyState(
      balance: overview.balance,
      hasInvoices: overview.hasInvoices,
    );
    final showAttendance =
        overview.sections[GuardianSectionKey.attendance] ?? true;
    final showMoney = overview.sections[GuardianSectionKey.money] ?? true;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            overview.studentName,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 2),
          Text(
            '${l10n.portal_page_code_label} ${overview.studentCode}'
            '${overview.studentGrade != null ? l10n.portal_page_grade_part(overview.studentGrade!) : ''}',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: colors.muted,
                ),
          ),
          if (showAttendance || showMoney) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                if (showAttendance)
                  Expanded(
                    child: _KpiCell(
                      label: l10n.portal_page_attendance_rate_label,
                      child: rate == null
                          ? Text(
                              l10n.portal_page_no_sessions_yet,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(color: colors.muted),
                            )
                          : Text(
                              _rateText(rate),
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(
                                    color: rate >= 80
                                        ? colors.okText
                                        : colors.warnText,
                                  ),
                            ),
                    ),
                  ),
                if (showMoney)
                  Expanded(
                    child: _KpiCell(
                      label: l10n.portal_page_balance_label,
                      child: switch (money) {
                        PortalMoneyState.due => Text(
                            formatAmount(overview.balance),
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(color: colors.badText),
                          ),
                        PortalMoneyState.paid => Text(
                            l10n.portal_page_paid,
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(color: colors.okText),
                          ),
                        PortalMoneyState.none => Text(
                            l10n.portal_page_no_invoices,
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(color: colors.muted),
                          ),
                      },
                    ),
                  ),
              ],
            ),
          ],
          if (showMoney && overview.balance > 0) ...[
            const SizedBox(height: 8),
            Text(
              l10n.portal_page_balance_note,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.muted,
                  ),
            ),
          ],
        ],
      ),
    );
  }
}

/// خلية KPI واحدة (عنوان + قيمة) داخل البانر.
class _KpiCell extends StatelessWidget {
  const _KpiCell({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      decoration: BoxDecoration(
        color: colors.soft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            label,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colors.muted,
                ),
          ),
          const SizedBox(height: 2),
          child,
        ],
      ),
    );
  }
}

/// قسم التنبيهات — صندوق ولي الأمر داخل البوابة (وصل/غادر/غياب/فاتورة).
class _NotificationsSection extends ConsumerWidget {
  const _NotificationsSection({required this.data, required this.provider});

  final PortalModeData data;
  final NotifierFamilyProvider<PortalModeViewModel, UiState<PortalModeData>, PortalModeArgs>
      provider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final notifs = data.notifications;
    if (notifs == null) {
      return AppCard(
        child: Text(
          l10n.portal_page_notif_loading,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: context.appColors.muted,
              ),
        ),
      );
    }
    final unread = notifs.unreadCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionTitle(
          title: l10n.portal_page_notif_title,
          trailing: unread > 0
              ? AppBadge(
                  label: l10n.portal_page_notif_new_badge(unread),
                  tone: AppBadgeTone.bad,
                )
              : null,
        ),
        const SizedBox(height: 8),
        if (notifs.notifications.isEmpty)
          AppCard(
            child: Text(
              l10n.portal_page_notif_empty,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: context.appColors.muted,
                  ),
            ),
          )
        else
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < notifs.notifications.length; i++)
                  _CardRow(
                    last: i == notifs.notifications.length - 1,
                    child: _NotificationRow(
                      notification: notifs.notifications[i],
                    ),
                  ),
              ],
            ),
          ),
        if (unread > 0) ...[
          const SizedBox(height: 8),
          AppButton(
            variant: AppButtonVariant.soft,
            label: l10n.portal_page_notif_mark_all_read,
            onPressed: () async {
              try {
                await ref
                    .read(provider.notifier)
                    .markAllNotificationsRead();
              } on AppError catch (e) {
                if (context.mounted) {
                  showAppToast(
                    context,
                    localizeAppError(
                      AppLocalizations.of(context),
                      e,
                    ),
                  );
                }
              }
            },
          ),
        ],
      ],
    );
  }
}

/// صف تنبيه واحد: اسم المجموعة + شارة النوع + سطر التفاصيل.
class _NotificationRow extends StatelessWidget {
  const _NotificationRow({required this.notification});

  final PortalNotification notification;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final kindLabel = switch (notification.kind) {
      'arrived' => l10n.portal_api_notif_arrived,
      'left' => l10n.portal_api_notif_left,
      'absence' => l10n.portal_api_notif_absence,
      'invoice_issued' => l10n.portal_api_notif_invoice,
      _ => l10n.portal_api_notif_fallback,
    };
    final detail = notification.kind == 'invoice_issued'
        ? l10n.portal_page_notif_invoice_line(
            // الفترة 'YYYY-MM' من الـRPC — تُعرض بتسمية الشهر
            // (periodLabel) كما في صف الفاتورة؛ الويب يمرّرها خامًا
            // في PortalPage لكن periodLabel هو النمط المعتمد لباقي
            // الويب (NotificationsPage وصفوف الفواتير).
            (notification.invoicePeriod ?? '').isEmpty
                ? ''
                : _periodLabel(l10n, notification.invoicePeriod!),
            formatAmount(notification.invoiceTotal ?? 0),
            formatAmount(notification.invoiceBalance ?? 0),
          )
        : l10n.portal_page_notif_session_line(
            notification.sessionDate ?? '',
            _eventTime(notification.eventAt),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                notification.groupName ?? '',
                style: Theme.of(context).textTheme.titleSmall,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            AppBadge(label: kindLabel),
            if (notification.readAt == null) ...[
              const SizedBox(width: 6),
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: colors.bad,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 2),
        Text(
          detail,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colors.muted,
              ),
        ),
      ],
    );
  }
}

/// قسم إثبات الدفع: النموذج (اختيار لقطة + معاينة + إرسال) + السجل
/// — مرآة PaymentProofSection في الويب.
class _ProofSection extends ConsumerStatefulWidget {
  const _ProofSection({required this.data, required this.provider});

  final PortalModeData data;
  final NotifierFamilyProvider<PortalModeViewModel, UiState<PortalModeData>, PortalModeArgs>
      provider;

  @override
  ConsumerState<_ProofSection> createState() => _ProofSectionState();
}

class _ProofSectionState extends ConsumerState<_ProofSection> {
  late final TextEditingController _amount;
  PaymentMethod _method = PaymentMethod.vodafoneCash;
  PickedProofImage? _picked;
  bool _sending = false;
  bool _sent = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final balance = widget.data.guardianOverview?.balance ?? 0;
    _amount = TextEditingController(
      text: balance > 0 ? formatAmount(balance) : '',
    );
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  double get _amt =>
      double.tryParse(_amount.text.replaceAll(',', '').trim()) ?? 0;

  Future<void> _pick() async {
    final l10n = AppLocalizations.of(context);
    try {
      final picked = await ref.read(proofImagePickerProvider).pick();
      if (picked == null || !mounted) return;
      setState(() {
        _picked = picked;
        _sent = false;
        _error = null;
      });
    } on FormatException {
      if (!mounted) return;
      setState(() => _error = l10n.portal_api_proof_error_invalid_file_type);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = l10n.portal_api_proof_error_generic);
    }
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    final picked = _picked;
    if (picked == null || _amt <= 0 || _sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await ref.read(widget.provider.notifier).submitProof(
            amount: _amt,
            method: _method,
            imageBytes: picked.bytes,
            ext: picked.ext,
          );
      if (!mounted) return;
      setState(() {
        _sending = false;
        _sent = true;
        _picked = null;
      });
    } on AppError catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = localizeAppError(l10n, e);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = l10n.portal_api_proof_error_generic;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final proofs = widget.data.proofs;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionTitle(title: l10n.portal_page_proof_title),
        const SizedBox(height: 8),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.portal_page_proof_intro,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colors.muted,
                    ),
              ),
              if (_sent) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: colors.okSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.check_circle_outline,
                        size: 18,
                        color: colors.okText,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.portal_page_proof_sent,
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(
                                color: colors.okText,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              AppTextField(
                controller: _amount,
                label: l10n.portal_page_proof_amount_label,
                hint: l10n.portal_page_proof_amount_placeholder,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              Text(
                l10n.portal_page_proof_method_label,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colors.muted,
                    ),
              ),
              const SizedBox(height: 6),
              AppChipRow(
                children: [
                  for (final m in [
                    PaymentMethod.vodafoneCash,
                    PaymentMethod.instapay,
                    PaymentMethod.bankTransfer,
                  ])
                    AppChip(
                      label: _methodLabel(l10n, m),
                      selected: _method == m,
                      onSelected: (_) => setState(() => _method = m),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                l10n.portal_page_proof_file_label,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colors.muted,
                    ),
              ),
              const SizedBox(height: 6),
              InkWell(
                onTap: _sending ? null : _pick,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 52),
                  padding: const EdgeInsets.symmetric(
                    vertical: 14,
                    horizontal: 12,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(color: colors.border),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.add_photo_alternate_outlined,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          _picked?.name ??
                              l10n.portal_page_proof_choose_file,
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(
                                color: colors.primary,
                                fontWeight: FontWeight.w600,
                              ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_picked != null) ...[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: colors.border),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Image.memory(
                      Uint8List.fromList(_picked!.bytes),
                      semanticLabel: l10n.portal_page_proof_preview_alt,
                      fit: BoxFit.contain,
                      // مرآة الويب: w-full max-h-[260px] object-contain.
                      width: double.infinity,
                      height: 260,
                      errorBuilder: (_, __, ___) => const SizedBox(
                        height: 52,
                        child: Icon(Icons.broken_image_outlined),
                      ),
                    ),
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                FormError(message: _error!),
              ],
              const SizedBox(height: 12),
              AppButton(
                label: _sending
                    ? l10n.portal_page_proof_sending
                    : l10n.portal_page_proof_submit,
                icon: Icons.send_outlined,
                loading: _sending,
                // مرآة الويب: معطّل بلا ملف أو مبلغ ≤ 0 أو أثناء الإرسال.
                onPressed:
                    (_picked == null || _amt <= 0 || _sending) ? null : _submit,
              ),
            ],
          ),
        ),
        if (proofs.isNotEmpty) ...[
          const SizedBox(height: 12),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < proofs.length; i++)
                  _CardRow(
                    last: i == proofs.length - 1,
                    child: _ProofRow(proof: proofs[i]),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// صف إثبات سابق: المبلغ + الطريقة + شارة الحالة + سبب الرفض.
class _ProofRow extends StatelessWidget {
  const _ProofRow({required this.proof});

  final PortalProof proof;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final (statusLabel, tone) = switch (proof.status) {
      PaymentProofStatus.pending => (
          l10n.portal_api_proof_status_pending,
          AppBadgeTone.warn,
        ),
      PaymentProofStatus.approved => (
          l10n.portal_api_proof_status_approved,
          AppBadgeTone.ok,
        ),
      PaymentProofStatus.rejected => (
          l10n.portal_api_proof_status_rejected,
          AppBadgeTone.bad,
        ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${formatAmount(proof.amount)} · ${_methodLabel(l10n, proof.method)}',
                style: Theme.of(context).textTheme.titleSmall,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            AppBadge(label: statusLabel, tone: tone),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          _dateOnly(proof.createdAt),
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colors.muted,
              ),
        ),
        if (proof.status == PaymentProofStatus.rejected &&
            proof.rejectionReason != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              l10n.portal_page_proof_rejection_reason(
                proof.rejectionReason!,
              ),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.badText,
                  ),
            ),
          ),
      ],
    );
  }
}

/// سطور مواعيد مجموعة: كل موعد في سطر بيومه وميعاده، والقاعة في سطر
/// آخر موعد (قاعدة كروت البوابة — ملاحظة المالك 2026-11-28).
List<Widget> _groupSlotLines(
  BuildContext context,
  PortalGroup group, {
  required bool studentStyle,
}) {
  final l10n = AppLocalizations.of(context);
  final colors = context.appColors;
  final lines = <Widget>[];
  for (var i = 0; i < group.slots.length; i++) {
    final slot = group.slots[i];
    final day = slot['day'] as int? ?? 0;
    final startTime = slot['start_time'] as String? ?? '';
    final line = studentStyle
        ? '${weekdayName(l10n, day)} · ${l10n.student_portal_page_at_time(_clockTime(startTime))}'
        : l10n.portal_page_group_schedule(
            weekdayName(l10n, day),
            _clockTime(startTime),
          );
    final withRoom = i == group.slots.length - 1 && group.room != null
        ? studentStyle
            ? '$line · ${group.room}'
            : line + l10n.portal_page_group_room(group.room!)
        : line;
    lines.add(
      Text(
        withRoom,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colors.muted,
            ),
      ),
    );
  }
  return lines;
}

/// قسم مواعيد الحصص لولي الأمر — عنوانه `pageScheduleTitle` في الويب.
class _GuardianGroupsSection extends StatelessWidget {
  const _GuardianGroupsSection({required this.groups});

  final List<PortalGroup> groups;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionTitle(title: l10n.portal_page_schedule_title),
        const SizedBox(height: 8),
        if (groups.isEmpty)
          AppCard(
            child: Text(
              l10n.portal_page_not_enrolled,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: colors.muted,
                  ),
            ),
          )
        else
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < groups.length; i++)
                  _CardRow(
                    last: i == groups.length - 1,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          groups[i].name,
                          style:
                              Theme.of(context).textTheme.titleSmall,
                        ),
                        ..._groupSlotLines(
                          context,
                          groups[i],
                          studentStyle: false,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// قسم آخر الدرجات لولي الأمر.
class _GuardianScoresSection extends StatelessWidget {
  const _GuardianScoresSection({required this.scores});

  final List<PortalScore> scores;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionTitle(title: l10n.portal_page_scores_title),
        const SizedBox(height: 8),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < scores.length; i++)
                _CardRow(
                  last: i == scores.length - 1,
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              scores[i].title,
                              style:
                                  Theme.of(context).textTheme.titleSmall,
                            ),
                            Text(
                              _dateOnly(scores[i].date),
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: colors.muted),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        l10n.portal_page_score_of(
                          formatAmount(scores[i].maxScore),
                          formatAmount(scores[i].score),
                        ),
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// قسم ملاحظات المدرس لولي الأمر (نص الملاحظة + تاريخها).
class _GuardianNotesSection extends StatelessWidget {
  const _GuardianNotesSection({required this.notes});

  final List<PortalNote> notes;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionTitle(title: l10n.portal_page_notes_title),
        const SizedBox(height: 8),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < notes.length; i++)
                _CardRow(
                  last: i == notes.length - 1,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        notes[i].text,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      Text(
                        _dateOnly(notes[i].date),
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: colors.muted),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// قسم سجل الحضور الأخير لولي الأمر.
class _GuardianAttendanceSection extends StatelessWidget {
  const _GuardianAttendanceSection({required this.rows});

  final List<PortalAttendance> rows;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionTitle(title: l10n.portal_page_attendance_title),
        const SizedBox(height: 8),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++)
                _CardRow(
                  last: i == rows.length - 1,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${_dateOnly(rows[i].date)} · ${rows[i].groupName}',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                      AppBadge(
                        label: switch (rows[i].status) {
                          'p' => l10n.portal_api_att_present,
                          'a' => l10n.portal_api_att_absent,
                          'l' => l10n.portal_api_att_late,
                          'm' => l10n.portal_api_att_makeup,
                          _ => l10n.portal_api_notif_fallback,
                        },
                        tone: switch (rows[i].status) {
                          'p' => AppBadgeTone.ok,
                          'a' => AppBadgeTone.bad,
                          'l' => AppBadgeTone.warn,
                          _ => AppBadgeTone.neutral,
                        },
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// نظرة الطالب: بانر + الحصص القادمة + المجموعات + الواجبات + الدرجات
/// + نتائج الامتحانات + المدفوعات (فواتير + دفعات أخيرة).
class _StudentOverview extends StatelessWidget {
  const _StudentOverview({required this.data});

  final PortalModeData data;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final overview = data.studentOverview!;
    final sections = overview.sections;
    final showSchedule = sections[StudentSectionKey.schedule] ?? true;
    final showHomework = sections[StudentSectionKey.homework] ?? true;
    final showGrades = sections[StudentSectionKey.grades] ?? true;
    final showMoney = sections[StudentSectionKey.money] ?? true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                overview.studentName,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 2),
              Text(
                '${l10n.student_portal_page_code_label} ${overview.studentCode}'
                '${overview.studentGrade != null ? l10n.portal_page_grade_part(overview.studentGrade!) : ''}',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colors.muted,
                    ),
              ),
              // D143: طالب مش على أي مجموعة نشطة — سطر واضح بدل السكوت.
              if (overview.activeGroupCount == 0) ...[
                const SizedBox(height: 4),
                Text(
                  l10n.student_portal_page_no_active_group,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.badText,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ],
              if (showHomework || showMoney) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (showHomework)
                      Expanded(
                        child: _KpiCell(
                          label: l10n
                              .student_portal_page_attendance_rate_label,
                          child: overview.attendanceRate == null
                              ? Text(
                                  l10n
                                      .student_portal_page_no_sessions_yet,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(color: colors.muted),
                                )
                              : Text(
                                  _rateText(overview.attendanceRate),
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleLarge
                                      ?.copyWith(
                                        color:
                                            overview.attendanceRate! >= 80
                                                ? colors.okText
                                                : colors.warnText,
                                      ),
                                ),
                        ),
                      ),
                    if (showMoney)
                      Expanded(
                        child: _KpiCell(
                          label:
                              l10n.student_portal_page_balance_due_label,
                          // D144: «مسدد» بدفعة فعلية على فاتورة حية فقط —
                          // كل الفواتير ملغاة/صفرية = «مفيش مستحق».
                          child: switch (studentPortalSummaryState(
                            balance: overview.balance,
                            invoices: overview.invoices,
                          )) {
                            StudentPortalSummaryState.due => Text(
                                formatAmount(overview.balance),
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(color: colors.badText),
                              ),
                            StudentPortalSummaryState.noInvoices => Text(
                                l10n.student_portal_page_no_invoices,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(color: colors.muted),
                              ),
                            StudentPortalSummaryState.noDues => Text(
                                l10n.student_portal_page_no_dues,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(color: colors.muted),
                              ),
                            StudentPortalSummaryState.paid => Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    l10n.student_portal_page_paid_label,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleLarge
                                        ?.copyWith(color: colors.okText),
                                  ),
                                  const SizedBox(width: 6),
                                  Icon(
                                    Icons.check,
                                    size: 22,
                                    color: colors.okText,
                                  ),
                                ],
                              ),
                          },
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        if (showSchedule) ...[
          const SizedBox(height: 16),
          _SectionTitle(
            title: l10n.student_portal_page_upcoming_title,
          ),
          const SizedBox(height: 8),
          if (overview.upcomingSessions.isEmpty)
            AppCard(
              child: Text(
                l10n.student_portal_page_upcoming_empty,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colors.muted,
                    ),
              ),
            )
          else
            _UpcomingSessionsCalendar(sessions: overview.upcomingSessions),
          if (overview.groups.isNotEmpty) ...[
            const SizedBox(height: 16),
            _SectionTitle(
              title: l10n.student_portal_page_groups_title,
            ),
            const SizedBox(height: 8),
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < overview.groups.length; i++)
                    _CardRow(
                      last: i == overview.groups.length - 1,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  overview.groups[i].name,
                                  style:
                                      Theme.of(context).textTheme.titleSmall,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              // D143: المؤرشفة تتعلّم بوضوح ومواعيدها
                              // مش معروضة (مخفية خادميًا أصلًا).
                              if (overview.groups[i].archived) ...[
                                const SizedBox(width: 8),
                                AppBadge(
                                  label: l10n
                                      .student_portal_page_group_archived,
                                  tone: AppBadgeTone.neutral,
                                ),
                              ],
                            ],
                          ),
                          if (!overview.groups[i].archived)
                            ..._groupSlotLines(
                              context,
                              overview.groups[i],
                              studentStyle: true,
                            ),
                          for (final link in overview.groups[i].links)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.link,
                                    size: 16,
                                    color: colors.primary,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      link,
                                      textDirection: TextDirection.ltr,
                                      overflow: TextOverflow.ellipsis,
                                      maxLines: 1,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(color: colors.primary),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
        if (showHomework) ...[
          const SizedBox(height: 16),
          _SectionTitle(
            title: l10n.student_portal_page_homework_title,
          ),
          const SizedBox(height: 8),
          if (overview.homeworkMarked > 0) ...[
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.student_portal_page_homework_submitted_label,
                          style:
                              Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      Text(
                        l10n.student_portal_page_homework_count(
                          // العدّادان double في الموديل (من JSON الويب) —
                          // toString() يرندر «2.0»؛ العدد صحيح دائمًا.
                          overview.homeworkMarked.toStringAsFixed(0),
                          overview.homeworkSubmitted.toStringAsFixed(0),
                        ),
                        style: Theme.of(context)
                            .textTheme
                            .titleSmall
                            ?.copyWith(
                              color: overview.homeworkSubmitted >=
                                      overview.homeworkMarked / 2
                                  ? colors.okText
                                  : colors.warnText,
                            ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    height: 8,
                    decoration: BoxDecoration(
                      color: colors.soft,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: FractionallySizedBox(
                      alignment: AlignmentDirectional.centerStart,
                      widthFactor: overview.homeworkSubmitted /
                          overview.homeworkMarked,
                      child: Container(
                        decoration: BoxDecoration(
                          color: colors.primary,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (overview.homework.isEmpty)
            AppCard(
              child: Text(
                l10n.student_portal_page_homework_empty,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colors.muted,
                    ),
              ),
            )
          else
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < overview.homework.length; i++)
                    _CardRow(
                      last: i == overview.homework.length - 1,
                      child: _StudentHomeworkRow(
                        homework: overview.homework[i],
                      ),
                    ),
                ],
              ),
            ),
        ],
        if (showGrades) ...[
          const SizedBox(height: 16),
          _SectionTitle(
            title: l10n.student_portal_page_grades_title,
          ),
          const SizedBox(height: 8),
          if (overview.grades.isEmpty)
            AppCard(
              child: Text(
                l10n.student_portal_page_grades_empty,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colors.muted,
                    ),
              ),
            )
          else
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < overview.grades.length; i++)
                    _CardRow(
                      last: i == overview.grades.length - 1,
                      child: _StudentGradeRow(grade: overview.grades[i]),
                    ),
                ],
              ),
            ),
          if (overview.examResults.isNotEmpty) ...[
            const SizedBox(height: 16),
            _SectionTitle(
              title: l10n.student_portal_page_exam_results_title,
            ),
            const SizedBox(height: 8),
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < overview.examResults.length; i++)
                    _CardRow(
                      last: i == overview.examResults.length - 1,
                      child: _StudentExamResultRow(
                        result: overview.examResults[i],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
        if (showMoney) ...[
          const SizedBox(height: 16),
          _SectionTitle(
            title: l10n.student_portal_page_payments_title,
          ),
          const SizedBox(height: 8),
          if (overview.invoices.isEmpty)
            AppCard(
              child: Text(
                l10n.student_portal_page_invoices_empty,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colors.muted,
                    ),
              ),
            )
          else
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < overview.invoices.length; i++)
                    _CardRow(
                      last: i == overview.invoices.length - 1,
                      child: _StudentInvoiceRow(
                        invoice: overview.invoices[i],
                      ),
                    ),
                ],
              ),
            ),
          if (overview.recentPayments.isNotEmpty) ...[
            const SizedBox(height: 16),
            _SectionTitle(
              title: l10n.student_portal_page_recent_payments_title,
            ),
            const SizedBox(height: 8),
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < overview.recentPayments.length; i++)
                    _CardRow(
                      last: i == overview.recentPayments.length - 1,
                      child: _StudentPaymentRow(
                        payment: overview.recentPayments[i],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
        if (sections[StudentSectionKey.content] != false) ...[
          const SizedBox(height: 16),
          _SectionTitle(title: l10n.student_portal_page_content_title),
          const SizedBox(height: 8),
          if (overview.content.isEmpty)
            AppCard(child: Text(l10n.student_portal_page_content_empty))
          else
            for (final item in [
              ...overview.content.courses,
              ...overview.content.playlists,
            ]) ...[
              PublishedCourseCard(item: item),
              const SizedBox(height: 8),
            ],
        ],
      ],
    );
  }
}

/// صف واجب طالب: اسم المجموعة + شارة الحضور + التاريخ + شارة الواجب.
/// تقويم «حصصي القادمة» الشهري (UpcomingSessionsCalendar في الويب):
/// شبكة 42 خلية تبدأ الأحد، نقاط للحصص، تنقّل محصور بين شهر اليوم
/// وشهر آخر حصة، وحصص اليوم المختار تحت الشبكة.
class _UpcomingSessionsCalendar extends ConsumerStatefulWidget {
  const _UpcomingSessionsCalendar({required this.sessions});

  final List<StudentPortalSession> sessions;

  @override
  ConsumerState<_UpcomingSessionsCalendar> createState() =>
      _UpcomingSessionsCalendarState();
}

class _UpcomingSessionsCalendarState
    extends ConsumerState<_UpcomingSessionsCalendar> {
  String? _selected;
  String? _cursor;

  String _todayKey() {
    final now = ref.read(nowProvider)();
    String pad2(int n) => n.toString().padLeft(2, '0');
    return '${now.year}-${pad2(now.month)}-${pad2(now.day)}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final today = _todayKey();
    final byDate = groupSessionsByDate(widget.sessions);
    final sortedDates = byDate.keys.toList()..sort();
    final firstDate = sortedDates.isEmpty ? today : sortedDates.first;
    final lastDate = sortedDates.isEmpty ? today : sortedDates.last;
    final minMonth = monthKeyOf(today);
    final maxMonth = monthKeyOf(lastDate);
    final selected = _selected ?? firstDate;
    final cursor = _cursor ?? monthKeyOf(firstDate);
    final dates = monthGridDates(cursor);
    final cursorParts = cursor.split('-');
    final daySessions = byDate[selected] ?? const <StudentPortalSession>[];
    final weekdays = [
      l10n.student_portal_cal_weekday_sun,
      l10n.student_portal_cal_weekday_mon,
      l10n.student_portal_cal_weekday_tue,
      l10n.student_portal_cal_weekday_wed,
      l10n.student_portal_cal_weekday_thu,
      l10n.student_portal_cal_weekday_fri,
      l10n.student_portal_cal_weekday_sat,
    ];

    void goMonth(int n) {
      final next = shiftMonthKey(cursor, n);
      if (next.compareTo(minMonth) < 0 || next.compareTo(maxMonth) > 0) {
        return;
      }
      setState(() => _cursor = next);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: l10n.student_portal_cal_prev_month,
                    onPressed: cursor.compareTo(minMonth) <= 0
                        ? null
                        : () => goMonth(-1),
                    icon: const Icon(Icons.chevron_right),
                  ),
                  Expanded(
                    child: Text(
                      '${monthName(l10n, int.parse(cursorParts[1]))} ${cursorParts[0]}',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.student_portal_cal_next_month,
                    onPressed: cursor.compareTo(maxMonth) >= 0
                        ? null
                        : () => goMonth(1),
                    icon: const Icon(Icons.chevron_left),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  for (final day in weekdays)
                    Expanded(
                      child: Text(
                        day,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: colors.muted,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              for (var week = 0; week < 6; week++)
                Row(
                  children: [
                    for (var dow = 0; dow < 7; dow++)
                      Expanded(
                        child: _CalendarDayCell(
                          date: dates[week * 7 + dow],
                          inMonth: monthKeyOf(dates[week * 7 + dow]) == cursor,
                          isToday: dates[week * 7 + dow] == today,
                          isSelected: dates[week * 7 + dow] == selected,
                          sessionCount:
                              byDate[dates[week * 7 + dow]]?.length ?? 0,
                          onTap: () => setState(
                            () => _selected = dates[week * 7 + dow],
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          formatFullDate(l10n, DateTime.parse(selected)),
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        if (daySessions.isEmpty)
          AppCard(child: Text(l10n.student_portal_cal_no_sessions_day))
        else
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < daySessions.length; i++)
                  _CardRow(
                    last: i == daySessions.length - 1,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                daySessions[i].groupName,
                                style: Theme.of(context).textTheme.titleSmall,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (daySessions[i].kind == 'extra')
                              AppBadge(
                                label: l10n
                                    .student_portal_page_session_extra_badge,
                              )
                            else if (daySessions[i].kind == 'moved')
                              AppBadge(
                                label: l10n
                                    .student_portal_page_session_moved_badge,
                              ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          l10n.student_portal_page_session_time_line(
                                daySessions[i].durationMinutes.toString(),
                                _clockTime(daySessions[i].startTime),
                              ) +
                              (daySessions[i].room != null
                                  ? ' · ${daySessions[i].room}'
                                  : ''),
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: colors.muted),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// خلية يوم في شبكة التقويم: رقم اليوم + نقاط الحصص (حتى 3).
class _CalendarDayCell extends StatelessWidget {
  const _CalendarDayCell({
    required this.date,
    required this.inMonth,
    required this.isToday,
    required this.isSelected,
    required this.sessionCount,
    required this.onTap,
  });

  final String date;
  final bool inMonth;
  final bool isToday;
  final bool isSelected;
  final int sessionCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final dayNumber = int.parse(date.substring(8, 10));
    return InkWell(
      key: ValueKey('portal-calendar-$date'),
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.only(top: 6, bottom: 4),
        decoration: BoxDecoration(
          color: isSelected ? colors.soft : null,
          border: Border.all(
            color: isSelected
                ? colors.primary
                : isToday
                    ? colors.primary.withValues(alpha: 0.5)
                    : Colors.transparent,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              '$dayNumber',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: isToday
                        ? colors.primary
                        : inMonth
                            ? null
                            : colors.muted,
                    fontWeight: isToday ? FontWeight.w800 : FontWeight.w600,
                  ),
            ),
            if (sessionCount > 0) ...[
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < sessionCount && i < 3; i++)
                    Container(
                      width: 6,
                      height: 6,
                      margin: const EdgeInsetsDirectional.only(end: 2),
                      decoration: BoxDecoration(
                        color: colors.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}


class _StudentHomeworkRow extends StatelessWidget {
  const _StudentHomeworkRow({required this.homework});

  final StudentPortalHomework homework;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final attLabel = switch (homework.status) {
      'p' => l10n.portal_api_att_present,
      'a' => l10n.portal_api_att_absent,
      'l' => l10n.portal_api_att_late,
      'm' => l10n.portal_api_att_makeup,
      _ => l10n.portal_api_notif_fallback,
    };
    final (hwLabel, hwTone) = homework.status == 'a'
        ? (l10n.student_portal_page_homework_absent, AppBadgeTone.neutral)
        : homework.homeworkDone
            ? (
                l10n.student_portal_page_homework_done,
                AppBadgeTone.ok,
              )
            : (
                l10n.student_portal_page_homework_missing,
                AppBadgeTone.bad,
              );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                homework.groupName,
                style: Theme.of(context).textTheme.titleSmall,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            AppBadge(label: attLabel),
          ],
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            Expanded(
              child: Text(
                _dateOnly(homework.date),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.muted,
                    ),
              ),
            ),
            AppBadge(label: hwLabel, tone: hwTone),
          ],
        ),
      ],
    );
  }
}

/// صف درجة طالب: العنوان + شارة النسبة + التاريخ ونوع التقييم + الدرجة.
class _StudentGradeRow extends StatelessWidget {
  const _StudentGradeRow({required this.grade});

  final StudentPortalGrade grade;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final pct = grade.maxScore > 0
        ? (grade.score / grade.maxScore * 100).round()
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                grade.title,
                style: Theme.of(context).textTheme.titleSmall,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (pct != null)
              AppBadge(
                label: '$pct%',
                tone: pct >= 50 ? AppBadgeTone.ok : AppBadgeTone.bad,
              ),
          ],
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            Expanded(
              child: Text(
                '${_dateOnly(grade.date)} · ${_gradeTypeLabel(l10n, grade.type)}'
                '${grade.source == 'online_exam' ? l10n.student_portal_page_grade_online_suffix : ''}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.muted,
                    ),
              ),
            ),
            Text(
              l10n.student_portal_page_score_of(
                formatAmount(grade.maxScore),
                formatAmount(grade.score),
              ),
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ],
        ),
      ],
    );
  }
}

/// صف نتيجة امتحان إلكتروني: العنوان + شارة النسبة + المحاولة + الدرجة.
class _StudentExamResultRow extends StatelessWidget {
  const _StudentExamResultRow({required this.result});

  final StudentPortalExamResult result;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final pct = result.pct.round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                result.title,
                style: Theme.of(context).textTheme.titleSmall,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            AppBadge(
              label: '$pct%',
              tone: pct >= 50 ? AppBadgeTone.ok : AppBadgeTone.bad,
            ),
          ],
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.student_portal_page_exam_attempt_line(
                  result.attemptNo.toString(),
                  _dateOnly(result.submittedAt),
                ) +
                    (result.scorePosted
                        ? l10n.student_portal_page_exam_posted_suffix
                        : ''),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.muted,
                    ),
              ),
            ),
            Text(
              l10n.student_portal_page_score_of(
                formatAmount(result.maxScore),
                formatAmount(result.score),
              ),
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ],
        ),
      ],
    );
  }
}

/// صف فاتورة طالب: الشهر والمجموعة + شارة خالصة/المتبقي + الإجمالي.
class _StudentInvoiceRow extends StatelessWidget {
  const _StudentInvoiceRow({required this.invoice});

  final StudentPortalInvoice invoice;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    // D144: الشارة من الدالة النقية — «خالصة» بدفعة فعلية فقط.
    final badge = studentPortalInvoiceBadge(invoice);
    final (label, tone) = switch (badge) {
      StudentPortalInvoiceBadge.voided => (
          l10n.student_portal_page_invoice_voided,
          AppBadgeTone.neutral,
        ),
      StudentPortalInvoiceBadge.paid => (
          l10n.student_portal_page_invoice_paid,
          AppBadgeTone.ok,
        ),
      StudentPortalInvoiceBadge.nothingDue => (
          l10n.student_portal_page_invoice_no_amount,
          AppBadgeTone.neutral,
        ),
      StudentPortalInvoiceBadge.remaining => (
          '${l10n.invoices_remaining} ${formatAmount(invoice.balance)}',
          AppBadgeTone.bad,
        ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${_periodLabel(l10n, invoice.periodMonth)} — ${invoice.groupName}',
                style: Theme.of(context).textTheme.titleSmall,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            AppBadge(label: label, tone: tone),
          ],
        ),
        // الملغاة والصفرية بلا سطر مال (D144) — أرقامهما لا تُقرأ خالصة.
        if (badge != StudentPortalInvoiceBadge.voided &&
            badge != StudentPortalInvoiceBadge.nothingDue) ...[
          const SizedBox(height: 2),
          Text(
            l10n.student_portal_page_invoice_line(
              formatAmount(invoice.paid),
              formatAmount(invoice.total),
            ),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colors.muted,
                ),
          ),
        ],
      ],
    );
  }
}

/// صف دفعة أخيرة: المبلغ والطريقة + التاريخ ورقم الإيصال.
class _StudentPaymentRow extends StatelessWidget {
  const _StudentPaymentRow({required this.payment});

  final StudentPortalPayment payment;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${formatAmount(payment.amount)} · ${_methodLabel(l10n, payment.method)}',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 2),
        Text(
          '${_dateOnly(payment.paidOn)} · ${payment.receiptNo}',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colors.muted,
              ),
        ),
      ],
    );
  }
}

/// بطاقة الحساب: تعيين كلمة سر من رابط (claim) أو إدارة جلسة قائمة.
class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.data, required this.provider});

  final PortalModeData data;
  final NotifierFamilyProvider<PortalModeViewModel, UiState<PortalModeData>, PortalModeArgs>
      provider;

  @override
  Widget build(BuildContext context) {
    if (data.hasSession) return _SessionCard(data: data, provider: provider);
    if (data.rawToken != null &&
        data.step == PortalModeStep.overview &&
        !data.justClaimed) {
      return _ClaimCard(data: data, provider: provider);
    }
    if (data.justClaimed) {
      final l10n = AppLocalizations.of(context);
      return AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.portal_claim_done_title,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              l10n.portal_claim_done(
                data.claimedUsername ?? '',
              ),
            ),
            const SizedBox(height: 8),
            Text(
              data.claimLinkClosed
                  ? l10n.portal_claim_link_done
                  : l10n.portal_claim_link_still_valid,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: context.appColors.muted,
                  ),
            ),
          ],
        ),
      );
    }
    return const SizedBox.shrink();
  }
}

/// بطاقة تعيين كلمة السر من رابط (claim) — تستهلك الرابط (0056).
class _ClaimCard extends ConsumerStatefulWidget {
  const _ClaimCard({required this.data, required this.provider});

  final PortalModeData data;
  final NotifierFamilyProvider<PortalModeViewModel, UiState<PortalModeData>, PortalModeArgs>
      provider;

  @override
  ConsumerState<_ClaimCard> createState() => _ClaimCardState();
}

class _ClaimCardState extends ConsumerState<_ClaimCard> {
  final _password = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(widget.provider.notifier).claim(_password.text);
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
    final guardian = widget.data.role == PortalAccountRole.guardian;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.portal_claim_title,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            l10n.portal_claim_intro,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: context.appColors.muted,
                ),
          ),
          const SizedBox(height: 12),
          AppField(
            label: l10n.portal_claim_password_label,
            child: TextField(
              controller: _password,
              obscureText: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            FieldError(message: _error!),
          ],
          const SizedBox(height: 12),
          AppButton(
            label: _busy ? l10n.portal_claim_saving : l10n.portal_claim_submit,
            onPressed: _busy || _password.text.isEmpty ? null : _submit,
          ),
          const SizedBox(height: 8),
          Text(
            guardian
                ? l10n.portal_claim_login_name_hint_guardian
                : l10n.portal_claim_login_name_hint,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: context.appColors.muted,
                ),
          ),
        ],
      ),
    );
  }
}

/// بطاقة إدارة الجلسة: تغيير كلمة السر + خروج.
class _SessionCard extends ConsumerStatefulWidget {
  const _SessionCard({required this.data, required this.provider});

  final PortalModeData data;
  final NotifierFamilyProvider<PortalModeViewModel, UiState<PortalModeData>, PortalModeArgs>
      provider;

  @override
  ConsumerState<_SessionCard> createState() => _SessionCardState();
}

class _SessionCardState extends ConsumerState<_SessionCard> {
  final _oldPassword = TextEditingController();
  final _newPassword = TextEditingController();
  String? _error;
  bool _busy = false;
  bool _changed = false;

  @override
  void dispose() {
    _oldPassword.dispose();
    _newPassword.dispose();
    super.dispose();
  }

  Future<void> _change() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _changed = false;
    });
    try {
      await ref.read(widget.provider.notifier).changePassword(
            _oldPassword.text,
            _newPassword.text,
          );
      if (mounted) {
        setState(() {
          _changed = true;
          _oldPassword.clear();
          _newPassword.clear();
        });
      }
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
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.portal_session_title,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          AppField(
            label: l10n.portal_session_old_pw,
            child: TextField(
              controller: _oldPassword,
              obscureText: true,
              textInputAction: TextInputAction.next,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(),
            ),
          ),
          const SizedBox(height: 12),
          AppField(
            label: l10n.portal_session_new_pw,
            child: TextField(
              controller: _newPassword,
              obscureText: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _change(),
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            FieldError(message: _error!),
          ],
          if (_changed) ...[
            const SizedBox(height: 8),
            Text(
              l10n.portal_session_changed,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: context.appColors.okText,
                  ),
            ),
          ],
          const SizedBox(height: 12),
          AppButton(
            label: _busy
                ? l10n.portal_session_changing
                : l10n.portal_session_change_submit,
            onPressed: _busy ||
                    _oldPassword.text.isEmpty ||
                    _newPassword.text.isEmpty
                ? null
                : _change,
          ),
          const SizedBox(height: 8),
          AppButton(
            variant: AppButtonVariant.danger,
            label: l10n.portal_session_logout,
            onPressed: () => ref.read(widget.provider.notifier).logout(),
          ),
        ],
      ),
    );
  }
}
