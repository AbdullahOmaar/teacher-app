import 'dart:ui' show ErrorCallback, PlatformDispatcher;

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mister/core/data/app_database.dart';
import 'package:mister/core/data/database_recovery.dart';
import 'package:mister/core/error/error_sink.dart';
import 'package:mister/main.dart';

/// منفذ تسجيل للاختبارات — يجمع الأخطاء بدل إرسالها لأي حتة.
class _RecordingSink implements ErrorSink {
  final List<Object> errors = [];

  @override
  void report(Object error, StackTrace stackTrace) => errors.add(error);
}

void main() {
  group('openAppDatabaseWithRecovery — شبكة أمان فتح القاعدة', () {
    test('مسار النجاح: فتح ومسبار من أول مرة — بلا حذف وبلا إبلاغ', () async {
      final sink = _RecordingSink();
      var resets = 0;
      final db = await openAppDatabaseWithRecovery(
        sink: sink,
        openDatabase: () async => AppDatabase(NativeDatabase.memory()),
        resetStorage: () async => resets++,
      );
      expect(resets, 0);
      expect(sink.errors, isEmpty);
      await db.close();
    });

    test('قاعدة تالفة: الفتح يرمي مرة → حذف وفتح نظيف ينجح', () async {
      final sink = _RecordingSink();
      var opens = 0;
      var resets = 0;
      final db = await openAppDatabaseWithRecovery(
        sink: sink,
        openDatabase: () async {
          opens++;
          if (opens == 1) throw StateError('database file is corrupt');
          return AppDatabase(NativeDatabase.memory());
        },
        resetStorage: () async => resets++,
      );
      expect(opens, 2);
      expect(resets, 1);
      expect(sink.errors, hasLength(1));
      await db.close();
    });

    test('فشل المسبار (هجرة مكسورة): إغلاق وحذف وإعادة فتح', () async {
      final sink = _RecordingSink();
      var opens = 0;
      var probes = 0;
      var resets = 0;
      final db = await openAppDatabaseWithRecovery(
        sink: sink,
        openDatabase: () async {
          opens++;
          return AppDatabase(NativeDatabase.memory());
        },
        resetStorage: () async => resets++,
        probeDatabase: (db) async {
          probes++;
          if (probes == 1) throw StateError('migration failed');
        },
      );
      expect(opens, 2);
      expect(probes, 2);
      expect(resets, 1);
      expect(sink.errors, hasLength(1));
      await db.close();
    });

    test('فشل مزدوج: استثناء إقلاع بعد محاولة الاسترداد الواحدة', () async {
      final sink = _RecordingSink();
      var opens = 0;
      var resets = 0;
      await expectLater(
        openAppDatabaseWithRecovery(
          sink: sink,
          openDatabase: () async {
            opens++;
            throw StateError('still corrupt');
          },
          resetStorage: () async => resets++,
        ),
        throwsA(isA<BootstrapDatabaseException>()),
      );
      expect(opens, 2);
      expect(resets, 1);
      // الفشلان اتبلّغ عنهم — لا ابتلاع صامت.
      expect(sink.errors, hasLength(2));
    });

    test('فشل الحذف نفسه لا يمنع محاولة الفتح الأخيرة', () async {
      final sink = _RecordingSink();
      var opens = 0;
      final db = await openAppDatabaseWithRecovery(
        sink: sink,
        openDatabase: () async {
          opens++;
          if (opens == 1) throw StateError('corrupt');
          return AppDatabase(NativeDatabase.memory());
        },
        resetStorage: () async => throw StateError('delete failed'),
      );
      expect(opens, 2);
      // خطأ الفتح + خطأ الحذف — الاتنين اتبلّغ عنهم.
      expect(sink.errors, hasLength(2));
      await db.close();
    });
  });

  group('installGlobalErrorHandlers — ملتقط الأخطاء العام', () {
    final recording = _RecordingSink();
    late ErrorSink previousSink;
    late FlutterExceptionHandler? previousFlutterHandler;
    late ErrorCallback? previousPlatformHandler;

    setUp(() {
      recording.errors.clear();
      previousSink = appErrorSink;
      previousFlutterHandler = FlutterError.onError;
      previousPlatformHandler = PlatformDispatcher.instance.onError;
      appErrorSink = recording;
      installGlobalErrorHandlers();
    });

    tearDown(() {
      appErrorSink = previousSink;
      FlutterError.onError = previousFlutterHandler;
      PlatformDispatcher.instance.onError = previousPlatformHandler;
    });

    test('خطأ إطار فلاتر يصل للمنفذ', () {
      FlutterError.onError!(
        FlutterErrorDetails(exception: StateError('ui boom')),
      );
      expect(recording.errors, hasLength(1));
      expect(recording.errors.single, isA<StateError>());
    });

    test('خطأ منصة غير متزامن يصل للمنفذ ويُبتلع كمعالَج', () {
      final handled = PlatformDispatcher.instance.onError!(
        StateError('platform boom'),
        StackTrace.empty,
      );
      expect(handled, isTrue);
      expect(recording.errors, hasLength(1));
    });
  });

  testWidgets('BootstrapErrorApp: رسالة مترجمة وزر يعيد المحاولة مرة واحدة', (
    tester,
  ) async {
    var retries = 0;
    await tester.pumpWidget(BootstrapErrorApp(onRetry: () async => retries++));
    await tester.pumpAndSettle();
    expect(find.text('حصلت مشكلة غير متوقعة'), findsOneWidget);
    expect(find.text('إعادة المحاولة'), findsOneWidget);
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pump();
    expect(retries, 1);
  });
}
