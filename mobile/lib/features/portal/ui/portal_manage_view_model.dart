import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/portal/data/portal_repository.dart';
import 'package:mister/features/portal/domain/portal_manage_rules.dart';
import 'package:mister/features/settings/data/settings_repository.dart';
import 'package:mister/features/settings/domain/models/teacher_settings.dart';
import 'package:mister/features/students/data/students_repository.dart';
import 'package:mister/features/students/domain/models/student.dart';

/// بيانات صفحة إدارة روابط البوابة — مرآة استعلامات
/// `PortalManagePage.tsx`: الطلاب + كل روابط المدرس + إعدادات
/// دخول البوابات، تُقرأ بالتوازي.
class PortalManageData {
  const PortalManageData({
    required this.students,
    required this.activeExpiryByStudent,
    required this.access,
  });

  /// كل الطلاب (التصفية للموقوفين/البحث في القواعد النقية).
  final List<Student> students;

  /// طالب ← تاريخ انتهاء رابطه النشط (غيابه = «لا يوجد رابط»).
  final Map<String, String> activeExpiryByStudent;

  /// إعدادات دخول البوابات الحالية (مدة الرابط + أقسام الظهور).
  final PortalAccessSettings access;

  PortalManageData copyWith({PortalAccessSettings? access}) =>
      PortalManageData(
        students: students,
        activeExpiryByStudent: activeExpiryByStudent,
        access: access ?? this.access,
      );
}

class PortalManageState {
  const PortalManageState({
    this.status = const UiState.loading(),
    this.search = '',
    this.savingAccess = false,
    this.messageKey,
    this.errorKey,
  });

  final UiState<PortalManageData> status;

  /// نص البحث الفوري (يُصفّى في الواجهة بالقواعد النقية).
  final String search;

  /// حفظ إعدادات الدخول جارٍ — يعطّل المبدّلات كما الويب
  /// (`disabled={update.isPending}`).
  final bool savingAccess;

  /// مفتاح ARB لرسالة نجاح آخر حفظ (الواجهة تترجمه توستًا).
  final String? messageKey;

  /// مفتاح ARB لخطأ آخر حفظ.
  final String? errorKey;

  PortalManageData? get data => switch (status) {
        UiData(value: final d) => d,
        _ => null,
      };

  PortalManageState copyWith({
    UiState<PortalManageData>? status,
    String? search,
    bool? savingAccess,
    String? messageKey,
    bool clearMessageKey = false,
    String? errorKey,
    bool clearErrorKey = false,
  }) =>
      PortalManageState(
        status: status ?? this.status,
        search: search ?? this.search,
        savingAccess: savingAccess ?? this.savingAccess,
        messageKey: clearMessageKey ? null : (messageKey ?? this.messageKey),
        errorKey: clearErrorKey ? null : (errorKey ?? this.errorKey),
      );
}

/// فيوموديل صفحة إدارة روابط البوابة (`/portal-links`) — مرآة
/// `PortalManagePage.tsx`: مقدمة + بطاقة إعدادات الدخول (حفظ
/// فوري عند كل تغيير + توست) + بحث فوري + بطاقات الطلاب النشطين
/// بحالة رابط كل طالب. زر «إدارة الرابط» يقود لملف الطالب حيث
/// يعيش شيتا الروابط (PR #376) — نقطة الربط: عند دمجه يُفتح
/// الشيت من هنا مباشرة كما الويب.
class PortalManageViewModel extends Notifier<PortalManageState> {
  @override
  PortalManageState build() {
    Future.microtask(load);
    return const PortalManageState();
  }

  /// حارس تسلسل: نتيجة تحميل بدأ قبل حفظ إعدادات لا تكتب فوق
  /// الحالة المتفائلة للحفظ عند وصولها متأخرة.
  int _seq = 0;

  /// تحميل جارٍ — النداءات المتزامنة (إقلاع + تحديث) تتشاركه
  /// بدل سباق نتائج.
  Future<void>? _loading;

  StudentsRepository get _students => ref.read(studentsRepositoryProvider);
  PortalRepository get _portal => ref.read(portalRepositoryProvider);
  SettingsRepository get _settings => ref.read(settingsRepositoryProvider);

  Future<String> _teacherId() => ref.read(currentTeacherIdProvider.future);

  Future<void> load() {
    return _loading ??= _load().whenComplete(() => _loading = null);
  }

  Future<void> _load() async {
    final seq = ++_seq;
    state = state.copyWith(
      status: const UiState.loading(),
      clearMessageKey: true,
      clearErrorKey: true,
    );
    try {
      final teacherId = await _teacherId();
      // القراءات الثلاث بالتوازي كما استعلامات الويب.
      final studentsFuture = _students.list(teacherId);
      final tokensFuture = _portal.guardianTokens(teacherId);
      final settingsFuture = _settings.get(teacherId);
      final students = await studentsFuture;
      final tokens = await tokensFuture;
      final settings = await settingsFuture;
      if (seq != _seq) return;
      state = state.copyWith(
        status: UiState.data(
          PortalManageData(
            students: students,
            activeExpiryByStudent: activeLinkExpiryByStudent(tokens),
            access: PortalAccessSettings.fromSettings(settings),
          ),
        ),
      );
    } on AppError catch (e) {
      if (seq == _seq) state = state.copyWith(status: UiState.error(e));
    } catch (_) {
      if (seq == _seq) {
        state = state.copyWith(status: UiState.error(AppError.unknown()));
      }
    }
  }

  void setSearch(String value) => state = state.copyWith(search: value);

  /// حفظ فوري لإعدادات الدخول عند كل تغيير — مرآة `save` في
  /// بطاقة الويب: الشكل كله دفعة واحدة + توست نجاح/خطأ، والفشل
  /// يعيد العرض للقيمة المحفوظة (لا حالة متفائلة كاذبة).
  Future<void> saveAccess(PortalAccessSettings next) async {
    final data = state.data;
    if (data == null || state.savingAccess) return;
    final previous = data.access;
    _seq++;
    state = state.copyWith(
      status: UiState.data(data.copyWith(access: next)),
      savingAccess: true,
      clearMessageKey: true,
      clearErrorKey: true,
    );
    try {
      final teacherId = await _teacherId();
      await _settings.updatePortalAccess(teacherId, next);
      state = state.copyWith(messageKey: 'portal_access_saved_toast');
    } catch (_) {
      final current = state.data;
      state = state.copyWith(
        status: current == null
            ? state.status
            : UiState.data(current.copyWith(access: previous)),
        errorKey: 'portal_access_save_error_toast',
      );
    } finally {
      state = state.copyWith(savingAccess: false);
    }
  }
}

final portalManageViewModelProvider =
    NotifierProvider<PortalManageViewModel, PortalManageState>(
  PortalManageViewModel.new,
);
