import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/current_teacher_provider.dart';
import 'package:mister/core/data/now_provider.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/data/services.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/features/groups/data/groups_repository.dart';
import 'package:mister/features/groups/domain/models/group.dart';
import 'package:mister/features/schedule/data/schedule_repository.dart';
import 'package:mister/features/schedule/data/schedule_repository_impl.dart';
import 'package:mister/features/schedule/domain/generation.dart';
import 'package:mister/features/schedule/domain/models/session.dart';
import 'package:mister/features/schedule/ui/schedule_view_model.dart';

/// D132-ب — توليد جدول تلقائي مرآة الويب: منطق نقي (نافذة/أرضية
/// إنشاء/ذاكرة جلسة) + ضمان الريبو (RPC مجمّع بـp_months + إعادة
/// محاولات MR-D57) + فيوموديل (قراءات متوازية، لا حبس مع حصص
/// موجودة، انتظار بلا حصص، إعادة قراءة، خطأ مصمم عند الفشل).

Group _group({
  String id = 'g1',
  List<int> days = const [0, 3],
  DateTime? archivedAt,
  DateTime? createdAt,
}) {
  return Group(
    id: id,
    teacherId: 't1',
    name: 'مجموعة $id',
    billingType: BillingType.monthlyFixed,
    price: 100,
    days: days,
    startTime: '16:00:00',
    durationMinutes: 60,
    archivedAt: archivedAt,
    createdAt: createdAt ?? DateTime.utc(2026, 1, 1),
    updatedAt: DateTime.utc(2026, 1, 1),
  );
}

Session _session(String id, DateTime date) {
  return Session(
    id: id,
    teacherId: 't1',
    groupId: 'g1',
    sessionDate: date,
    startTime: '16:00:00',
    durationMinutes: 60,
    kind: SessionKind.regular,
    status: SessionStatus.scheduled,
    createdAt: DateTime.utc(2026, 1, 1),
    updatedAt: DateTime.utc(2026, 1, 1),
  );
}

class _FakeService extends Fake implements SupabaseService {
  final List<({String name, Map<String, dynamic> params})> rpcCalls = [];
  int failuresBeforeSuccess = 0;

  @override
  Future<Map<String, dynamic>?> rpc(String name, Map<String, dynamic> params, {dynamic Function(Object)? classifyError}) async {
    rpcCalls.add((name: name, params: params));
    if (failuresBeforeSuccess > 0) {
      failuresBeforeSuccess--;
      throw AppError.network();
    }
    return null;
  }
}

class _StubScheduleRepository implements ScheduleRepository {
  List<Session> sessionsResult = [];
  List<Session>? sessionsAfterGeneration;
  int sessionsReads = 0;
  Completer<void>? sessionsGate;
  Completer<void>? holidaysGate;
  Completer<void>? generationGate;
  Object? generationError;
  Duration readDelay = Duration.zero;
  Duration generationDelay = Duration.zero;
  final List<String> started = [];
  final List<List<String>> ensureCalls = [];
  int resetCalls = 0;

  @override
  Future<List<Session>> sessionsInRange(
      String teacherId, DateTime from, DateTime to,) async {
    started.add('sessions');
    if (sessionsGate != null) await sessionsGate!.future;
    if (readDelay > Duration.zero) await Future<void>.delayed(readDelay);
    sessionsReads++;
    if (sessionsReads > 1 && sessionsAfterGeneration != null) {
      return sessionsAfterGeneration!;
    }
    return sessionsResult;
  }

  @override
  Future<List<Holiday>> holidays(String teacherId) async {
    started.add('holidays');
    if (holidaysGate != null) await holidaysGate!.future;
    if (readDelay > Duration.zero) await Future<void>.delayed(readDelay);
    return const [];
  }

  @override
  Future<void> ensureSessionsGenerated(
      String teacherId, List<Group> groups, List<String> monthStarts,) async {
    started.add('ensure');
    ensureCalls.add(List.of(monthStarts));
    if (generationGate != null) await generationGate!.future;
    if (generationDelay > Duration.zero) {
      await Future<void>.delayed(generationDelay);
    }
    final error = generationError;
    if (error != null) throw error;
  }

  @override
  void resetGenerationCache() => resetCalls++;

  @override
  Future<Session?> sessionById(String teacherId, String sessionId) async =>
      null;

  @override
  Future<void> generateTeacherSessions(String teacherId,
      {List<String>? months,}) async {}

  @override
  Future<Session> createExtraSession(
          String teacherId, ExtraSessionInput input,) async =>
      throw UnimplementedError();

  @override
  Future<void> cancelSession(String teacherId, String sessionId) async {}
}

class _StubGroupsRepository extends Fake implements GroupsRepository {
  _StubGroupsRepository(this.groups);

  final List<Group> groups;
  Completer<void>? gate;
  Duration delay = Duration.zero;
  final List<String> started = [];

  @override
  Future<List<Group>> list(String teacherId) async {
    started.add('groups');
    if (gate != null) await gate!.future;
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    return groups;
  }
}

void main() {
  group('منطق التوليد النقي (مرآة schedule/api.ts)', () {
    test('نافذة التوليد: الماضي + الحالي + القادم عبر حد السنة', () {
      expect(generationWindowMonths(DateTime(2026, 12, 10)),
          ['2026-11-01', '2026-12-01', '2027-01-01'],);
      expect(generationWindowMonths(DateTime(2027, 1, 15)),
          ['2026-12-01', '2027-01-01', '2027-02-01'],);
    });

    test('monthsCovering يغطي مدى أسبوع يعبر شهرين', () {
      expect(
        monthsCovering(DateTime(2026, 11, 29), DateTime(2026, 12, 5)),
        ['2026-11-01', '2026-12-01'],
      );
      expect(
        monthsCovering(DateTime(2026, 12, 6), DateTime(2026, 12, 12)),
        ['2026-12-01'],
      );
    });

    test('cairoDateStr: شتوي +2 وصيفي +3 وحدّا التوقيت الصيفي', () {
      // شتاء: 22:30Z = 00:30 اليوم التالي بالقاهرة
      expect(cairoDateStr(DateTime.utc(2026, 1, 15, 22, 30)), '2026-01-16');
      expect(cairoDateStr(DateTime.utc(2026, 1, 15, 21, 30)), '2026-01-15');
      // صيف: 21:30Z = 00:30 اليوم التالي (+3)
      expect(cairoDateStr(DateTime.utc(2026, 7, 15, 21, 30)), '2026-07-16');
      expect(cairoDateStr(DateTime.utc(2026, 7, 15, 20, 30)), '2026-07-15');
      // آخر جمعة في أبريل 2026 = 24 أبريل؛ قبلها +2 وبعد منتصف
      // ليلها المحلي +3
      expect(cairoDateStr(DateTime.utc(2026, 4, 23, 21, 30)), '2026-04-23');
      expect(cairoDateStr(DateTime.utc(2026, 4, 23, 22, 30)), '2026-04-24');
      // آخر خميس في أكتوبر 2026 = 29 أكتوبر؛ 21:30Z بعده +2
      expect(cairoDateStr(DateTime.utc(2026, 10, 29, 20, 30)), '2026-10-29');
      expect(cairoDateStr(DateTime.utc(2026, 10, 29, 21, 30)), '2026-10-29');
      expect(cairoDateStr(DateTime.utc(2026, 10, 29, 22, 30)), '2026-10-30');
    });

    test('أرضية الإنشاء: شهر ينتهي قبل إنشاء كل المجموعات لا يُطلب', () {
      final months = ['2026-11-01', '2026-12-01', '2027-01-01'];
      // مجموعة أُنشئت 5 ديسمبر: نوفمبر يسقط، ديسمبر يبقى
      expect(
        monthsToGenerate(
            [_group(createdAt: DateTime.utc(2026, 12, 5))], months,),
        ['2026-12-01', '2027-01-01'],
      );
      // مختلط: القديمة تحمي شهرها
      expect(
        monthsToGenerate([
          _group(id: 'old', createdAt: DateTime.utc(2026, 10, 1)),
          _group(id: 'new', createdAt: DateTime.utc(2026, 12, 5)),
        ], months,),
        months,
      );
      // كلها مؤرشفة: الشهور كما هي (الويب حرفيًا)
      expect(
        monthsToGenerate(
            [_group(archivedAt: DateTime.utc(2026, 6, 1))], months,),
        months,
      );
    });

    test('schedulableGroups: نشطة ذات أيام فقط', () {
      final groups = [
        _group(id: 'ok'),
        _group(id: 'no-days', days: const []),
        _group(id: 'archived', archivedAt: DateTime.utc(2026, 6, 1)),
      ];
      expect(schedulableGroups(groups).map((g) => g.id), ['ok']);
    });

    test('ذاكرة الجلسة: تعليم ومسح ومجموعة جديدة تعيد الشهر معلّقاً', () {
      final cache = GenerationCache();
      final months = ['2026-12-01', '2027-01-01'];
      expect(cache.pendingMonths('t1', [_group()], months), months);
      cache.markEnsured('t1', [_group()], months);
      expect(cache.pendingMonths('t1', [_group()], months), isEmpty);
      // مجموعة جديدة لم تُضمَن شهورها بعد
      expect(
        cache.pendingMonths('t1', [_group(), _group(id: 'g2')], months),
        months,
      );
      // مدرس آخر لا يرث الذاكرة
      expect(cache.pendingMonths('t2', [_group()], months), months);
      cache.reset();
      expect(cache.pendingMonths('t1', [_group()], months), months);
    });
  });

  group('ضمان الريبو (ensureSessionsGenerated)', () {
    ScheduleRepositoryImpl repoWith(_FakeService service) =>
        ScheduleRepositoryImpl(service, sleeper: (_) async {});

    test('استدعاء مجمّع واحد بـp_months، والثاني من الذاكرة بلا RPC',
        () async {
      final service = _FakeService();
      final repo = repoWith(service);
      final months = ['2026-11-01', '2026-12-01', '2027-01-01'];
      await repo.ensureSessionsGenerated('t1', [_group()], months);
      expect(service.rpcCalls, hasLength(1));
      expect(service.rpcCalls.single.name, 'generate_teacher_sessions');
      expect(service.rpcCalls.single.params,
          {'p_teacher_id': 't1', 'p_months': months},);
      await repo.ensureSessionsGenerated('t1', [_group()], months);
      expect(service.rpcCalls, hasLength(1));
      // زر التحديث يمسح الذاكرة فيعود الاستدعاء
      repo.resetGenerationCache();
      await repo.ensureSessionsGenerated('t1', [_group()], months);
      expect(service.rpcCalls, hasLength(2));
    });

    test('لا RPC بلا مجموعات نشطة ذات مواعيد أو كل الشهور تحت الأرضية',
        () async {
      final service = _FakeService();
      final repo = repoWith(service);
      await repo.ensureSessionsGenerated(
          't1', [_group(days: const [])], ['2026-12-01'],);
      await repo.ensureSessionsGenerated(
        't1',
        [_group(createdAt: DateTime.utc(2026, 12, 5))],
        ['2026-10-01', '2026-11-01'],
      );
      expect(service.rpcCalls, isEmpty);
    });

    test('الفشل يعيد المحاولة (MR-D57) ولا يعلّم شيئاً مضموناً', () async {
      final service = _FakeService()..failuresBeforeSuccess = 2;
      final repo = repoWith(service);
      await repo.ensureSessionsGenerated('t1', [_group()], ['2026-12-01']);
      expect(service.rpcCalls, hasLength(3));
      // نجح أخيراً فعُلّم الشهر
      await repo.ensureSessionsGenerated('t1', [_group()], ['2026-12-01']);
      expect(service.rpcCalls, hasLength(3));
    });

    test('فشل دائم: 4 محاولات ثم خطأ، والمحاولة القادمة تعيد الاستدعاء',
        () async {
      final service = _FakeService()..failuresBeforeSuccess = 99;
      final repo = repoWith(service);
      await expectLater(
        repo.ensureSessionsGenerated('t1', [_group()], ['2026-12-01']),
        throwsA(isA<AppError>()),
      );
      expect(service.rpcCalls, hasLength(4));
      service.failuresBeforeSuccess = 0;
      await repo.ensureSessionsGenerated('t1', [_group()], ['2026-12-01']);
      expect(service.rpcCalls, hasLength(5));
    });
  });

  group('فيوموديل الجدول (D132-ب)', () {
    // الخميس 10 ديسمبر 2026 — الأسبوع يبدأ الأحد 6 ديسمبر
    final today = DateTime(2026, 12, 10);
    final weekSession = _session('s1', DateTime(2026, 12, 6));

    ProviderContainer containerWith(
      _StubScheduleRepository schedule,
      _StubGroupsRepository groups,
    ) {
      final container = ProviderContainer(overrides: [
        scheduleRepositoryProvider.overrideWithValue(schedule),
        groupsRepositoryProvider.overrideWithValue(groups),
        currentTeacherIdProvider.overrideWith((ref) async => 't1'),
        nowProvider.overrideWithValue(() => today),
      ],);
      addTearDown(container.dispose);
      return container;
    }

    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    test('القراءات الثلاث تنطلق بالتوازي قبل اكتمال أي منها', () async {
      final schedule = _StubScheduleRepository()
        ..sessionsResult = [weekSession]
        ..sessionsGate = Completer<void>()
        ..holidaysGate = Completer<void>();
      final groups = _StubGroupsRepository([_group()])..gate = Completer<void>();
      final container = containerWith(schedule, groups);
      container.read(scheduleViewModelProvider);
      await settle();
      expect(schedule.started, containsAll(['sessions', 'holidays']));
      expect(groups.started, ['groups']);
      schedule.sessionsGate!.complete();
      schedule.holidaysGate!.complete();
      groups.gate!.complete();
      await settle();
      expect(container.read(scheduleViewModelProvider),
          isA<UiData<ScheduleData>>(),);
    });

    test('حصص موجودة: الشاشة تظهر قبل انتهاء التوليد ثم إعادة قراءة',
        () async {
      final fresh = _session('s2', DateTime(2026, 12, 9));
      final schedule = _StubScheduleRepository()
        ..sessionsResult = [weekSession]
        ..sessionsAfterGeneration = [weekSession, fresh]
        ..generationGate = Completer<void>();
      final container =
          containerWith(schedule, _StubGroupsRepository([_group()]));
      container.read(scheduleViewModelProvider);
      await settle();
      // التوليد ما زال معلّقاً والشاشة تعرض الحصص الموجودة
      final before = container.read(scheduleViewModelProvider);
      expect(before, isA<UiData<ScheduleData>>());
      expect((before as UiData<ScheduleData>).value.sessions, hasLength(1));
      expect(schedule.ensureCalls.single,
          ['2026-11-01', '2026-12-01', '2027-01-01'],);
      schedule.generationGate!.complete();
      await settle();
      final after = container.read(scheduleViewModelProvider);
      expect((after as UiData<ScheduleData>).value.sessions, hasLength(2));
      expect(schedule.sessionsReads, 2);
    });

    test('لا حصص: الانتظار حتى التوليد ثم حصص الشهر الجديد تظهر',
        () async {
      final schedule = _StubScheduleRepository()
        ..sessionsResult = []
        ..sessionsAfterGeneration = [weekSession]
        ..generationGate = Completer<void>();
      final container =
          containerWith(schedule, _StubGroupsRepository([_group()]));
      container.read(scheduleViewModelProvider);
      await settle();
      // لا قائمة ناقصة: ما زلنا على التحميل بانتظار التوليد
      expect(container.read(scheduleViewModelProvider),
          isA<UiLoading<ScheduleData>>(),);
      schedule.generationGate!.complete();
      await settle();
      final state = container.read(scheduleViewModelProvider);
      expect((state as UiData<ScheduleData>).value.sessions, hasLength(1));
    });

    test('فشل التوليد يظهر حالة خطأ مصممة ولو الحصص موجودة', () async {
      final schedule = _StubScheduleRepository()
        ..sessionsResult = [weekSession]
        ..generationError = AppError.network();
      final container =
          containerWith(schedule, _StubGroupsRepository([_group()]));
      container.read(scheduleViewModelProvider);
      await settle();
      final state = container.read(scheduleViewModelProvider);
      expect(state, isA<UiError<ScheduleData>>());
      expect((state as UiError<ScheduleData>).error.arbKey,
          'common_network_error',);
    });

    test('التنقّل لأسابيع بعيدة يضمن شهور مداها', () async {
      final schedule = _StubScheduleRepository()
        ..sessionsResult = [weekSession];
      final container =
          containerWith(schedule, _StubGroupsRepository([_group()]));
      final vm = container.read(scheduleViewModelProvider.notifier);
      await settle();
      // 8 أسابيع للأمام: أسبوع 31 يناير – 6 فبراير 2027
      for (var i = 0; i < 8; i++) {
        await vm.nextWeek();
      }
      expect(schedule.ensureCalls.last, contains('2027-02-01'));
      expect(schedule.ensureCalls.last, contains('2027-01-01'));
    });

    test('زر التحديث يمسح ذاكرة الجلسة ويعيد الضمان', () async {
      final schedule = _StubScheduleRepository()
        ..sessionsResult = [weekSession];
      final container =
          containerWith(schedule, _StubGroupsRepository([_group()]));
      final vm = container.read(scheduleViewModelProvider.notifier);
      await settle();
      final error = await vm.refreshFromGroups();
      expect(error, isNull);
      expect(schedule.resetCalls, 1);
      expect(schedule.ensureCalls, hasLength(2));
    });

    test('قياس: زمن ظهور الشاشة مع حصص موجودة = أبطأ قراءة لا مجموعها',
        () async {
      const delay = Duration(milliseconds: 120);
      final schedule = _StubScheduleRepository()
        ..sessionsResult = [weekSession]
        ..readDelay = delay
        ..generationDelay = delay;
      final groups = _StubGroupsRepository([_group()])..delay = delay;
      final container = containerWith(schedule, groups);
      final watch = Stopwatch()..start();
      container.read(scheduleViewModelProvider);
      while (container.read(scheduleViewModelProvider)
          is! UiData<ScheduleData>) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      watch.stop();
      // تسلسلياً قبل D132-ب: حصص+إجازات+مجموعات = 360ms على الأقل
      // قبل أي عرض (والتوليد لم يكن موجوداً أصلاً). متوازياً الآن:
      // ~120ms والتوليد لا يحبس العرض.
      // ignore: avoid_print
      print('D132-ب قياس زمن العرض: ${watch.elapsedMilliseconds}ms '
          '(تسلسلي مرجعي ≥360ms)');
      expect(watch.elapsedMilliseconds, lessThan(300));
    });
  });
}
