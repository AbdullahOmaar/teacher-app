import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/data/supabase_service.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/auth/domain/models/teacher.dart';
import 'package:mister/features/plan/data/plan_repository.dart';
import 'package:mister/features/plan/domain/models/entitlements.dart';
import 'package:mister/features/profile/data/profile_models.dart';
import 'package:mister/features/profile/data/profile_repository.dart';
import 'package:mister/features/profile/data/profile_validators.dart';
import 'package:mister/features/students/data/students_repository.dart';
import 'package:share_plus/share_plus.dart';

/// بيانات شاشة إدارة الصفحة العامة بعد التحميل.
class ProfileManageData {
  const ProfileManageData({
    required this.profile,
    required this.teacher,
    required this.studentsCount,
    required this.ratings,
    required this.entitlements,
  });

  /// null = ملف لم يُنشأ بعد (يُهيَّأ نموذج فارغ).
  final TeacherProfile? profile;
  final Teacher teacher;

  /// عدّ الطلاب = طول قائمة الطلاب (بلا دالة عدّ في الموبايل).
  final int studentsCount;

  /// كل التقييمات (بما فيها المخفي) — المتوسط يُحسب محليًا من
  /// الظاهرة فقط لسطر الأرقام (مرآة صفحة المالك في الويب).
  final List<TeacherRating> ratings;
  final EffectiveEntitlements? entitlements;

  /// متوسط التقييمات الظاهرة بصيغة رقم عشري واحد، أو null بلا
  /// تقييمات ظاهرة.
  String? get visibleAverage {
    final visible = ratings.where((r) => !r.isHidden).toList();
    if (visible.isEmpty) return null;
    final sum = visible.fold<int>(0, (total, r) => total + r.stars);
    return (sum / visible.length).toStringAsFixed(1);
  }

  int get visibleRatingsCount => ratings.where((r) => !r.isHidden).length;
}

class ProfileManageState {
  const ProfileManageState({
    this.status = const UiState.loading(),
    this.isOwner = false,
    this.loaded = false,
    this.schemaMissing = false,
    this.handle = '',
    this.headline = '',
    this.bio = '',
    this.coverUrl = '',
    this.isPublic = false,
    this.saving = false,
    this.sharing = false,
    this.pageStatus,
    this.avatarUrl,
    this.uploadingImage,
    this.messageKey,
    this.errorKey,
  });

  final UiState<ProfileManageData> status;

  /// هل المستخدم الحالي مالك السنتر — الإدارة للمالك فقط (مرآة
  /// `ManageShell.tsx`: غير المالك ⇒ بطاقة ownerOnly).
  final bool isOwner;

  /// اكتمل فحص المالك + التحميل (قبلها شاشة تحميل).
  final bool loaded;

  /// مخطط 0074 غائب ⇒ حالة «قريبًا» المصممة (بلا خطأ خام).
  final bool schemaMissing;

  /// حقول النموذج (تُزامَن من الـView عند كل تغيير؛ الاسم يُكتب
  /// صغيرًا أثناء الكتابة — MR-D42).
  final String handle;
  final String headline;
  final String bio;
  final String coverUrl;
  final bool isPublic;

  final bool saving;
  final bool sharing;

  /// حالة الصفحة من الخادم (0106) — null = غير معروفة فالمحرّر
  /// معروض؛ القفل الكلي فقط عند entitled=false صريحًا.
  final PersonalPageStatus? pageStatus;

  /// رابط الأفاتار الحالي (حفظ تلقائي عند الرفع/الإزالة).
  final String? avatarUrl;

  /// نوع الصورة الجاري رفعها الآن (عملية واحدة في المرة).
  final ProfileImageKind? uploadingImage;

  /// مفتاح ARB لرسالة نجاح آخر أمر (الـView تترجمه).
  final String? messageKey;

  /// مفتاح ARB لخطأ آخر أمر (الـView تترجمه).
  final String? errorKey;

  ProfileManageData? get data => switch (status) {
        UiData(value: final d) => d,
        _ => null,
      };

  /// الاسم العام الفعّال للترويسة/الرابط: الـhandle أولًا، ثم سلاج
  /// الملف احتياطيًا (مرآة `centre.handle ?? profile.slug`).
  String get displayHandle {
    final data = this.data;
    final handle = data?.teacher.handle;
    if (handle != null && handle.isNotEmpty) return handle;
    return data?.profile?.slug ?? '';
  }

  /// رابط الصفحة العامة الكامل، أو null بلا اسم أو بلا أصل مهيأ
  /// (`WEB_ORIGIN` فارغ = «بلا أصل مهيأ» — الروابط غير متاحة
  /// بحالة مصممة، مش خطأ إقلاع).
  String? get publicUrl {
    final name = displayHandle;
    final origin = AppConfig.webOrigin;
    if (name.isEmpty || origin.isEmpty) return null;
    return buildPublicProfileUrl(origin, name);
  }

  /// مثال الرابط في تلميح حقل الاسم: الرابط الكامل إن وُجد؛ وإلا
  /// الأصل وحده (بلا اسم بعد)؛ وإلا المسار `/t/<name>` (بلا أصل
  /// مهيأ)؛ وإلا فارغ. بلا رابط مكسور أبدًا.
  String get slugHintUrl {
    final url = publicUrl;
    if (url != null) return url;
    final origin = AppConfig.webOrigin;
    if (origin.isNotEmpty) return origin;
    final name = displayHandle;
    if (name.isNotEmpty) return '/t/$name';
    return '';
  }

  /// شارة الباقة من `planSlug`: `pro` ذهبية / `center` زرقاء /
  /// غيرها رمادية «مجاني»؛ `null` ⇒ بلا شارة (مرآة الويب).
  String? get planBadgeKey {
    final slug = data?.entitlements?.planSlug;
    return switch (slug) {
      'pro' || 'pilot' => 'profile_plan_pro',
      'center' => 'profile_plan_center',
      null => null,
      _ => 'profile_plan_free',
    };
  }

  ProfileManageState copyWith({
    UiState<ProfileManageData>? status,
    bool? isOwner,
    bool? loaded,
    bool? schemaMissing,
    String? handle,
    String? headline,
    String? bio,
    String? coverUrl,
    bool? isPublic,
    bool? saving,
    bool? sharing,
    PersonalPageStatus? pageStatus,
    String? avatarUrl,
    bool clearAvatarUrl = false,
    ProfileImageKind? uploadingImage,
    bool clearUploadingImage = false,
    String? messageKey,
    bool clearMessageKey = false,
    String? errorKey,
    bool clearErrorKey = false,
  }) =>
      ProfileManageState(
        status: status ?? this.status,
        isOwner: isOwner ?? this.isOwner,
        loaded: loaded ?? this.loaded,
        schemaMissing: schemaMissing ?? this.schemaMissing,
        handle: handle ?? this.handle,
        headline: headline ?? this.headline,
        bio: bio ?? this.bio,
        coverUrl: coverUrl ?? this.coverUrl,
        isPublic: isPublic ?? this.isPublic,
        saving: saving ?? this.saving,
        sharing: sharing ?? this.sharing,
        pageStatus: pageStatus ?? this.pageStatus,
        avatarUrl: clearAvatarUrl ? null : (avatarUrl ?? this.avatarUrl),
        uploadingImage: clearUploadingImage
            ? null
            : (uploadingImage ?? this.uploadingImage),
        messageKey: clearMessageKey ? null : (messageKey ?? this.messageKey),
        errorKey: clearErrorKey ? null : (errorKey ?? this.errorKey),
      );
}

/// فيوموديل شاشة إدارة الصفحة العامة (F3-T5 — عقود v3.3 §9-3).
///
/// مرآة `ProfileManagePage.tsx` + `ManageShell.tsx`: مالك فقط؛
/// الاستحقاق من `PlanRepository` (§9-10 — F3-T11 — حقيقي)؛
/// تدفق الحفظ عبر `ProfileSaveService` (F3-T4 — غلاف → فحص →
/// ادعاء أو مسار قديم → upsert)؛ وغياب المخطط (إشارة
/// `common_schema_missing` من طبقة البيانات) ⇒ «قريبًا» المصممة.
class ProfileManageViewModel extends Notifier<ProfileManageState> {
  @override
  ProfileManageState build() {
    Future.microtask(load);
    return const ProfileManageState();
  }

  ProfileRepository get _repo => ref.read(profileRepositoryProvider);
  PlanRepository get _plans => ref.read(planRepositoryProvider);
  StudentsRepository get _students => ref.read(studentsRepositoryProvider);

  Future<String> _teacherId() => ref.read(currentTeacherIdProvider.future);

  Future<void> load() async {
    state = state.copyWith(
      status: const UiState.loading(),
      clearMessageKey: true,
      clearErrorKey: true,
    );
    try {
      final teacherId = await _teacherId();
      final workspace =
          await ref.read(teacherRepositoryProvider).currentWorkspace();
      final uid = ref.read(authGatewayProvider).currentUserId;
      final isOwner = uid != null && workspace.ownerUserId == uid;
      state = state.copyWith(isOwner: isOwner, loaded: true);
      if (!isOwner) return;
      final results = await Future.wait([
        _repo.myProfile(teacherId),
        _students.list(teacherId),
        _repo.myRatings(teacherId),
      ]);
      final profile = results[0] as TeacherProfile?;
      final students = results[1] as List;
      final ratings = results[2] as List<TeacherRating>;
      // الاستحقاق يُقرأ منفصلًا: غيابه يعني «بلا استحقاق»
      // (بانر القفل — الرفض الآمن افتراضيًا) لا انهيار الشاشة.
      // مسار `UnimplementedError` حارس دفاعي فقط — الريبو الحقيقي
      // موصول في providers.dart منذ F3-T11.
      EffectiveEntitlements? entitlements;
      try {
        entitlements = await _plans.myEntitlements(teacherId);
      } on UnimplementedError {
        entitlements = null;
      }
      final data = ProfileManageData(
        profile: profile,
        teacher: workspace,
        studentsCount: students.length,
        ratings: ratings,
        entitlements: entitlements,
      );
      // حالة قفل الباقة منفصلة: أي فشل = «غير معروفة» فالمحرّر
      // معروض (مرآة الويب — القفل عند entitled=false صريحًا فقط).
      final pageStatus = await _repo.personalPageStatus(teacherId);
      state = state.copyWith(
        status: UiState.data(data),
        pageStatus: pageStatus,
        avatarUrl: workspace.avatarUrl,
        // تهيئة الحقول: الاسم من الـhandle أولًا ثم السلاج (مرآة
        // `currentHandle ?? profile.slug ?? ''`).
        handle: workspace.handle ?? profile?.slug ?? '',
        headline: profile?.headline ?? '',
        bio: profile?.bio ?? '',
        coverUrl: profile?.coverImageUrl ?? '',
        isPublic: profile?.isPublic ?? false,
      );
    } on AppError catch (e) {
      if (e.arbKey == 'common_schema_missing') {
        state = state.copyWith(schemaMissing: true, loaded: true);
      } else {
        state = state.copyWith(status: UiState.error(e), loaded: true);
      }
    }
  }

  void setHandle(String value) =>
      state = state.copyWith(handle: value.toLowerCase());
  void setHeadline(String value) => state = state.copyWith(headline: value);
  void setBio(String value) => state = state.copyWith(bio: value);
  void setCoverUrl(String value) => state = state.copyWith(coverUrl: value);
  void setIsPublic(bool value) => state = state.copyWith(isPublic: value);

  /// حفظ الملف عبر `ProfileSaveService` (F3-T4 — غلاف → فحص →
  /// ادعاء أو مسار قديم → upsert — يرجع السلاج النهائي).
  /// ملحوظة طبقة البيانات: رفض الادعاء الخادمي ينهار لـ
  /// `profile_err_save_generic` وقت الادعاء (الفحص المسبق أعطى
  /// السبب المحدد أصلًا)؛ وغياب المخطط ⇒ «قريبًا» المصممة.
  Future<void> save() async {
    if (state.saving) return;
    state = state.copyWith(
      saving: true,
      clearMessageKey: true,
      clearErrorKey: true,
    );
    try {
      final teacherId = await _teacherId();
      final finalSlug =
          await ref.read(profileSaveServiceProvider).saveProfile(
                teacherId: teacherId,
                typedHandle: state.handle,
                headline: state.headline,
                bio: state.bio,
                coverImageUrl: state.coverUrl,
                isPublic: state.isPublic,
              );
      state = state.copyWith(
        saving: false,
        handle: finalSlug,
        messageKey: 'profile_saved_toast',
      );
      await load();
      // `load()` يصفّر الرسالة؛ أعدها بعد إعادة التحميل.
      state = state.copyWith(messageKey: 'profile_saved_toast');
    } on AppError catch (e) {
      if (e.arbKey == 'common_schema_missing') {
        state = state.copyWith(saving: false, schemaMissing: true);
      } else {
        state = state.copyWith(saving: false, errorKey: e.arbKey);
      }
    }
  }

  /// رفع صورة (شخصية/غلاف) بحفظ تلقائي — مرآة
  /// `useProfileImageUpload`: الأفاتار يُحفظ في teachers فورًا؛
  /// الغلاف يُحفظ في صف الملف إن وُجد، وإلا يبقى في النموذج
  /// ويُنشأ الصف عند حفظ النموذج (لا صف يُخلق بالرفع وحده).
  Future<void> uploadImage(ProfileImageKind kind) async {
    if (state.uploadingImage != null) return;
    final picked = await ref.read(logoImagePickerProvider).pick();
    if (picked == null) return;
    state = state.copyWith(
      uploadingImage: kind,
      clearMessageKey: true,
      clearErrorKey: true,
    );
    try {
      final teacherId = await _teacherId();
      final currentUrl =
          kind == ProfileImageKind.avatar ? state.avatarUrl : state.coverUrl;
      final url = await _repo.uploadProfileImage(
        teacherId,
        kind,
        bytes: picked.bytes,
        contentType: picked.contentType,
        currentUrl: currentUrl,
      );
      if (kind == ProfileImageKind.avatar) {
        await _repo.updateOwnAvatarUrl(teacherId, url);
        state = state.copyWith(
          avatarUrl: url,
          clearUploadingImage: true,
          messageKey: 'profile_saved_toast',
        );
      } else {
        final profile = state.data?.profile;
        if (profile != null) {
          await _repo.upsertProfile(
            teacherId,
            ProfileUpsertInput(
              slug: profile.slug,
              headline: profile.headline,
              bio: profile.bio,
              coverImageUrl: url,
              isPublic: profile.isPublic,
            ),
          );
        }
        state = state.copyWith(
          coverUrl: url,
          clearUploadingImage: true,
          messageKey: 'profile_saved_toast',
        );
      }
    } on AppError catch (e) {
      state = state.copyWith(clearUploadingImage: true, errorKey: e.arbKey);
    }
  }

  /// إزالة صورة: حفظ null أولًا، ثم حذف ملف التخزين إن كان
  /// مرفوعًا عندنا (الروابط الخارجية لا تُمس) — مرآة الويب.
  Future<void> removeImage(ProfileImageKind kind) async {
    if (state.uploadingImage != null) return;
    state = state.copyWith(
      uploadingImage: kind,
      clearMessageKey: true,
      clearErrorKey: true,
    );
    try {
      final teacherId = await _teacherId();
      if (kind == ProfileImageKind.avatar) {
        final oldUrl = state.avatarUrl;
        await _repo.updateOwnAvatarUrl(teacherId, null);
        await _repo.removeUploadedProfileImage(oldUrl);
        state = state.copyWith(
          clearAvatarUrl: true,
          clearUploadingImage: true,
          messageKey: 'profile_saved_toast',
        );
      } else {
        final oldUrl = state.coverUrl;
        final profile = state.data?.profile;
        if (profile != null) {
          await _repo.upsertProfile(
            teacherId,
            ProfileUpsertInput(
              slug: profile.slug,
              headline: profile.headline,
              bio: profile.bio,
              isPublic: profile.isPublic,
            ),
          );
        }
        await _repo.removeUploadedProfileImage(oldUrl);
        state = state.copyWith(
          coverUrl: '',
          clearUploadingImage: true,
          messageKey: 'profile_saved_toast',
        );
      }
    } on AppError catch (e) {
      state = state.copyWith(clearUploadingImage: true, errorKey: e.arbKey);
    }
  }

  /// مشاركة الرابط العام — مرآة §٩: ورقة المشاركة أولًا؛ إلغاء
  /// النافذة ⇒ صمت بلا نسخ وبلا رسالة؛ تعذّر المشاركة ⇒ نسخ
  /// الرابط + توست `profile_share_copied`؛ بلا اسم ⇒ صمت.
  Future<void> sharePublicLink() async {
    final url = state.publicUrl;
    if (url == null || state.sharing) return;
    state = state.copyWith(sharing: true, clearMessageKey: true);
    try {
      final result = await Share.shareUri(Uri.parse(url));
      if (result.status == ShareResultStatus.unavailable) {
        await Clipboard.setData(ClipboardData(text: url));
        state = state.copyWith(
          sharing: false,
          messageKey: 'profile_share_copied',
        );
      } else {
        state = state.copyWith(sharing: false);
      }
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: url));
      state = state.copyWith(
        sharing: false,
        messageKey: 'profile_share_copied',
      );
    }
  }

  /// نسخ رابط الصفحة (زر «نسخ رابط الصفحة» في الإدارة).
  Future<void> copyPublicLink() async {
    final url = state.publicUrl;
    if (url == null) return;
    await Clipboard.setData(ClipboardData(text: url));
    state = state.copyWith(messageKey: 'profile_link_copied');
  }
}

final profileManageViewModelProvider =
    NotifierProvider<ProfileManageViewModel, ProfileManageState>(
  ProfileManageViewModel.new,
);
