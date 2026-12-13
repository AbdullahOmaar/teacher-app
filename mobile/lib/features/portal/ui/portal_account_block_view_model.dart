// فيوموديل إدارة حساب دخول البوابة جهة المدرس — مرآة
// PortalAccountBlock في accessUi.tsx (3A-385): تعيين/إعادة ضبط
// كلمة السر (اسم الدخول مشتق خادميًا)، حالة الحساب وآخر دخول،
// إيقاف/تفعيل، إبطال كل الجلسات، وإرسال البيانات واتساب بعد
// الحفظ مباشرة. كلمة السر المكتوبة تعيش في الحالة مرة واحدة فقط
// (justSet) ولا تُحفظ في أي تخزين. لا Supabase مباشر — الريبو SSOT.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/portal/domain/models/portal.dart';

/// مدخلات كتلة الحساب — نفس برمترات PortalAccountBlock في الويب.
typedef PortalAccountBlockArgs = ({
  String teacherId,
  PortalAccountRole role,
  String? targetId,
});

/// بيانات كتلة الحساب: الحساب الحالي (إن وجد) + أعلام العمليات +
/// بيانات آخر تعيين ناجح (لإرسالها واتساب مرة واحدة).
class PortalAccountBlockData {
  const PortalAccountBlockData({
    this.account,
    this.saving = false,
    this.togglingActive = false,
    this.revokingSessions = false,
    this.justSetUsername,
    this.justSetPassword,
  });

  final PortalAccount? account;
  final bool saving;
  final bool togglingActive;
  final bool revokingSessions;

  /// اسم دخول آخر تعيين ناجح — يُعرض مع زر واتساب حتى يتغير الإدخال.
  final String? justSetUsername;

  /// كلمة سر آخر تعيين كما كتبها المدرس — ذاكرة فقط، لا تُحفظ.
  final String? justSetPassword;

  PortalAccountBlockData copyWith({
    PortalAccount? account,
    bool clearAccount = false,
    bool? saving,
    bool? togglingActive,
    bool? revokingSessions,
    String? justSetUsername,
    String? justSetPassword,
    bool clearJustSet = false,
  }) =>
      PortalAccountBlockData(
        account: clearAccount ? null : (account ?? this.account),
        saving: saving ?? this.saving,
        togglingActive: togglingActive ?? this.togglingActive,
        revokingSessions: revokingSessions ?? this.revokingSessions,
        justSetUsername:
            clearJustSet ? null : (justSetUsername ?? this.justSetUsername),
        justSetPassword:
            clearJustSet ? null : (justSetPassword ?? this.justSetPassword),
      );
}

/// فيوموديل كتلة الحساب (family بمدخلات الكتلة).
class PortalAccountBlockViewModel extends FamilyNotifier<
    UiState<PortalAccountBlockData>, PortalAccountBlockArgs> {
  @override
  UiState<PortalAccountBlockData> build(PortalAccountBlockArgs arg) {
    Future.microtask(load);
    return const UiState.loading();
  }

  PortalAccountBlockData get _data {
    final current = state;
    return current is UiData<PortalAccountBlockData>
        ? current.value
        : const PortalAccountBlockData();
  }

  /// جلب حسابات المدرس واختيار حساب الهدف — نفس مطابقة الويب:
  /// ولي الأمر بـ guardian_id (وهدف مجهول = لا حساب)، والطالب
  /// بـ student_id. فشل الجلب = حالة خطأ مصممة بإعادة محاولة.
  Future<void> load() async {
    state = const UiState.loading();
    try {
      final accounts =
          await ref.read(portalRepositoryProvider).accounts(arg.teacherId);
      PortalAccount? account;
      for (final a in accounts) {
        final matches = arg.role == PortalAccountRole.guardian
            ? arg.targetId != null && a.guardianId == arg.targetId
            : a.studentId == arg.targetId;
        if (matches) {
          account = a;
          break;
        }
      }
      state = UiState.data(PortalAccountBlockData(account: account));
    } on AppError catch (e) {
      state = UiState.error(e);
    }
  }

  /// تعيين/إعادة ضبط كلمة السر — يعيد true عند النجاح (الواجهة
  /// تمسح الحقل وتعرض بطاقة «جاهزة»)؛ الفشل يعيد الخطأ لتوست عام.
  Future<AppError?> setPassword(String password) async {
    final targetId = arg.targetId;
    if (targetId == null || _data.saving) return null;
    state = UiState.data(_data.copyWith(saving: true, clearJustSet: true));
    try {
      final result = await ref.read(portalRepositoryProvider).upsertAccount(
            arg.teacherId,
            arg.role,
            targetId,
            password,
          );
      state = UiState.data(
        _data.copyWith(
          saving: false,
          justSetUsername: result.username,
          justSetPassword: password,
        ),
      );
      // تحديث بطاقة الحالة (اسم الدخول/آخر دخول) من الخادم — فشله
      // لا يبطل نجاح التعيين ولا يمسح بيانات الإرسال.
      await _refreshAccountKeepingJustSet();
      return null;
    } on AppError catch (e) {
      state = UiState.data(_data.copyWith(saving: false));
      return e;
    }
  }

  Future<void> _refreshAccountKeepingJustSet() async {
    final before = _data;
    try {
      final accounts =
          await ref.read(portalRepositoryProvider).accounts(arg.teacherId);
      PortalAccount? account;
      for (final a in accounts) {
        final matches = arg.role == PortalAccountRole.guardian
            ? arg.targetId != null && a.guardianId == arg.targetId
            : a.studentId == arg.targetId;
        if (matches) {
          account = a;
          break;
        }
      }
      state = UiState.data(
        before.copyWith(account: account, clearAccount: account == null),
      );
    } on AppError {
      // صامت مقصودًا: التعيين نجح أصلًا وبطاقة الحالة تتحدث عند
      // إعادة فتح الشيت — لا خطأ خام ولا إبطال لبيانات الإرسال.
    }
  }

  /// إيقاف/تفعيل الحساب — الفشل يعيد الخطأ لتوست عام كما الويب.
  Future<AppError?> toggleActive() async {
    final account = _data.account;
    if (account == null || _data.togglingActive) return null;
    state = UiState.data(_data.copyWith(togglingActive: true));
    try {
      await ref
          .read(portalRepositoryProvider)
          .setAccountActive(account.id, !account.isActive);
      state = UiState.data(_data.copyWith(togglingActive: false));
      await _refreshAccountKeepingJustSet();
      return null;
    } on AppError catch (e) {
      state = UiState.data(_data.copyWith(togglingActive: false));
      return e;
    }
  }

  /// إبطال كل الجلسات (خروج من كل الأجهزة) — يعيد الخطأ أو null.
  Future<AppError?> revokeSessions() async {
    final account = _data.account;
    if (account == null || _data.revokingSessions) return null;
    state = UiState.data(_data.copyWith(revokingSessions: true));
    try {
      await ref
          .read(portalRepositoryProvider)
          .revokeAccountSessions(account.id);
      state = UiState.data(_data.copyWith(revokingSessions: false));
      return null;
    } on AppError catch (e) {
      state = UiState.data(_data.copyWith(revokingSessions: false));
      return e;
    }
  }

  /// تغيير إدخال كلمة السر يخفي بطاقة «جاهزة» (setJustSet(null) ويب).
  void clearJustSet() {
    if (_data.justSetUsername == null) return;
    state = UiState.data(_data.copyWith(clearJustSet: true));
  }
}

final portalAccountBlockViewModelProvider = NotifierProvider.family<
    PortalAccountBlockViewModel,
    UiState<PortalAccountBlockData>,
    PortalAccountBlockArgs>(PortalAccountBlockViewModel.new);
