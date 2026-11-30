import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/auth/domain/models/teacher.dart';

/// معرّف مختصر للسنتر — مرآة `shortId` في الويب
/// (`features/settings/sections/helpers.ts`): أول 8 + '…' +
/// آخر 4. المعرّفات القصيرة (≤12) تُعرض كما هي.
String shortCentreId(String id) {
  if (id.length <= 12) return id;
  return '${id.substring(0, 8)}…${id.substring(id.length - 4)}';
}

/// بيانات عرض شاشة المراكز — مرآة `CentresSection` + `CentresPage`
/// في الويب (§9-9 v3.4 — F3-T12).
class CentresData {
  const CentresData({
    required this.owned,
    required this.memberships,
    this.activeId,
  });

  /// مساحاتي المملوكة (`owner_user_id == uid`).
  final List<Teacher> owned;

  /// عضوياتي كمساعد عند مدرّسين آخرين.
  final List<Teacher> memberships;

  /// null = بلا مساحة نشطة (حساب جديد — نموذج الإنشاء هو الحل).
  final String? activeId;
}

class CentresState {
  const CentresState({
    required this.status,
    this.creating = false,
    this.switchingId,
    this.error,
  });

  final UiState<CentresData> status;
  final bool creating;
  final String? switchingId;

  /// خطأ آخر عملية تبديل/إنشاء (يُعرض مترجمًا تحت النموذج).
  final AppError? error;
}

/// فيوموديل شاشة المراكز — حالة واحدة (عقود §6).
class CentresViewModel extends Notifier<CentresState> {
  @override
  CentresState build() {
    Future.microtask(load);
    return const CentresState(status: UiState.loading());
  }

  Future<void> load() async {
    state = const CentresState(status: UiState.loading());
    try {
      final repository = ref.read(teacherRepositoryProvider);
      final uid = ref.read(authGatewayProvider).currentUserId;
      String? activeId;
      try {
        activeId = (await repository.currentWorkspace()).id;
      } on AppError catch (e) {
        // بلا مساحة نشطة ⇒ قوائم + نموذج إنشاء (مسار الإعداد
        // للجدد) — لا شاشة خطأ (قرار F3-T12-PREP §3-6).
        if (e.kind != AppErrorKind.noTeacher) rethrow;
      }
      final workspaces = await repository.listWorkspaces();
      state = CentresState(
        status: UiState.data(
          CentresData(
            owned: workspaces
                .where((w) => w.ownerUserId == uid)
                .toList(),
            memberships: workspaces
                .where((w) => w.ownerUserId != uid)
                .toList(),
            activeId: activeId,
          ),
        ),
      );
    } on AppError catch (e) {
      state = CentresState(status: UiState.error(e));
    } catch (_) {
      state = CentresState(status: UiState.error(AppError.unknown()));
    }
  }

  /// إنشاء سنتر جديد + تبديل فوري إليه (مرآة `CentresPage`:
  /// الإنشاء الناجح ⇒ تبديل فوري). ترجع true عند النجاح
  /// فينتقل العرض للرئيسية؛ الاسم الفارغ ⇒ false بلا نداء
  /// (الزر معطَّل أصلًا عند الفراغ — نمط زر الإرسال في المساعد).
  Future<bool> create(String displayName) async {
    final name = displayName.trim();
    if (name.isEmpty) return false;
    state = CentresState(status: state.status, creating: true);
    try {
      final repository = ref.read(teacherRepositoryProvider);
      final teacher =
          await repository.createAccountProfile(displayName: name);
      await repository.switchWorkspace(teacher.id);
      ref.invalidate(currentTeacherIdProvider);
      state = CentresState(status: state.status);
      return true;
    } on AppError catch (e) {
      state = CentresState(status: state.status, error: e);
      return false;
    } catch (_) {
      state = CentresState(
        status: state.status,
        error: AppError.unknown(),
      );
      return false;
    }
  }

  /// تبديل مساحة العمل (مرآة `CentresPage.switchWorkspace`:
  /// حفظ آمن + إبطال `current-teacher` + تنقّل `/` من العرض).
  /// ترجع true عند النجاح.
  Future<bool> switchTo(String teacherId) async {
    state = CentresState(status: state.status, switchingId: teacherId);
    try {
      final repository = ref.read(teacherRepositoryProvider);
      await repository.switchWorkspace(teacherId);
      ref.invalidate(currentTeacherIdProvider);
      state = CentresState(status: state.status);
      return true;
    } on AppError catch (e) {
      state = CentresState(status: state.status, error: e);
      return false;
    } catch (_) {
      state = CentresState(
        status: state.status,
        error: AppError.unknown(),
      );
      return false;
    }
  }
}

final centresViewModelProvider =
    NotifierProvider<CentresViewModel, CentresState>(CentresViewModel.new);
