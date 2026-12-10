import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/data/supabase_service.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/auth/data/teacher_repository.dart';
import 'package:mister/features/enrol/data/enrol_repository.dart';
import 'package:mister/features/enrol/data/enrol_share_service.dart';
import 'package:mister/features/enrol/domain/enrol_models.dart';
import 'package:mister/features/settings/data/settings_repository.dart';

class EnrolState {
  const EnrolState({
    this.status = const UiState.loading(),
    this.rawLink,
    this.centreLink,
    this.centreName,
    this.isOwner = false,
    this.loaded = false,
    this.confirmRegen = false,
    this.copiedLink = false,
    this.copiedCentre = false,
    this.busy = false,
    this.messageKey,
    this.errorKey,
  });

  /// رابط الحجز الحالي (null = لا يوجد رابط بعد).
  final UiState<EnrolmentLink?> status;

  /// الرابط الكامل المعروض دائمًا (بند المالك 27/D3): رابط
  /// الجلسة لو لسه متولّد، وإلا المسترجع من token_plain
  /// المحفوظ للمالك (0111). null إن كان الرابط من ما قبل 0111
  /// بلا رمز محفوظ، أو أصل الويب غير مضبوط في هذا البناء.
  final String? rawLink;

  /// رابط صفحة المركز المشتق من الرابط الكامل (null بلا رابط
  /// كامل معروض).
  final String? centreLink;

  /// اسم المركز للمشاركة: `brand_name` من الإعدادات، وإلا
  /// `display_name` للمدرّس (مرآة `EnrolLinkCard.tsx`).
  final String? centreName;

  /// مالك السنتر فقط يدير الرابط (مرآة `EnrolLinkCard.tsx` —
  /// البطاقة تعيد null لغير المالك).
  final bool isOwner;

  /// اكتمل فحص الملكية.
  final bool loaded;

  /// تأكيد التجديد خطوتين (التجديد يوقف الرابط الحالي فورًا).
  final bool confirmRegen;

  /// حالة «اتنسخ» لزر نسخ الرابط / رابط المركز (مرآة الويب —
  /// الزر نفسه يتغير لا توست).
  final bool copiedLink;
  final bool copiedCentre;

  /// أمر جارٍ (توليد/تجديد/تبديل) — يعطّل الأزرار.
  final bool busy;

  /// مفتاح ARB لرسالة نجاح آخر أمر (الـView تترجمه).
  final String? messageKey;

  /// مفتاح ARB لخطأ آخر أمر (الـView تترجمه).
  final String? errorKey;

  EnrolmentLink? get link => switch (status) {
        UiData(value: final l) => l,
        _ => null,
      };

  /// رابط موجود لكن نصّه غير قابل للعرض (ما قبل 0111 — بصمته
  /// فقط محفوظة): الحالة المصممة تدعو لتجديد واحد (D3).
  bool get hasUnshowableLink =>
      link != null &&
      rawLink == null &&
      (link!.tokenPlain == null || link!.tokenPlain!.isEmpty);

  /// الرمز محفوظ لكن أصل الويب غير مضبوط في هذا البناء فلا
  /// رابط يُبنى — حالة مصممة صادقة، لا ادعاء أن الرابط ظاهر.
  bool get originMissing =>
      link != null &&
      rawLink == null &&
      link!.tokenPlain != null &&
      link!.tokenPlain!.isNotEmpty;

  EnrolState copyWith({
    UiState<EnrolmentLink?>? status,
    String? rawLink,
    bool clearRawLink = false,
    String? centreLink,
    bool clearCentreLink = false,
    String? centreName,
    bool? isOwner,
    bool? loaded,
    bool? confirmRegen,
    bool? copiedLink,
    bool? copiedCentre,
    bool? busy,
    String? messageKey,
    bool clearMessageKey = false,
    String? errorKey,
    bool clearErrorKey = false,
  }) =>
      EnrolState(
        status: status ?? this.status,
        rawLink: clearRawLink ? null : (rawLink ?? this.rawLink),
        centreLink:
            clearCentreLink ? null : (centreLink ?? this.centreLink),
        centreName: centreName ?? this.centreName,
        isOwner: isOwner ?? this.isOwner,
        loaded: loaded ?? this.loaded,
        confirmRegen: confirmRegen ?? this.confirmRegen,
        copiedLink: copiedLink ?? this.copiedLink,
        copiedCentre: copiedCentre ?? this.copiedCentre,
        busy: busy ?? this.busy,
        messageKey: clearMessageKey ? null : (messageKey ?? this.messageKey),
        errorKey: clearErrorKey ? null : (errorKey ?? this.errorKey),
      );
}

/// فيوموديل شاشة إدارة رابط التسجيل/الحجز (F3-T9 — عقود v3.0 §9-7).
///
/// مرآة `EnrolLinkCard.tsx`: تحميل / بلا رابط (زر إنشاء) /
/// رابط (تسمية مفعّل/موقوف + آخر زيارة + مبدّل + صندوق الرابط
/// الخام LTR + نسخ + مشاركة + صندوق رابط المركز + نسخ +
/// تجديد بتأكيد خطوتين). الرابط الكامل ظاهر دائمًا من
/// token_plain المحفوظ (0111 — بند المالك 27/D3)؛ وصف ما قبل
/// 0111 بلا رمز محفوظ يعرض ملاحظة `enrol_card_raw_link_note`
/// الداعية لتجديد واحد، وبعدها يظهر الرابط على طول.
class EnrolViewModel extends Notifier<EnrolState> {
  @override
  EnrolState build() {
    Future.microtask(load);
    return const EnrolState();
  }

  EnrolRepository get _repo => ref.read(enrolRepositoryProvider);
  TeacherRepository get _teachers => ref.read(teacherRepositoryProvider);
  SettingsRepository get _settings => ref.read(settingsRepositoryProvider);
  EnrolShareService get _share => ref.read(enrolShareServiceProvider);

  Future<String> _teacherId() => ref.read(currentTeacherIdProvider.future);

  /// اشتقاق الرابط المعروض + رابط المركز من token_plain
  /// المحفوظ (مرآة `shownLink`/`centreLink` في EnrolLinkCard):
  /// بلا رمز محفوظ أو بلا أصل ويب مضبوط ⇒ null (حالة مصممة).
  ({String? rawLink, String? centreLink}) _deriveLinks(
    EnrolmentLink? link,
  ) {
    final token = link?.tokenPlain;
    final origin = AppConfig.webOrigin;
    if (token == null || token.isEmpty || origin.isEmpty) {
      return (rawLink: null, centreLink: null);
    }
    final shown = buildEnrolLink(origin, token);
    return (rawLink: shown, centreLink: buildCentreLink(shown));
  }

  Future<void> load() async {
    state = state.copyWith(
      status: const UiState.loading(),
      clearMessageKey: true,
      clearErrorKey: true,
    );
    try {
      final teacherId = await _teacherId();
      final workspace = await _teachers.currentWorkspace();
      final gateway = ref.read(authGatewayProvider);
      final uid = gateway.currentUserId;
      final isOwner = uid != null && workspace.ownerUserId == uid;
      final settings = await _settings.get(teacherId);
      final brand = settings.brandName?.trim();
      state = state.copyWith(
        isOwner: isOwner,
        centreName: (brand != null && brand.isNotEmpty)
            ? brand
            : workspace.displayName,
        loaded: true,
      );
      if (!isOwner) {
        state = state.copyWith(status: const UiState.data(null));
        return;
      }
      final link = await _repo.myLink(teacherId);
      final derived = _deriveLinks(link);
      state = state.copyWith(
        status: UiState.data(link),
        rawLink: derived.rawLink,
        clearRawLink: derived.rawLink == null,
        centreLink: derived.centreLink,
        clearCentreLink: derived.centreLink == null,
      );
    } on AppError catch (e) {
      state = state.copyWith(status: UiState.error(e), loaded: true);
    } catch (_) {
      state = state.copyWith(
        status: UiState.error(AppError.unknown()),
        loaded: true,
      );
    }
  }

  /// إنشاء رابط جديد (أو تجديد بعد التأكيد) — الرابط الجديد
  /// يظهر فورًا ويبقى ظاهرًا (token_plain — 0111/D3).
  Future<void> generate({required bool isRegen}) async {
    if (state.busy) return;
    state = state.copyWith(
      busy: true,
      clearMessageKey: true,
      clearErrorKey: true,
    );
    try {
      final teacherId = await _teacherId();
      final generated = await _repo.generateLink(teacherId);
      final link = await _repo.myLink(teacherId);
      state = state.copyWith(
        status: UiState.data(link),
        // رابط الجلسة المتولّد توًا (مرآة rawLink في الويب) —
        // ويطابق المسترجع من token_plain عند إعادة الفتح.
        rawLink: generated.link,
        centreLink: generated.centreLink,
        confirmRegen: false,
        copiedLink: false,
        copiedCentre: false,
        messageKey: isRegen
            ? 'enrol_card_regenerated_toast'
            : 'enrol_card_created_toast',
      );
    } on AppError catch (e) {
      state = state.copyWith(errorKey: e.arbKey);
    } finally {
      state = state.copyWith(busy: false);
    }
  }

  /// تفعيل/إيقاف صفحة الحجز — ثم إعادة التحميل + توست.
  Future<void> setEnabled(bool enabled) async {
    if (state.busy) return;
    state = state.copyWith(
      busy: true,
      clearMessageKey: true,
      clearErrorKey: true,
    );
    try {
      final teacherId = await _teacherId();
      await _repo.setEnabled(teacherId, enabled);
      final link = await _repo.myLink(teacherId);
      final derived = _deriveLinks(link);
      state = state.copyWith(
        status: UiState.data(link),
        rawLink: derived.rawLink ?? state.rawLink,
        centreLink: derived.centreLink ?? state.centreLink,
        messageKey: enabled
            ? 'enrol_card_enabled_toast'
            : 'enrol_card_disabled_toast',
      );
    } on AppError catch (e) {
      state = state.copyWith(errorKey: e.arbKey);
    } finally {
      state = state.copyWith(busy: false);
    }
  }

  /// مشاركة الرابط عبر ورقة المشاركة الأصلية — الإلغاء من
  /// المستخدم بلا أثر؛ الفشل صامت (بلا مفتاح خطأ مخصص في الويب).
  Future<void> share(String text) async {
    await _share.shareText(text);
  }

  /// مشاركة واتساب — النص الجاهز يأتي من الـView (تركيب
  /// `enrol_apiShareCentrePart` + `enrol_apiShareMsg` عبر l10n
  /// بصيغة الويب `enrolShareWaUrl`).
  /// **المدخل مخفي في v1 بأمر مالك** — الدالة باقية للاختبار
  /// وللتفعيل لاحقًا.
  Future<void> shareWhatsApp(String messageText) async {
    await _share.shareText(enrolShareWaUrl(messageText));
  }

  void requestRegen() => state = state.copyWith(confirmRegen: true);
  void cancelRegen() => state = state.copyWith(confirmRegen: false);
  void markCopiedLink() => state = state.copyWith(copiedLink: true);
  void markCopiedCentre() => state = state.copyWith(copiedCentre: true);
}

final enrolViewModelProvider = NotifierProvider<EnrolViewModel, EnrolState>(
  EnrolViewModel.new,
);
