import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/data/supabase_service.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/finance/domain/models/invoice.dart';
import 'package:mister/features/finance/domain/models/payment.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/settings/domain/models/teacher_settings.dart';

/// حالة تفاصيل الفاتورة — F3-T15: البنود والدفعات من الريبو،
/// والرصيد من الـview فقط، وبيانات الهوية/خط الطباعة من الإعدادات
/// (ترويسة المستندات المطبوعة + استهلاك خط الطباعة فعليًا).
class InvoiceDetailState {
  const InvoiceDetailState({
    this.loading = true,
    this.isOwner = false,
    this.error,
    this.invoice,
    this.lines = const [],
    this.payments = const [],
    this.brandTitle = '',
    this.teacherId = '',
    this.isAttendedBilling = false,
    this.logoUrl,
    this.accentHex,
    this.printFontKey,
  });

  final bool loading;
  final bool isOwner;
  final AppError? error;

  /// null بعد اكتمال التحميل = الفاتورة غير موجودة (حالة مصممة).
  final InvoiceListItem? invoice;
  final List<InvoiceLine> lines;
  final List<Payment> payments;

  /// اسم السنتر التجاري أو اسم المدرس — ترويسة المستندات.
  final String brandTitle;
  final String teacherId;

  /// مجموعة «حسب الحضور» — زر تسوية الحضور يظهر لها فقط (الويب).
  final bool isAttendedBilling;

  /// الرابط العام للشعار المرفوع (null = شعار التطبيق).
  final String? logoUrl;
  final String? accentHex;
  final String? printFontKey;

  InvoiceDetailState copyWith({
    bool? loading,
    bool? isOwner,
    AppError? error,
    bool clearError = false,
    InvoiceListItem? invoice,
    List<InvoiceLine>? lines,
    List<Payment>? payments,
    String? brandTitle,
    String? teacherId,
    bool? isAttendedBilling,
    String? logoUrl,
    String? accentHex,
    String? printFontKey,
  }) =>
      InvoiceDetailState(
        loading: loading ?? this.loading,
        isOwner: isOwner ?? this.isOwner,
        error: clearError ? null : (error ?? this.error),
        invoice: invoice ?? this.invoice,
        lines: lines ?? this.lines,
        payments: payments ?? this.payments,
        brandTitle: brandTitle ?? this.brandTitle,
        teacherId: teacherId ?? this.teacherId,
        isAttendedBilling: isAttendedBilling ?? this.isAttendedBilling,
        logoUrl: logoUrl ?? this.logoUrl,
        accentHex: accentHex ?? this.accentHex,
        printFontKey: printFontKey ?? this.printFontKey,
      );
}

class InvoiceDetailViewModel
    extends FamilyNotifier<InvoiceDetailState, String> {
  String get invoiceId => arg;

  @override
  InvoiceDetailState build(String arg) {
    Future.microtask(load);
    return const InvoiceDetailState();
  }

  Future<void> load() async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      final workspace =
          await ref.read(teacherRepositoryProvider).currentWorkspace();
      final uid = ref.read(authGatewayProvider).currentUserId;
      final isOwner = uid != null && workspace.ownerUserId == uid;
      if (!isOwner) {
        state = state.copyWith(loading: false, isOwner: false);
        return;
      }
      final repo = ref.read(invoicesRepositoryProvider);
      // قائمة المدرس تحمل صف الفاتورة كاملًا (الرصيد + أسماء العرض)
      // — نفس مصدر شاشة القائمة؛ والتفاصيل تجلب البنود والدفعات.
      final all = await repo.list(teacherId);
      InvoiceListItem? invoice;
      for (final item in all) {
        if (item.invoiceId == invoiceId) invoice = item;
      }
      if (invoice == null) {
        state = state.copyWith(loading: false, isOwner: true);
        return;
      }
      var isAttendedBilling = false;
      if (invoice.groupId != null) {
        try {
          final group = await ref
              .read(groupsRepositoryProvider)
              .get(teacherId, invoice.groupId!);
          isAttendedBilling =
              group?.billingType == BillingType.perSessionAttended;
        } catch (_) {
          // سقوط مصمم: زر التسوية يختفي فقط.
        }
      }
      final lines = await repo.lines(teacherId, invoiceId);
      final payments = await repo.payments(teacherId, invoiceId);
      // الهوية وخط الطباعة من الإعدادات — فشلها لا يكسر التفاصيل:
      // الترويسة تسقط لاسم المدرس والخط الافتراضي.
      var brandTitle = workspace.displayName;
      String? logoUrl;
      String? accentHex;
      String? printFontKey;
      try {
        final settings =
            await ref.read(settingsRepositoryProvider).get(teacherId);
        if (settings.brandName != null && settings.brandName!.isNotEmpty) {
          brandTitle = settings.brandName!;
        }
        logoUrl = brandLogoPublicUrl(
          AppConfig.supabaseUrl,
          settings.brandLogoPath,
        );
        accentHex = settings.brandAccent;
        printFontKey = settings.printFont;
      } catch (_) {
        // سقوط مصمم: بلا هوية مخصصة في المستندات.
      }
      state = state.copyWith(
        loading: false,
        isOwner: true,
        invoice: invoice,
        lines: lines,
        payments: payments,
        brandTitle: brandTitle,
        teacherId: teacherId,
        isAttendedBilling: isAttendedBilling,
        logoUrl: logoUrl,
        accentHex: accentHex,
        printFontKey: printFontKey,
      );
    } on AppError catch (e) {
      state = state.copyWith(loading: false, error: e);
    } catch (_) {
      state = state.copyWith(loading: false, error: AppError.unknown());
    }
  }
}

final invoiceDetailViewModelProvider = NotifierProvider.family<
    InvoiceDetailViewModel, InvoiceDetailState, String>(
  InvoiceDetailViewModel.new,
);
