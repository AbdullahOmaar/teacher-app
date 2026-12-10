import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/profile/data/profile_models.dart';
import 'package:mister/features/profile/data/profile_repository.dart';

/// حالة الصفحة العامة الأصلية — مزامنة 2026-12-10.
class PublicProfileState {
  const PublicProfileState({
    this.status = const UiState.loading(),
    this.isOwner = false,
    this.notFound = false,
  });

  final UiState<PublicProfile> status;

  /// المالك يشاهد صفحته: تعديل/مشاركة بدل الحجز (مرآة الويب).
  final bool isOwner;

  /// غير موجودة/مخفية/غير مستحقة — حالة واحدة كما في الويب.
  final bool notFound;

  PublicProfile? get profile => switch (status) {
        UiData(value: final p) => p,
        _ => null,
      };
}

/// فيوموديل الصفحة العامة `/t/:slug` — مرآة `PublicProfilePage.tsx`:
/// قراءة واحدة عبر RPC؛ المالك = جلسة + اسم صفحته يطابق السلاج،
/// وأي فشل في فحص المالك = زائر (لا انهيار).
class PublicProfileViewModel
    extends FamilyNotifier<PublicProfileState, String> {
  late String slug;

  @override
  PublicProfileState build(String arg) {
    slug = arg;
    Future.microtask(load);
    return const PublicProfileState();
  }

  ProfileRepository get _repo => ref.read(profileRepositoryProvider);

  Future<void> load() async {
    state = const PublicProfileState();
    try {
      final profile = await _repo.publicProfile(slug);
      if (profile == null) {
        state = const PublicProfileState(notFound: true);
        return;
      }
      var isOwner = false;
      try {
        final uid = ref.read(authGatewayProvider).currentUserId;
        if (uid != null) {
          final workspace =
              await ref.read(teacherRepositoryProvider).currentWorkspace();
          isOwner = workspace.ownerUserId == uid &&
              (workspace.handle ?? '') == slug;
        }
      } catch (_) {
        isOwner = false;
      }
      state = PublicProfileState(
        status: UiState.data(profile),
        isOwner: isOwner,
      );
    } on AppError catch (e) {
      state = PublicProfileState(status: UiState.error(e));
    }
  }
}

final publicProfileViewModelProvider = NotifierProvider.family<
    PublicProfileViewModel, PublicProfileState, String>(
  PublicProfileViewModel.new,
);
