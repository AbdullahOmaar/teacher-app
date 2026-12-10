import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/plan/domain/models/entitlements.dart';
import 'package:mister/features/plan/domain/models/plan_limits.dart';
import 'package:mister/features/plan/domain/models/subscription.dart';
import 'package:mister/features/plan/domain/models/usage.dart';

/// بيانات عرض شاشة الباقة — مرآة `SubscriptionCard` في الويب
/// (§9-10 v3.4 — F3-T12). لا حساب رصيد في العميل؛ الحدود
/// والاستهلاك من `PlanRepository` فقط.
class PlanData {
  const PlanData({
    required this.isOwner,
    this.subscription,
    required this.limits,
    this.usage,
    required this.anyAtLimit,
    required this.hasOverride,
    this.entitlements,
  });

  /// المالك فقط يرى البطاقة (مرآة `ownerOnly` في `CardPages` —
  /// غير المالك ⇒ حالة «مالك فقط» مصممة بلا أي استدعاء).
  final bool isOwner;

  /// null = بلا باقة ⇒ حالة «لا باقة» مصممة.
  final Subscription? subscription;

  /// الحدود الفعّالة: استحقاقات ثم حدود الاشتراك (مرآة الويب:
  /// `ent.limits ?? sub.limits`).
  final PlanLimits limits;

  /// null = بلا ملخص (تُعرض الحدود وحدها).
  final UsageSummary? usage;

  /// أي بند عند حده (من ملخص الاستخدام فقط).
  final bool anyAtLimit;

  /// تجاوز نشط من إدارة المنصة (سطر «تفعيل خاص»).
  final bool hasOverride;

  /// الاستحقاقات الفعّالة — حالات الفيتشرز (0100) لقسم «مزايا
  /// باقتك» وبطاقة الصفحة الشخصية؛ null ⇒ القسمان مخفيان بأدب
  /// (مرآة الويب: غياب الحمولة يخفي البطاقة لا يرمي خطأ).
  final EffectiveEntitlements? entitlements;
}

/// فيوموديل شاشة الباقة — `UiState<PlanData>` واحدة (عقود §6).
class PlanViewModel extends Notifier<UiState<PlanData>> {
  @override
  UiState<PlanData> build() {
    Future.microtask(load);
    return const UiState.loading();
  }

  Future<void> load() async {
    state = const UiState.loading();
    try {
      final workspace =
          await ref.read(teacherRepositoryProvider).currentWorkspace();
      final uid = ref.read(authGatewayProvider).currentUserId;
      final isOwner = uid != null && workspace.ownerUserId == uid;
      if (!isOwner) {
        // مرآة الويب: الخطافات لا تُفعَّل إلا للمالك؛ غير المالك
        // يرى حالة «مالك فقط» بلا أي استدعاء للباقة.
        state = const UiState.data(
          PlanData(
            isOwner: false,
            limits: PlanLimits(),
            anyAtLimit: false,
            hasOverride: false,
          ),
        );
        return;
      }
      final teacherId = workspace.id;
      final planRepository = ref.read(planRepositoryProvider);
      final subscription =
          await _orNull(() => planRepository.mySubscription(teacherId));
      // الاستحقاقات تُجلب حتى بلا اشتراك: بطاقة الصفحة الشخصية
      // في صفحة الباقة مستقلة عن بطاقة الاشتراك (مرآة PlanPage:
      // SubscriptionCard + ProfileSettingsCard).
      final entitlements =
          await _orNull(() => planRepository.myEntitlements(teacherId));
      if (subscription == null) {
        state = UiState.data(
          PlanData(
            isOwner: true,
            limits: entitlements?.limits ?? const PlanLimits(),
            anyAtLimit: false,
            hasOverride: entitlements?.overridesApplied.isNotEmpty ?? false,
            entitlements: entitlements,
          ),
        );
        return;
      }
      final usage =
          await _orNull(() => planRepository.usageSummary(teacherId));
      final limits = entitlements?.limits ?? subscription.limits;
      final anyAtLimit = usage != null &&
          <UsageEntry>[
            usage.students,
            usage.messagesMonth,
            usage.storageMb,
            usage.teamMembers,
            usage.aiMessagesMonth,
          ].any((entry) => entry.atLimit);
      state = UiState.data(
        PlanData(
          isOwner: true,
          subscription: subscription,
          limits: limits,
          usage: usage,
          anyAtLimit: anyAtLimit,
          hasOverride: entitlements?.overridesApplied.isNotEmpty ?? false,
          entitlements: entitlements,
        ),
      );
    } on AppError catch (e) {
      state = UiState.error(e);
    } catch (_) {
      state = UiState.error(AppError.unknown());
    }
  }

  /// استدعاء واحد متسامح مع غياب السكيما: `common_schema_missing`
  /// (مهاجرة 0058/0059/0062 لم تُطبَّق) ⇒ null فيُخفى البند بأدب
  /// (نمط `ProfileManageViewModel`)؛ باقي الأخطاء تنتشر.
  Future<T?> _orNull<T>(Future<T?> Function() call) async {
    try {
      return await call();
    } on AppError catch (e) {
      if (e.arbKey == 'common_schema_missing') return null;
      rethrow;
    }
  }
}

final planViewModelProvider =
    NotifierProvider<PlanViewModel, UiState<PlanData>>(PlanViewModel.new);
