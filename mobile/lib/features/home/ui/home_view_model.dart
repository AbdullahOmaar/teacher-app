import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/auth/data/auth_gateway.dart';
import 'package:mister/features/home/data/home_repository.dart';
import 'package:mister/features/home/domain/home_calc.dart';
import 'package:mister/features/schedule/domain/models/session.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// بيانات عرض الرئيسية — مرآة اشتقاقات `HomePage` في الويب:
/// لقطة الريبو + دور المدرس واسم عرضه + حالة إخفاء الترحيب
/// وبطاقة البدء المحفوظة محليًا لكل مدرس (مفاتيح الويب حرفيًا).
class HomeData {
  const HomeData({
    required this.snapshot,
    required this.isOwner,
    required this.isDemo,
    required this.teacherName,
    required this.showMascot,
    required this.welcomeDismissedToday,
    required this.startDismissed,
    required this.now,
  });

  final HomeSnapshot snapshot;

  /// مالك مساحة العمل — البطاقات المالية وهدف التحصيل وبطاقة
  /// البدء للمالك فقط كما الويب (RLS تحجب المال أصلًا).
  final bool isOwner;

  /// الحساب التجريبي المشترك — لا بطاقة بدء له أبدًا (الويب).
  final bool isDemo;

  /// اسم عرض المدرس لترحيب دُفّي — فارغ = بديل ARB في الواجهة.
  final String teacherName;

  /// حاكم ظهور دُفّي الأعلى (`teacher_settings.show_mascot`).
  final bool showMascot;

  /// أُخفي ترحيب اليوم (مفتاح محلي بقيمة تاريخ اليوم).
  final bool welcomeDismissedToday;

  /// أُخفيت بطاقة البدء نهائيًا (مفتاح محلي لكل مدرس).
  final bool startDismissed;

  /// «الآن» واحدة لكل العرض (3A-361 في الويب).
  final DateTime now;

  String get todayStr => homeDateStr(now);
  String get monthStart => homeMonthStartStr(todayStr);

  bool get showWelcome => showMascot && !welcomeDismissedToday;

  /// خطوات «ابدأ هنا» بحالة إنجازها من البيانات الفعلية — خطوة
  /// القنوات تُضاف فقط عند وجود قناة متاحة (بياناتها لا تحجب
  /// البطاقة: غيابها = الخطوات الأساسية وحدها كما الويب).
  List<({int step, bool done, String route})> get startSteps {
    final channels = snapshot.channels;
    return [
      (step: 1, done: snapshot.groups.isNotEmpty, route: '/groups'),
      (step: 2, done: snapshot.activeStudentsCount > 0, route: '/students'),
      (step: 3, done: snapshot.anyAttendanceCount > 0, route: '/attendance'),
      if (channels != null && channelsStepVisible(channels))
        (step: 4, done: channelsStepDone(channels), route: '/settings'),
    ];
  }

  bool get showStartHere =>
      isOwner && !isDemo && !startDismissed && startSteps.any((s) => !s.done);

  /// الحصة القادمة: أول مجدولة لم تنتهِ بعد — اليوم ثم غدًا.
  HomeSession? get hero {
    for (final s in snapshot.sessions) {
      if (s.session.status != SessionStatus.scheduled) continue;
      final end = sessionEndAt(
        s.session.sessionDate,
        s.session.startTime,
        s.session.durationMinutes,
      );
      if (end.isAfter(now)) return s;
    }
    return null;
  }

  List<HomeSession> get todaySessions => [
        for (final s in snapshot.sessions)
          if (homeDateStr(s.session.sessionDate) == todayStr) s,
      ];

  ArrearsSplit get arrears =>
      splitArrears(snapshot.invoiceBalances, monthStart);

  double get monthIssuedTotal => snapshot.invoiceBalances
      .where((r) => r.periodMonth == monthStart)
      .fold(0.0, (sum, r) => sum + r.total);

  int? get goalPct => isOwner
      ? collectionGoalPct(snapshot.collectedMonth ?? 0, monthIssuedTotal)
      : null;

  HomeData copyWith({
    HomeSnapshot? snapshot,
    bool? welcomeDismissedToday,
    bool? startDismissed,
  }) {
    return HomeData(
      snapshot: snapshot ?? this.snapshot,
      isOwner: isOwner,
      isDemo: isDemo,
      teacherName: teacherName,
      showMascot: showMascot,
      welcomeDismissedToday:
          welcomeDismissedToday ?? this.welcomeDismissedToday,
      startDismissed: startDismissed ?? this.startDismissed,
      now: now,
    );
  }
}

/// فيوموديل الرئيسية — UiState<HomeData> واحدة (عقود §6).
class HomeViewModel extends Notifier<UiState<HomeData>> {
  String? _teacherId;

  @override
  UiState<HomeData> build() {
    Future.microtask(load);
    return const UiState.loading();
  }

  Future<void> load() async {
    state = const UiState.loading();
    try {
      final teacherId = await ref.read(currentTeacherIdProvider.future);
      _teacherId = teacherId;
      final now = ref.read(nowProvider)();

      // الدور والاسم من مساحة العمل الحالية بأفضل جهد: فشل قراءتها
      // لا يكسر الرئيسية (نفس تسامح بطاقة الإثباتات) — الافتراض
      // مالك بلا اسم، وشرائح المال محجوبة خادميًا عن المساعد أصلًا.
      var isOwner = true;
      var teacherName = '';
      try {
        final workspace =
            await ref.read(teacherRepositoryProvider).currentWorkspace();
        final uid = ref.read(authGatewayProvider).currentUserId;
        isOwner = uid == null || workspace.ownerUserId == uid;
        teacherName = workspace.displayName.trim();
      } catch (_) {
        // تبقى الافتراضات أعلاه.
      }
      String? email;
      try {
        email = ref.read(authGatewayProvider).currentUserEmail;
      } catch (_) {
        email = null;
      }
      final isDemo = email == demoEmail;

      // ظهور دُفّي من إعدادات المدرس (للمالك وحده في الويب —
      // الإعدادات بسياسة المالك)؛ فشلها/غيابها = ظاهر افتراضيًا.
      var showMascot = true;
      if (isOwner) {
        try {
          final settings =
              await ref.read(settingsRepositoryProvider).get(teacherId);
          showMascot = settings.showMascot;
        } catch (_) {
          showMascot = true;
        }
      }

      final prefs = await _prefs();
      final welcomeDismissedToday =
          prefs?.getString('doffy-welcome:$teacherId') == homeDateStr(now);
      final startDismissed =
          prefs?.getString('start-here-dismissed:$teacherId') == '1';

      final snapshot = await ref.read(homeRepositoryProvider).load(
            teacherId,
            isOwner: isOwner,
            includeChannels: isOwner && !isDemo,
            now: now,
          );
      state = UiState.data(
        HomeData(
          snapshot: snapshot,
          isOwner: isOwner,
          isDemo: isDemo,
          teacherName: teacherName,
          showMascot: showMascot,
          welcomeDismissedToday: welcomeDismissedToday,
          startDismissed: startDismissed,
          now: now,
        ),
      );
    } on AppError catch (e) {
      state = UiState.error(e);
    } catch (_) {
      state = UiState.error(AppError.unknown());
    }
  }

  /// إخفاء ترحيب دُفّي لبقية اليوم — مفتاح الويب حرفيًا.
  Future<void> dismissWelcome() async {
    final current = state;
    if (current is! UiData<HomeData>) return;
    state = UiState.data(current.value.copyWith(welcomeDismissedToday: true));
    final teacherId = _teacherId;
    if (teacherId == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'doffy-welcome:$teacherId',
        homeDateStr(current.value.now),
      );
    } catch (_) {
      // الإخفاء للجلسة الحالية على الأقل (الويب).
    }
  }

  /// إخفاء بطاقة «ابدأ هنا» نهائيًا — مفتاح الويب حرفيًا.
  Future<void> dismissStartHere() async {
    final current = state;
    if (current is! UiData<HomeData>) return;
    state = UiState.data(current.value.copyWith(startDismissed: true));
    final teacherId = _teacherId;
    if (teacherId == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('start-here-dismissed:$teacherId', '1');
    } catch (_) {
      // الإخفاء للجلسة الحالية على الأقل (الويب).
    }
  }

  /// إعادة محاولة شيب تقدم التحضير — موجّهة لعدّ/علامات حصص
  /// اليوم وحدها (PAT-1 في الويب)، لا للصفحة كلها.
  Future<void> retryProgress() async {
    final current = state;
    final teacherId = _teacherId;
    if (current is! UiData<HomeData> || teacherId == null) return;
    final data = current.value;
    try {
      final progress = await ref.read(homeRepositoryProvider).loadProgress(
        teacherId,
        sessionIds: [for (final s in data.todaySessions) s.session.id],
        groupIds: [
          for (final s in data.snapshot.sessions) s.session.groupId,
        ],
      );
      state = UiState.data(
        data.copyWith(
          snapshot: data.snapshot.copyWith(
            progress: progress,
            progressError: false,
          ),
        ),
      );
    } catch (_) {
      state = UiState.data(
        data.copyWith(snapshot: data.snapshot.copyWith(progressError: true)),
      );
    }
  }

  Future<SharedPreferences?> _prefs() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
  }
}

final homeViewModelProvider =
    NotifierProvider<HomeViewModel, UiState<HomeData>>(HomeViewModel.new);
