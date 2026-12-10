import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/settings/domain/models/teacher_settings.dart';

/// سياق صلاحيات الإعدادات — مرآة `useManagedCentre` في الويب:
/// السنتر المُدار (النشط إن كان مملوكًا وإلا الأساسي) هو هدف
/// قراءة/كتابة نموذج الإعدادات والهوية، و`isOwnerWorkspace`
/// (مالك السنتر النشط) يحكم أسطح المالك فقط (ماسكوت/خط
/// طباعة/ملخص يومي/حذف حساب/باقة/فريق/حجز).
class SettingsAccess {
  const SettingsAccess({
    required this.managedCentreId,
    required this.isOwnerWorkspace,
    required this.ownHandle,
  });

  /// null = بلا سنتر مملوك (مساعد فقط) — نموذج الإعدادات مخفي
  /// كما صفّا «إعدادات التطبيق»/«الهوية» في فهرس الويب.
  final String? managedCentreId;
  final bool isOwnerWorkspace;

  /// اسم مستخدم السنتر المُدار (@handle — 0085) لبطاقة
  /// «اسم مستخدمي»؛ null = لم يُدَّعَ بعد أو بلا سنتر مملوك.
  final String? ownHandle;

  bool get hasManagedCentre => managedCentreId != null;
}

/// حلّ سياق الإعدادات من عقود الهوية القائمة. أي فشل في حلّ
/// الهوية (لا جلسة/لا خادم في وضع الوهمي) يسقط للسلوك السابق:
/// السنتر الحالي مالكًا — فلا تنكسر الشاشة في وضع البيانات
/// الوهمية، وRLS تبقى التفويض الحقيقي خادميًا.
final settingsAccessProvider = FutureProvider<SettingsAccess>((ref) async {
  try {
    final teachers = ref.read(teacherRepositoryProvider);
    final workspace = await teachers.currentWorkspace();
    final uid = ref.read(authGatewayProvider).currentUserId;
    final managed = await teachers.managedCentre();
    return SettingsAccess(
      managedCentreId: managed?.id,
      isOwnerWorkspace: uid != null && workspace.ownerUserId == uid,
      ownHandle: managed?.handle,
    );
  } catch (_) {
    final id = await ref.read(currentTeacherIdProvider.future);
    return SettingsAccess(
      managedCentreId: id,
      isOwnerWorkspace: true,
      ownHandle: null,
    );
  }
});

/// حالة نموذج الإعدادات — قيم الحقول حالة View (controllers)،
/// والفيوموديل يملك: التحميل + أمر الحفظ وحالته (نمط
/// `StudentFormViewModel`).
class SettingsFormState {
  const SettingsFormState({
    this.settings = const UiState.loading(),
    this.saving = false,
    this.saveError,
    this.saved = false,
    this.logoBusy = false,
    this.noticeKey,
    this.noticeError = false,
    this.access,
  });

  /// الإعدادات المحمّلة من الريبو (أو خطأ تحميل inline).
  final UiState<TeacherSettings> settings;

  final bool saving;

  /// مفتاح ARB لخطأ الحفظ — الـView تترجمه عبر `localizeAppError`،
  /// لا نص خام.
  final String? saveError;

  /// true بعد حفظ ناجح (لتوست التأكيد) — تُصفّر عند بدء حفظ جديد.
  final bool saved;

  /// رفع/حذف الشعار جارٍ (F3-T15 — أزرار الشعار تُعطَّل).
  final bool logoBusy;

  /// إشعار عابر لعمليات الشعار/الماسكوت (F3-T15): مفتاح ARB يعرضه
  /// الـView توست مرة واحدة عند تغيّره — نجاحًا أو خطأً
  /// (`noticeError`). العمليات فورية (لا تنتظر حفظ النموذج) كالويب.
  final String? noticeKey;
  final bool noticeError;

  /// سياق الصلاحيات المحلول (null = لم يُحلّ بعد) — الـView
  /// تُبوّب الأقسام عليه مرآة فهرس الويب.
  final SettingsAccess? access;

  SettingsFormState copyWith({
    UiState<TeacherSettings>? settings,
    bool? saving,
    String? saveError,
    bool clearSaveError = false,
    bool? saved,
    bool? logoBusy,
    String? noticeKey,
    bool clearNotice = false,
    bool? noticeError,
    SettingsAccess? access,
  }) =>
      SettingsFormState(
        settings: settings ?? this.settings,
        saving: saving ?? this.saving,
        saveError: clearSaveError ? null : (saveError ?? this.saveError),
        saved: saved ?? this.saved,
        logoBusy: logoBusy ?? this.logoBusy,
        noticeKey: clearNotice ? null : (noticeKey ?? this.noticeKey),
        noticeError: noticeError ?? this.noticeError,
        access: access ?? this.access,
      );
}

/// فيوموديل الإعدادات الكاملة (F2-T4 — عقود v2.2 §8-4).
/// الحفظ: تطبيع ثم تحقق بنفس قواعد الويب (`validateTeacherSettingsInput`)
/// ثم `SettingsRepository.update` ثم إعادة تحميل. و`saveAll` يحفظ
/// الإعدادات + دخول البوابات (عبر `updatePortalAccess` المنفصلة)
/// في دورة حفظ واحدة — توست تأكيد واحد.
class SettingsViewModel extends Notifier<SettingsFormState> {
  @override
  SettingsFormState build() {
    Future.microtask(load);
    return const SettingsFormState();
  }

  /// معرّف السنتر المُدار هدف كل قراءة/كتابة إعدادات (مرآة
  /// `useManagedCentre`) — يُحلّ مرة ويُخزَّن في الحالة.
  Future<SettingsAccess> _access() async {
    final cached = state.access;
    if (cached != null) return cached;
    final access = await ref.read(settingsAccessProvider.future);
    state = state.copyWith(access: access);
    return access;
  }

  Future<String> _managedId() async {
    final access = await _access();
    final id = access.managedCentreId;
    if (id == null) throw AppError.noTeacher();
    return id;
  }

  Future<void> load() async {
    state = state.copyWith(settings: const UiState.loading());
    try {
      final access = await _access();
      final teacherId = access.managedCentreId;
      if (teacherId == null) {
        // مساعد بلا سنتر مملوك: لا نموذج إعدادات (مرآة فهرس
        // الويب) — الـView تعرض المداخل وبطاقة البريد فقط.
        state = state.copyWith(access: access);
        return;
      }
      final settings = await ref.read(settingsRepositoryProvider).get(teacherId);
      state = state.copyWith(settings: UiState.data(settings));
    } on AppError catch (e) {
      state = state.copyWith(settings: UiState.error(e));
    } catch (_) {
      state = state.copyWith(settings: UiState.error(AppError.unknown()));
    }
  }

  Future<void> save(TeacherSettingsInput raw) async {
    state = state.copyWith(
      saving: true,
      clearSaveError: true,
      saved: false,
    );
    try {
      final teacherId = await _managedId();
      final input = raw.normalized();
      final errorKey = validateTeacherSettingsInput(input, teacherId);
      if (errorKey != null) {
        throw AppError(kind: AppErrorKind.validation, arbKey: errorKey);
      }
      await ref.read(settingsRepositoryProvider).update(teacherId, input);
      final settings = await ref.read(settingsRepositoryProvider).get(teacherId);
      state = state.copyWith(
        saving: false,
        settings: UiState.data(settings),
        saved: true,
      );
    } on AppError catch (e) {
      state = state.copyWith(saving: false, saveError: e.arbKey);
    } catch (_) {
      state = state.copyWith(
        saving: false,
        saveError: AppError.unknown().arbKey,
      );
    }
  }
  /// رفع/استبدال الشعار (F3-T15): اختيار من الجهاز ثم رفع فوري
  /// عبر الريبو (لا ينتظر حفظ النموذج — سلوك الويب)، ثم إعادة
  /// تحميل الإعدادات حتى يظهر المسار الجديد. إلغاء الاختيار صامت.
  Future<void> uploadLogo() async {
    if (state.logoBusy) return;
    state = state.copyWith(logoBusy: true, clearNotice: true);
    try {
      final picked = await ref.read(logoImagePickerProvider).pick();
      if (picked == null) {
        state = state.copyWith(logoBusy: false);
        return;
      }
      final teacherId = await _managedId();
      final repo = ref.read(settingsRepositoryProvider);
      await repo.uploadBrandLogo(
        teacherId,
        bytes: picked.bytes,
        contentType: picked.contentType ?? '',
      );
      final settings = await repo.get(teacherId);
      state = state.copyWith(
        logoBusy: false,
        settings: UiState.data(settings),
        noticeKey: 'settings_logo_uploaded',
        noticeError: false,
      );
    } on AppError catch (e) {
      state = state.copyWith(
        logoBusy: false,
        noticeKey: e.arbKey,
        noticeError: true,
      );
    } catch (_) {
      state = state.copyWith(
        logoBusy: false,
        noticeKey: AppError.unknown().arbKey,
        noticeError: true,
      );
    }
  }

  /// حذف الشعار (F3-T15): فوري عبر الريبو ثم إعادة تحميل.
  Future<void> removeLogo() async {
    if (state.logoBusy) return;
    state = state.copyWith(logoBusy: true, clearNotice: true);
    try {
      final teacherId = await _managedId();
      final repo = ref.read(settingsRepositoryProvider);
      await repo.removeBrandLogo(teacherId);
      final settings = await repo.get(teacherId);
      state = state.copyWith(
        logoBusy: false,
        settings: UiState.data(settings),
        noticeKey: 'settings_logo_removed',
        noticeError: false,
      );
    } on AppError catch (e) {
      state = state.copyWith(
        logoBusy: false,
        noticeKey: e.arbKey,
        noticeError: true,
      );
    } catch (_) {
      state = state.copyWith(
        logoBusy: false,
        noticeKey: AppError.unknown().arbKey,
        noticeError: true,
      );
    }
  }

  /// تبديل ظهور الماسكوت (F3-T15): كتابة جزئية فورية (`show_mascot`
  /// وحده — مرآة الويب)؛ أي فشل يعرض مفتاح `mascotSaveFailed`
  /// المصمم كما في الويب حرفيًا. التبديل متفائل في الـView ويُعاد
  /// تحميل الإعدادات بعده لتصحيح أي انحراف.
  Future<void> setMascotVisible(bool visible) async {
    state = state.copyWith(clearNotice: true);
    try {
      final teacherId = await _managedId();
      final repo = ref.read(settingsRepositoryProvider);
      await repo.updateMascotVisibility(teacherId, visible: visible);
      final settings = await repo.get(teacherId);
      state = state.copyWith(settings: UiState.data(settings));
    } catch (_) {
      state = state.copyWith(
        noticeKey: 'settings_mascot_save_failed',
        noticeError: true,
      );
      load();
    }
  }

  /// حفظ شامل (v2.2): الإعدادات عبر `update` + دخول البوابات عبر
  /// `updatePortalAccess` المنفصلة — ثم إعادة تحميل واحدة.
  Future<void> saveAll(
    TeacherSettingsInput raw,
    PortalAccessSettings access,
  ) async {
    state = state.copyWith(
      saving: true,
      clearSaveError: true,
      saved: false,
    );
    try {
      final teacherId = await _managedId();
      final input = raw.normalized();
      final errorKey = validateTeacherSettingsInput(input, teacherId);
      if (errorKey != null) {
        throw AppError(kind: AppErrorKind.validation, arbKey: errorKey);
      }
      final repo = ref.read(settingsRepositoryProvider);
      await repo.update(teacherId, input);
      await repo.updatePortalAccess(teacherId, access);
      final settings = await repo.get(teacherId);
      state = state.copyWith(
        saving: false,
        settings: UiState.data(settings),
        saved: true,
      );
    } on AppError catch (e) {
      state = state.copyWith(saving: false, saveError: e.arbKey);
    } catch (_) {
      state = state.copyWith(
        saving: false,
        saveError: AppError.unknown().arbKey,
      );
    }
  }

  /// اختيار المظهر: يطبّق فورًا في الواجهة (themeModeProvider)
  /// ويُحفظ في الحساب معه بكتابة جزئية — مرآة `handleThemePick`
  /// في الويب، لا ينتظر حفظ النموذج. بلا سنتر مُدار لا كتابة
  /// (المظهر المحلي وحده — مرآة `if (!managedCentre) return`).
  Future<void> setTheme(SettingsTheme theme) async {
    state = state.copyWith(clearNotice: true);
    try {
      final access = await _access();
      final teacherId = access.managedCentreId;
      if (teacherId == null) return;
      await ref.read(settingsRepositoryProvider).updateTheme(teacherId, theme);
    } catch (_) {
      state = state.copyWith(
        noticeKey: 'settings_theme_save_failed',
        noticeError: true,
      );
    }
  }

  /// اختيار خط الطباعة: حفظ فوري جزئي عند الاختيار — مرآة
  /// `PrintFontCard` في الويب. الفشل إشعار مصمم وإعادة تحميل
  /// لتصحيح الاختيار المعروض.
  Future<void> setPrintFont(String? printFont) async {
    state = state.copyWith(clearNotice: true);
    try {
      final teacherId = await _managedId();
      await ref
          .read(settingsRepositoryProvider)
          .updatePrintFont(teacherId, printFont);
      final settings =
          await ref.read(settingsRepositoryProvider).get(teacherId);
      state = state.copyWith(settings: UiState.data(settings));
    } catch (_) {
      state = state.copyWith(
        noticeKey: 'common_save_error',
        noticeError: true,
      );
      load();
    }
  }
}

final settingsViewModelProvider =
    NotifierProvider<SettingsViewModel, SettingsFormState>(
  SettingsViewModel.new,
);
