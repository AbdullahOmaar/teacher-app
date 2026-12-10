// شاشة وضع البوابات — عقود v2.1 §8-5 (مرآة PortalPage.tsx /
// StudentPortalPage.tsx في الويب). آلة الحالات في PortalModeViewModel؛
// الـView رفيع: يعرض الخطوة الحالية فقط. لا Supabase مباشر.
// Push/FCM خارج النطاق (متوقف بقرار المالك) — بلا واجهة اشتراك.
// اختيار ملف إثبات الدفع بلا image_picker — الصف مصمم «قريبًا».
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/data/now_provider.dart';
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
import 'package:mister/features/portal/domain/models/portal.dart';
import 'package:mister/features/portal/domain/portal_calendar.dart';
import 'package:mister/features/portal/domain/portal_helpers.dart';
import 'package:mister/features/portal/ui/portal_access_widgets.dart';
import 'package:mister/features/portal/ui/portal_mode_view_model.dart';
import 'package:mister/l10n/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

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
            message: localizeAppError(l10n, error),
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
  final NotifierFamilyProvider<PortalModeViewModel, UiState<PortalModeData>,
      PortalModeArgs> provider;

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
      PortalModeStep.centrePicker => SingleChildScrollView(
          padding: const EdgeInsetsDirectional.only(
            start: 16,
            end: 16,
            top: 16,
            bottom: 32,
          ),
          child: AppCard(
            child: PortalCentrePicker(
              choices: data.choices,
              onChoose: (accountId) =>
                  ref.read(provider.notifier).chooseCentre(accountId),
              onBack: () => ref.read(provider.notifier).backToLogin(),
            ),
          ),
        ),
      PortalModeStep.picker => _StudentPicker(data: data, provider: provider),
      PortalModeStep.message => _PortalMessage(data: data),
      PortalModeStep.overview =>
        _OverviewScroll(data: data, provider: provider),
    };
  }
}

/// بطاقة الدخول بحساب (اسم دخول + كلمة سر) — مرآة PortalLoginForm.
class _LoginCard extends ConsumerWidget {
  const _LoginCard({required this.data, required this.provider});

  final PortalModeData data;
  final NotifierFamilyProvider<PortalModeViewModel, UiState<PortalModeData>,
      PortalModeArgs> provider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final guardian = data.role == PortalAccountRole.guardian;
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
          PortalLoginFormFields(
            usernameLabel: guardian
                ? l10n.portal_login_username_guardian
                : l10n.portal_login_username_code,
            usernamePlaceholder: guardian
                ? l10n.portal_login_username_guardian_placeholder
                : l10n.portal_login_username_code_placeholder,
            onSubmit: (username, password) =>
                ref.read(provider.notifier).login(username, password),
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
  final NotifierFamilyProvider<PortalModeViewModel, UiState<PortalModeData>,
      PortalModeArgs> provider;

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

/// رسالة مصممة بلا بيانات: رابط ناقص / حساب بلا طلاب (مرآة PortalMessage).
class _PortalMessage extends StatelessWidget {
  const _PortalMessage({required this.data});

  final PortalModeData data;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return switch (data.message) {
      PortalModeMessage.incompleteLink => EmptyState(
          icon: Icons.link_off,
          title: l10n.portal_page_incomplete_link_title,
          hint: l10n.portal_page_incomplete_link_hint,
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
  final NotifierFamilyProvider<PortalModeViewModel, UiState<PortalModeData>,
      PortalModeArgs> provider;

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
          _BrandHeader(data: data),
          if (data.role == PortalAccountRole.guardian &&
              data.guardianOverview != null)
            _GuardianOverview(data: data, provider: provider)
          else if (data.role == PortalAccountRole.student &&
              data.studentOverview != null)
            _StudentOverview(data: data),
          // بطاقة حساب الطالب في آخر الصفحة كما الويب؛ ولي الأمر
          // بطاقته بعد البانر مباشرة داخل نظرة ولي الأمر.
          if (data.role == PortalAccountRole.student) ...[
            const SizedBox(height: 24),
            _AccountCard(data: data, provider: provider),
          ],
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

/// هوية المركز البيضاء أعلى النظرة (PublicPageShell في الويب): شعار
/// السنتر واسمه والعنوان الفرعي — تظهر فقط عند وجود اسم في الهوية.
class _BrandHeader extends StatelessWidget {
  const _BrandHeader({required this.data});

  final PortalModeData data;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final brand = data.guardianOverview?.brand ?? data.studentOverview?.brand;
    final name = brand?.name;
    if (name == null || name.isEmpty) return const SizedBox.shrink();
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          if (brand?.logoUrl != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.network(
                brand!.logoUrl!,
                width: 44,
                height: 44,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  name,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text(
                  data.role == PortalAccountRole.guardian
                      ? l10n.portal_page_shell_subtitle
                      : l10n.student_portal_page_title,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: colors.muted,
                      ),
                ),
              ],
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
  return rate == rate.truncateToDouble() ? '${rate.toInt()}%' : '$rate%';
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
  final NotifierFamilyProvider<PortalModeViewModel, UiState<PortalModeData>,
      PortalModeArgs> provider;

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
        // بطاقة الحساب بعد البانر ومبدّل الأبناء مباشرة (بند مالك
        // 2026-12-01 في الويب — قسم كلمة السر واضح فوق، لا مدفون).
        const SizedBox(height: 16),
        _AccountCard(data: data, provider: provider),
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
        // الدرجات والحضور يعرضان حالة الفراغ المصممة كالويب؛
        // الملاحظات وحدها تختفي عند الفراغ (شرط الويب حرفيًا).
        if (sections[GuardianSectionKey.scores] ?? true) ...[
          const SizedBox(height: 16),
          _GuardianScoresSection(scores: overview.latestScores),
        ],
        if (sections[GuardianSectionKey.notes] ??
            true && overview.notes.isNotEmpty) ...[
          const SizedBox(height: 16),
          _GuardianNotesSection(notes: overview.notes),
        ],
        if (sections[GuardianSectionKey.attendance] ?? true) ...[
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
  final NotifierFamilyProvider<PortalModeViewModel, UiState<PortalModeData>,
      PortalModeArgs> provider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final notifs = data.notifications;
    if (notifs == null) {
      // عزل فشل القسم: رسالة الخطأ المصممة داخل القسم وحده،
      // وباقي النظرة يعمل (مرآة notifQ.isError في الويب).
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionTitle(title: l10n.portal_page_notif_title),
          const SizedBox(height: 8),
          AppCard(
            child: Text(
              data.notificationsFailed
                  ? l10n.portal_page_notif_error
                  : l10n.portal_page_notif_loading,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: context.appColors.muted,
                  ),
            ),
          ),
        ],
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
                await ref.read(provider.notifier).markAllNotificationsRead();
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

/// قسم إثبات الدفع: النموذج (ملف «قريبًا» — بلا image_picker) + السجل.
class _ProofSection extends ConsumerStatefulWidget {
  const _ProofSection({required this.data, required this.provider});

  final PortalModeData data;
  final NotifierFamilyProvider<PortalModeViewModel, UiState<PortalModeData>,
      PortalModeArgs> provider;

  @override
  ConsumerState<_ProofSection> createState() => _ProofSectionState();
}

class _ProofSectionState extends ConsumerState<_ProofSection> {
  late final TextEditingController _amount;
  PaymentMethod _method = PaymentMethod.vodafoneCash;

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
              Container(
                padding: const EdgeInsets.symmetric(
                  vertical: 14,
                  horizontal: 12,
                ),
                decoration: BoxDecoration(
                  border: Border.all(color: colors.border),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(Icons.image, color: colors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.portal_page_proof_choose_file,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                    AppBadge(
                      label: l10n.students_detail_coming_soon_title,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              AppButton(
                label: l10n.portal_page_proof_submit,
                // بلا اختيار ملف (image_picker خارج النطاق) — الزر معطّل
                // قصدًا حتى لا يوهم بإرسال بلا لقطة (مرآة الويب: !file).
                onPressed: null,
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

/// روابط ملازم مجموعة — شرائح قابلة للضغط تفتح الرابط الآمن فقط
/// (safeExternalUrl: http/https؛ غيره لا يُعرض أصلًا كما الويب).
class _GroupLinks extends StatelessWidget {
  const _GroupLinks({required this.links});

  final List<String> links;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final safe = [
      for (final link in links)
        if (safeExternalUrl(link) != null) safeExternalUrl(link)!,
    ];
    if (safe.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final href in safe)
            InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () => launchUrl(
                Uri.parse(href),
                mode: LaunchMode.externalApplication,
              ),
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsetsDirectional.only(
                  start: 12,
                  end: 12,
                  top: 8,
                  bottom: 8,
                ),
                decoration: BoxDecoration(
                  color: colors.soft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.link, size: 16, color: colors.primary),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        href,
                        textDirection: TextDirection.ltr,
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: colors.primary,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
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
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        ..._groupSlotLines(
                          context,
                          groups[i],
                          studentStyle: false,
                        ),
                        _GroupLinks(links: groups[i].links),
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

/// بطاقة فراغ قسم بوابة (PortalEmptyNote في الويب بلا سطر جديد).
class _PortalEmptyNote extends StatelessWidget {
  const _PortalEmptyNote({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: context.appColors.muted,
            ),
      ),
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
    if (scores.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionTitle(title: l10n.portal_page_scores_title),
          const SizedBox(height: 8),
          _PortalEmptyNote(text: l10n.portal_page_no_scores),
        ],
      );
    }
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
                              style: Theme.of(context).textTheme.titleSmall,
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
    if (rows.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionTitle(title: l10n.portal_page_attendance_title),
          const SizedBox(height: 8),
          _PortalEmptyNote(text: l10n.portal_page_no_attendance),
        ],
      );
    }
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
    final showContent = sections[StudentSectionKey.content] ?? true;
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
              if (showHomework || showMoney) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (showHomework)
                      Expanded(
                        child: _KpiCell(
                          label: l10n.student_portal_page_attendance_rate_label,
                          child: overview.attendanceRate == null
                              ? Text(
                                  l10n.student_portal_page_no_sessions_yet,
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
                                        color: overview.attendanceRate! >= 80
                                            ? colors.okText
                                            : colors.warnText,
                                      ),
                                ),
                        ),
                      ),
                    if (showMoney)
                      Expanded(
                        child: _KpiCell(
                          label: l10n.student_portal_page_balance_due_label,
                          child: overview.balance > 0
                              ? Text(
                                  formatAmount(overview.balance),
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleLarge
                                      ?.copyWith(color: colors.badText),
                                )
                              : overview.invoices.isEmpty
                                  ? Text(
                                      l10n.student_portal_page_no_invoices,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge
                                          ?.copyWith(color: colors.muted),
                                    )
                                  : Text(
                                      l10n.student_portal_page_paid_label,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge
                                          ?.copyWith(color: colors.okText),
                                    ),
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
            _PortalEmptyNote(
              text: l10n.student_portal_page_upcoming_empty,
            )
          else
            _UpcomingSessionsCalendar(
              sessions: overview.upcomingSessions,
            ),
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
                          Text(
                            overview.groups[i].name,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          ..._groupSlotLines(
                            context,
                            overview.groups[i],
                            studentStyle: true,
                          ),
                          _GroupLinks(links: overview.groups[i].links),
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
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      Text(
                        l10n.student_portal_page_homework_count(
                          // العدّادان double في الموديل (من JSON الويب) —
                          // toString() يرندر «2.0»؛ العدد صحيح دائمًا.
                          overview.homeworkMarked.toStringAsFixed(0),
                          overview.homeworkSubmitted.toStringAsFixed(0),
                        ),
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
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
                      widthFactor:
                          overview.homeworkSubmitted / overview.homeworkMarked,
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
        // محتوى المدرس المنشور (0133) — آخر أقسام الويب قبل بطاقة الحساب.
        if (showContent) ...[
          const SizedBox(height: 16),
          _SectionTitle(
            title: l10n.student_portal_page_content_title,
          ),
          const SizedBox(height: 8),
          if (overview.content.isEmpty)
            _PortalEmptyNote(
              text: l10n.student_portal_page_content_empty,
            )
          else ...[
            for (final item in overview.content.courses) ...[
              _ContentItemCard(item: item),
              const SizedBox(height: 8),
            ],
            for (final item in overview.content.playlists) ...[
              _ContentItemCard(item: item),
              const SizedBox(height: 8),
            ],
          ],
        ],
      ],
    );
  }
}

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
          selected,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        if (daySessions.isEmpty)
          _PortalEmptyNote(text: l10n.student_portal_cal_no_sessions_day)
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

/// بطاقة عنصر محتوى (ContentItemCard في الويب): عنوان ووصف؛ بدروس
/// يفتح مشغّل الكورس، وبلا دروس زر يفتح الوسيط الخارجي الآمن.
class _ContentItemCard extends StatelessWidget {
  const _ContentItemCard({required this.item});

  final PortalContentItem item;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final hasLessons = item.lessons.isNotEmpty;
    final total = hasLessons ? totalDurationLabel(item.lessons) : null;
    final safeUrl = safeExternalUrl(item.externalUrl);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            item.title,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (item.description != null && item.description!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              item.description!,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: colors.muted,
                  ),
            ),
          ],
          const SizedBox(height: 12),
          if (hasLessons) ...[
            Text(
              l10n.profile_course_lessons_count(item.lessons.length) +
                  (total != null ? ' · $total' : ''),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: colors.muted,
                  ),
            ),
            const SizedBox(height: 8),
            AppButton(
              variant: AppButtonVariant.soft,
              label: l10n.profile_course_open,
              onPressed: () => _openCourseSheet(context, item),
            ),
          ] else if (safeUrl != null)
            AppButton(
              variant: AppButtonVariant.soft,
              label: l10n.profile_course_open,
              onPressed: () => launchUrl(
                Uri.parse(safeUrl),
                mode: LaunchMode.externalApplication,
              ),
            ),
        ],
      ),
    );
  }
}

/// مشغّل الكورس (CourseSheet في الويب): قائمة الدروس المنشورة —
/// الدرس يفتح رابطه الخارجي الآمن، والمقال يعرض نصه.
void _openCourseSheet(BuildContext context, PortalContentItem item) {
  final l10n = AppLocalizations.of(context);
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) {
      final colors = sheetContext.appColors;
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsetsDirectional.only(
            start: 16,
            end: 16,
            top: 16,
            bottom: 32,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                item.title,
                style: Theme.of(sheetContext).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              for (final lesson in item.lessons) ...[
                AppCard(
                  padding: EdgeInsets.zero,
                  onTap: () {
                    if (lesson.kind == 'article') {
                      showDialog<void>(
                        context: sheetContext,
                        builder: (dialogContext) => AlertDialog(
                          title: Text(lesson.title),
                          content: SingleChildScrollView(
                            child: Text(lesson.body ?? ''),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () =>
                                  Navigator.of(dialogContext).pop(),
                              child: Text(l10n.shell_back),
                            ),
                          ],
                        ),
                      );
                      return;
                    }
                    final href = lesson.externalUrl == null
                        ? null
                        : safeExternalUrl(lesson.externalUrl!);
                    if (href != null) {
                      launchUrl(
                        Uri.parse(href),
                        mode: LaunchMode.externalApplication,
                      );
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: 14,
                      end: 14,
                      top: 12,
                      bottom: 12,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          switch (lesson.kind) {
                            'pdf' => Icons.picture_as_pdf,
                            'article' => Icons.article,
                            _ => Icons.play_circle,
                          },
                          size: 20,
                          color: colors.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                lesson.title,
                                style:
                                    Theme.of(sheetContext).textTheme.titleSmall,
                              ),
                              Text(
                                switch (lesson.kind) {
                                      'pdf' => l10n.profile_lesson_kind_pdf,
                                      'article' =>
                                        l10n.profile_lesson_kind_article,
                                      _ => l10n.profile_lesson_kind_video,
                                    } +
                                    (lesson.durationLabel != null
                                        ? ' · ${lesson.durationLabel}'
                                        : ''),
                                style: Theme.of(sheetContext)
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
                ),
                const SizedBox(height: 8),
              ],
            ],
          ),
        ),
      );
    },
  );
}

/// صف واجب طالب: اسم المجموعة + شارة الحضور + التاريخ + شارة الواجب.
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
            AppBadge(
              label: invoice.isPaid
                  ? l10n.student_portal_page_invoice_paid
                  : '${l10n.invoices_remaining} ${formatAmount(invoice.balance)}',
              tone: invoice.isPaid ? AppBadgeTone.ok : AppBadgeTone.bad,
            ),
          ],
        ),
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
  final NotifierFamilyProvider<PortalModeViewModel, UiState<PortalModeData>,
      PortalModeArgs> provider;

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
  final NotifierFamilyProvider<PortalModeViewModel, UiState<PortalModeData>,
      PortalModeArgs> provider;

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
    // تحقق حي بحدود الخادم 6..72 كما الويب: الرسالة أثناء الكتابة
    // وزر الحفظ معطّل حتى تصح.
    final problem =
        _password.text.isEmpty ? null : portalPasswordProblem(_password.text);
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
          if (problem != null) ...[
            const SizedBox(height: 8),
            FieldError(message: l10n.portal_account_password_problem),
          ],
          if (_error != null) ...[
            const SizedBox(height: 8),
            FieldError(message: _error!),
          ],
          const SizedBox(height: 12),
          AppButton(
            label: _busy ? l10n.portal_claim_saving : l10n.portal_claim_submit,
            onPressed: _busy || _password.text.isEmpty || problem != null
                ? null
                : _submit,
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
  final NotifierFamilyProvider<PortalModeViewModel, UiState<PortalModeData>,
      PortalModeArgs> provider;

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
    // تحقق حي لكلمة السر الجديدة بحدود 6..72 كما الويب.
    final problem = _newPassword.text.isEmpty
        ? null
        : portalPasswordProblem(_newPassword.text);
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
          if (problem != null) ...[
            const SizedBox(height: 8),
            FieldError(message: l10n.portal_account_password_problem),
          ],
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
                    _newPassword.text.isEmpty ||
                    problem != null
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
