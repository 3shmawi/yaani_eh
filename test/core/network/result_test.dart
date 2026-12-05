import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show HttpExceptionWithStatus;
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:yaani_eh/core/network/app_failure.dart';
import 'package:yaani_eh/core/network/result.dart';

void main() {
  group('AppFailure.from', () {
    test('maps answered file downloads by status (photos, clips)', () {
      AppFailure of(int status) =>
          AppFailure.from(HttpExceptionWithStatus(status, 'x'));
      expect(of(404), isA<NotFoundFailure>());
      expect(of(400), isA<NotFoundFailure>());
      expect(of(401), isA<UnauthorizedFailure>());
      expect(of(403), isA<UnauthorizedFailure>());
      expect(of(503), isA<ServerFailure>());
      expect(of(404).isRetryable, isFalse);
      expect(of(503).isRetryable, isTrue);
    });

    test('maps platform and Supabase errors', () {
      expect(
        AppFailure.from(const SocketException('offline')),
        isA<NetworkFailure>(),
      );
      expect(AppFailure.from(TimeoutException('slow')), isA<TimeoutFailure>());
      expect(
        AppFailure.from(const AuthException('expired')),
        isA<UnauthorizedFailure>(),
      );
      expect(
        AppFailure.from(
          const PostgrestException(message: 'x', code: 'PGRST116'),
        ),
        isA<NotFoundFailure>(),
      );
      expect(
        AppFailure.from(const PostgrestException(message: 'x', code: '42501')),
        isA<UnauthorizedFailure>(),
      );
      expect(
        AppFailure.from(const PostgrestException(message: 'x', code: '22P02')),
        isA<ValidationFailure>(),
      );
      expect(
        AppFailure.from(const PostgrestException(message: 'x', code: '500')),
        isA<ServerFailure>(),
      );
      expect(AppFailure.from(StateError('?')), isA<UnknownFailure>());
    });

    test('platform errors: refused, not ready yet, not an image', () {
      for (final code in ['camera_access_denied', 'photo_access_denied']) {
        expect(
          AppFailure.from(PlatformException(code: code)),
          isA<PermissionFailure>(),
        );
      }
      final notReady = AppFailure.from(PlatformException(code: 'unavailable'));
      expect(notReady, isA<TimeoutFailure>());
      expect(notReady.isRetryable, isTrue);
      expect(
        AppFailure.from(PlatformException(code: 'unreadable')),
        isA<ValidationFailure>(),
      );
      expect(
        AppFailure.from(PlatformException(code: 'failed')),
        isA<UnknownFailure>(),
      );
      expect(const PermissionFailure().isRetryable, isFalse);
    });
  });

  group('guard', () {
    test('wraps a value in Success', () async {
      final result = await guard(() async => 42);
      expect(result, isA<Success<int>>());
      expect((result as Success<int>).value, 42);
    });

    test('retries retryable failures, then succeeds', () async {
      var calls = 0;
      final result = await guard(() async {
        calls++;
        if (calls < 3) throw const SocketException('flaky');
        return 'ok';
      }, delay: Duration.zero);

      expect(calls, 3);
      expect(result, isA<Success<String>>());
    });

    test('gives up after the retries with the failure', () async {
      var calls = 0;
      final result = await guard<void>(
        () async {
          calls++;
          throw const SocketException('down');
        },
        retries: 1,
        delay: Duration.zero,
      );

      expect(calls, 2);
      expect((result as Failed<void>).failure, isA<NetworkFailure>());
    });

    test('does not retry errors that will not recover', () async {
      var calls = 0;
      final result = await guard<void>(() async {
        calls++;
        throw const AuthException('expired');
      }, delay: Duration.zero);

      expect(calls, 1);
      expect((result as Failed<void>).failure, isA<UnauthorizedFailure>());
    });

    test('fold picks the right branch', () {
      const Result<int> ok = Success(1);
      const Result<int> failed = Failed(NotFoundFailure());
      String describe(Result<int> r) =>
          r.fold(onSuccess: (v) => 'value $v', onFailure: (f) => 'failure');
      expect(describe(ok), 'value 1');
      expect(describe(failed), 'failure');
    });
  });
}
