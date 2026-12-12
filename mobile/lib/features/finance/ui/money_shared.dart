// مشتركات شاشات المال الأربع — بوابة المالك (مرآة MoneyGate في
// الويب: المالية محجوبة عن المساعد، RLS تمنع القراءة أصلًا
// والواجهة تعرض قفلًا بنفس نمط شاشة الفواتير) + تنسيق المبالغ
// (formatMoney في الويب: فواصل آلاف en-US + عملة من القاموس).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/app_error_l10n.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_badge.dart';
import 'package:mister/core/widgets/app_card.dart';
import 'package:mister/core/ui/format.dart';
import 'package:mister/core/widgets/app_text_field.dart';
import 'package:mister/core/widgets/states.dart';
import 'package:mister/features/finance/domain/money_calc.dart';
import 'package:mister/l10n/app_localizations.dart';

/// مبلغ منسق كما `formatMoney` في الويب: فواصل آلاف، كسور عند
/// الحاجة فقط، وعملة القاموس (`format_money_amount`).
String formatMoneyText(AppLocalizations l10n, double value) {
  final n = value.isFinite ? value : 0.0;
  final negative = n < 0;
  final abs = n.abs();
  final intPart = abs.truncate();
  final frac = abs - intPart;
  var fracText = '';
  if (frac > 0) {
    // numeric(12,2) في المخطط — خانتان كحد أقصى مع قصّ الأصفار.
    final cents = (frac * 100).round();
    if (cents == 100) {
      return formatMoneyText(
        l10n,
        negative ? -(intPart + 1).toDouble() : (intPart + 1).toDouble(),
      );
    }
    fracText = cents % 10 == 0
        ? '.${cents ~/ 10}'
        : '.${cents.toString().padLeft(2, '0')}';
  }
  final digits = intPart.toString();
  final grouped = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) grouped.write(',');
    grouped.write(digits[i]);
  }
  return l10n.format_money_amount('${negative ? '-' : ''}$grouped$fracText');
}

/// تسمية فئة مصروف مخزّنة — القيمة عربية حرفيًا (قيد CHECK)؛
/// العرض مترجم، وغير المعروف يظهر كما هو.
String expenseCategoryLabel(AppLocalizations l10n, String stored) =>
    switch (stored) {
      'إيجار قاعات' => l10n.money_expense_cat_hall_rent,
      'طباعة وتصوير' => l10n.money_expense_cat_printing,
      'رواتب مساعدين' => l10n.money_expense_cat_assistant_salaries,
      'أدوات' => l10n.money_expense_cat_supplies,
      'أخرى' => l10n.money_expense_cat_other,
      _ => stored,
    };

/// رسالة خطأ مبلغ مصممة من نوع الخطأ (AMOUNT_ERROR_KEY في الويب).
String amountErrorText(AppLocalizations l10n, AmountErrorKind kind) =>
    switch (kind) {
      AmountErrorKind.required => l10n.money_amount_required,
      AmountErrorKind.invalid => l10n.money_amount_invalid,
      AmountErrorKind.notPositive => l10n.money_amount_must_be_positive,
      AmountErrorKind.negative => l10n.money_amount_negative,
      AmountErrorKind.tooLarge => l10n.money_amount_too_large,
    };

/// شارة فرق إغلاق: تسمية الحالة + المبلغ بعلامته (diffUi في الويب —
/// المعلومة لا تُنقل باللون وحده).
class DiffBadge extends StatelessWidget {
  const DiffBadge({required this.diff, super.key});

  final double diff;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = diffState(diff);
    final signed = diff > 0.005
        ? '+${formatMoneyText(l10n, diff)}'
        : formatMoneyText(l10n, diff);
    final (label, tone) = switch (state) {
      DiffState.match => (l10n.money_diff_match, AppBadgeTone.ok),
      DiffState.surplus => (l10n.money_diff_surplus, AppBadgeTone.warn),
      DiffState.shortage => (l10n.money_diff_shortage, AppBadgeTone.bad),
    };
    return AppBadge(label: '$label $signed', tone: tone);
  }
}

/// لون نص فرق (DIFF_TEXT_CLS في الويب).
Color diffTextColor(BuildContext context, double diff) {
  final colors = context.appColors;
  return switch (diffState(diff)) {
    DiffState.match => colors.okText,
    DiffState.surplus => colors.warnText,
    DiffState.shortage => colors.badText,
  };
}

/// بطاقة «للمالك فقط» — مرآة MoneyGate في الويب حرفيًا.
class MoneyOwnerOnlyCard extends StatelessWidget {
  const MoneyOwnerOnlyCard({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: AppCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: colors.soft,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.lock_outline,
                  size: 28,
                  color: colors.primary,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                l10n.money_owner_only_title,
                style: Theme.of(context).textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                l10n.money_owner_only_body,
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// نتيجة حلّ بوابة المال: معرّف المدرس + هل هو المالك.
typedef MoneyGateResult = ({String teacherId, bool isOwner});

/// حلّ البوابة كما شاشة الفواتير: مساحة العمل الحالية + مطابقة
/// صاحبها بجلسة المستخدم. غير المالك لا يقرأ أي بيانات مالية.
Future<MoneyGateResult> resolveMoneyGate(Ref ref) async {
  final teacherId = await ref.read(currentTeacherIdProvider.future);
  final workspace =
      await ref.read(teacherRepositoryProvider).currentWorkspace();
  final uid = ref.read(authGatewayProvider).currentUserId;
  return (
    teacherId: teacherId,
    isOwner: uid != null && workspace.ownerUserId == uid,
  );
}

/// قشرة شاشة مال: عنوان + رجوع + جسم بحالات البوابة الموحدة
/// (تحميل/خطأ+إعادة/قفل مالك/محتوى بسحب تحديث).
class MoneyScaffold extends StatelessWidget {
  const MoneyScaffold({
    required this.title,
    required this.loading,
    required this.isOwner,
    required this.error,
    required this.onRetry,
    required this.child,
    super.key,
  });

  final String title;
  final bool loading;
  final bool isOwner;
  final AppError? error;
  final VoidCallback onRetry;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: l10n.shell_back,
          onPressed: () => context.pop(),
        ),
      ),
      body: loading
          ? const LoadingState()
          : error != null
              ? Center(
                  child: ErrorState(
                    message: localizeAppError(l10n, error!),
                    onRetry: onRetry,
                  ),
                )
              : !isOwner
                  ? const MoneyOwnerOnlyCard()
                  : RefreshIndicator(
                      onRefresh: () async => onRetry(),
                      child: child,
                    ),
    );
  }
}

/// تاريخ + وقت محليان لطوابع الإغلاق — مرآة `formatDateTimeAr`
/// في الويب (تاريخ كامل + ساعة/دقيقة بأرقام لاتينية).
String formatMoneyDateTime(AppLocalizations l10n, DateTime value) {
  final local = value.toLocal();
  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  return '${formatFullDate(l10n, local)} $hh:$mm';
}

/// حقل تاريخ موحّد لأوراق المال: زر يعرض التاريخ الكامل ويفتح
/// منتقي تاريخ النظام؛ القيمة دائمًا `YYYY-MM-DD`.
class MoneyDateField extends StatelessWidget {
  const MoneyDateField({
    required this.label,
    required this.value,
    required this.onChanged,
    this.maxDate,
    super.key,
  });

  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final String? maxDate;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    final parsed = DateTime.tryParse(value) ?? DateTime.now();
    return AppField(
      label: label,
      child: OutlinedButton.icon(
        onPressed: () async {
          final max =
              maxDate == null ? DateTime(2100) : DateTime.parse(maxDate!);
          final picked = await showDatePicker(
            context: context,
            initialDate: parsed.isAfter(max) ? max : parsed,
            firstDate: DateTime(2000),
            lastDate: max,
          );
          if (picked != null) onChanged(dateStrOf(picked));
        },
        icon: const Icon(Icons.calendar_month_outlined, size: 20),
        label: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(formatFullDate(l10n, parsed)),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: colors.text,
          side: BorderSide(color: colors.borderInteractive),
          minimumSize: const Size.fromHeight(52),
          alignment: AlignmentDirectional.centerStart,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }
}

/// صف مبلغ بتسمية — المبلغ لا يُقصّ أبدًا (يلتف عند الحاجة).
class MoneyAmountRow extends StatelessWidget {
  const MoneyAmountRow({
    required this.label,
    required this.amount,
    this.bold = false,
    this.amountColor,
    super.key,
  });

  final String label;
  final double amount;
  final bool bold;
  final Color? amountColor;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final style = TextStyle(
      fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
      color: amountColor,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: style)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              formatMoneyText(l10n, amount),
              style: style,
              textAlign: TextAlign.end,
              softWrap: true,
            ),
          ),
        ],
      ),
    );
  }
}
