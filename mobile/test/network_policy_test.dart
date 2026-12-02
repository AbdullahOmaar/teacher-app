import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/network_policy.dart';
import 'package:mister/core/error/app_error.dart';
import 'package:mister/core/error/supabase_error_mapper.dart';

/// إصلاح OFF-02: مهلات الشبكة الموحّدة — الآلية + سطح الخطأ.
void main() {
  group('NetworkPolicy values', () {
    test('all timeouts are positive', () {
      expect(NetworkPolicy.read, greaterThan(Duration.zero));
      expect(NetworkPolicy.write, greaterThan(Duration.zero));
      expect(NetworkPolicy.upload, greaterThan(Duration.zero));
      expect(NetworkPolicy.function, greaterThan(Duration.zero));
    });

    test('reads are the tightest; uploads/functions get the documented '
        'longer ceiling', () {
      expect(NetworkPolicy.read <= NetworkPolicy.write, isTrue);
      expect(NetworkPolicy.write < NetworkPolicy.upload, isTrue);
      expect(NetworkPolicy.upload, NetworkPolicy.function);
    });
  });

  group('NetworkTimeout mechanism', () {
    test('a hanging call fails with TimeoutException once the policy '
        'duration elapses', () async {
      final hanging = Completer<int>().future.withTimeoutPolicy(
            const Duration(milliseconds: 30),
          );
      await expectLater(hanging, throwsA(isA<TimeoutException>()));
    });

    test('a hanging call maps end-to-end to the designed timeout error '
        '(kind + ARB key)', () async {
      Object? caught;
      try {
        await Completer<int>()
            .future
            .withTimeoutPolicy(const Duration(milliseconds: 30));
      } catch (e) {
        caught = e;
      }
      expect(caught, isA<TimeoutException>());
      final mapped = mapSupabaseError(caught!);
      expect(mapped.kind, AppErrorKind.timeout);
      expect(mapped.arbKey, 'common_timeout');
    });

    test('a fast call passes through untouched under every named timeout',
        () async {
      expect(await Future<int>.value(7).withReadTimeout(), 7);
      expect(await Future<int>.value(7).withWriteTimeout(), 7);
      expect(await Future<int>.value(7).withUploadTimeout(), 7);
      expect(await Future<int>.value(7).withFunctionTimeout(), 7);
    });

    test('a real error is not swallowed by the timeout wrapper', () async {
      await expectLater(
        Future<int>.error(StateError('boom')).withReadTimeout(),
        throwsStateError,
      );
    });
  });

  group('mapSupabaseError timeout branch', () {
    test('TimeoutException maps explicitly to common_timeout', () {
      final mapped = mapSupabaseError(TimeoutException('slow'));
      expect(mapped.kind, AppErrorKind.timeout);
      expect(mapped.arbKey, 'common_timeout');
    });
  });
}
