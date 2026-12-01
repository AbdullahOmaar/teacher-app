import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/services.dart';
import 'package:mister/features/push/data/push_lifecycle_service.dart';
import 'package:mister/features/push/data/push_messaging_gateway.dart';
import 'package:mister/features/push/data/push_token_repository.dart';

/// خدمة وهمية — أعضاء الريبو المستخدمة مُجاوَزة كلها في العدّاد أسفله.
class _DummyService implements SupabaseService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _DummyGateway implements PushMessagingGateway {
  @override
  Future<String?> currentToken() async => null;

  @override
  Stream<String> get tokenRefreshes => const Stream.empty();

  @override
  Future<bool> requestPermission() async => false;
}

class _StreamGateway implements PushMessagingGateway {
  _StreamGateway(this.refreshController);

  final StreamController<String> refreshController;

  @override
  Future<String?> currentToken() async => 'tok';

  @override
  Stream<String> get tokenRefreshes => refreshController.stream;

  @override
  Future<bool> requestPermission() async => true;
}

/// ريبو عدّاد — يرث الحقيقي فوق خدمة/بوابة وهميتين ويعدّ النداءات،
/// وبث التجديد من متحكم الاختبار مباشرة.
class CountingPushTokenRepository extends PushTokenRepository {
  CountingPushTokenRepository(this.refreshController)
      : super(_DummyService(), _DummyGateway());

  final StreamController<String> refreshController;
  int registerCalls = 0;
  int unregisterCalls = 0;

  @override
  Stream<String> get tokenRefreshes => refreshController.stream;

  @override
  Future<bool> registerCurrentDevice() async {
    registerCalls++;
    return true;
  }

  @override
  Future<void> unregisterCurrentDevice() async {
    unregisterCalls++;
  }
}

void main() {
  group('PushLifecycleService (F3-T13)', () {
    test('flag off (default): factories never invoked — zero calls', () async {
      var repositoryFactoryCalls = 0;
      var authFactoryCalls = 0;
      final service = PushLifecycleService(
        repository: () {
          repositoryFactoryCalls++;
          return CountingPushTokenRepository(StreamController<String>());
        },
        authStateChanges: () {
          authFactoryCalls++;
          return StreamController<bool>().stream;
        },
      );
      await pumpEventQueue();
      expect(repositoryFactoryCalls, 0);
      expect(authFactoryCalls, 0);
      service.dispose();
    });

    test(
        'enabled: sign-in registers, refresh re-registers, sign-out '
        'unregisters', () async {
      final auth = StreamController<bool>();
      final refreshes = StreamController<String>();
      final repository = CountingPushTokenRepository(refreshes);
      final service = PushLifecycleService(
        repository: () => repository,
        authStateChanges: () => auth.stream,
        enabled: true,
      );

      // تجديد قبل أي دخول: لا تسجيل.
      refreshes.add('tok-0');
      await pumpEventQueue();
      expect(repository.registerCalls, 0);

      // دخول/استئناف جلسة: تسجيل.
      auth.add(true);
      await pumpEventQueue();
      expect(repository.registerCalls, 1);

      // تجديد توكن أثناء الدخول: إعادة تسجيل.
      refreshes.add('tok-1');
      await pumpEventQueue();
      expect(repository.registerCalls, 2);

      // خروج: إلغاء تسجيل.
      auth.add(false);
      await pumpEventQueue();
      expect(repository.unregisterCalls, 1);

      // تجديد بعد الخروج: لا تسجيل.
      refreshes.add('tok-2');
      await pumpEventQueue();
      expect(repository.registerCalls, 2);

      // بعد التخلص: لا أي نداء.
      service.dispose();
      auth.add(true);
      await pumpEventQueue();
      expect(repository.registerCalls, 2);

      await auth.close();
      await refreshes.close();
    });

    test('repository tokenRefreshes passes through the gateway stream',
        () async {
      final refreshes = StreamController<String>();
      final repository = PushTokenRepository(
        _DummyService(),
        _StreamGateway(refreshes),
        enabled: true,
      );
      final expectation = expectLater(
        repository.tokenRefreshes,
        emitsInOrder(['tok-a', 'tok-b']),
      );
      refreshes.add('tok-a');
      refreshes.add('tok-b');
      await expectation;
      await refreshes.close();
    });
  });
}
