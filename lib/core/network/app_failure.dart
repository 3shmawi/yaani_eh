import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show HttpExceptionWithStatus;
import 'package:http/http.dart' show ClientException;
import 'package:yaani_eh/core/backend/backend_errors.dart';

/// Every error the UI can show, independent of where it came from
/// (the backend, HTTP, platform). Repositories return these inside a `Result`
/// instead of throwing.
@immutable
sealed class AppFailure implements Exception {
  const new([this.cause]);

  /// The original error, for logs and monitoring — never shown to users.
  final Object? cause;

  /// Worth retrying automatically (the device or server may recover).
  bool get isRetryable => false;

  /// Maps any thrown error to a failure.
  static AppFailure from(Object error) => switch (error) {
    AppFailure() => error,
    // A file download (photos, clips) that the server answered.
    HttpExceptionWithStatus(statusCode: 401 || 403) => UnauthorizedFailure(
      error,
    ),
    HttpExceptionWithStatus(:final statusCode)
        when statusCode >= 400 && statusCode < 500 =>
      NotFoundFailure(error),
    HttpExceptionWithStatus(:final statusCode) when statusCode >= 500 =>
      ServerFailure(error),
    // http's ClientException wraps "Failed host lookup" and friends.
    SocketException() ||
    HttpException() ||
    ClientException() => NetworkFailure(error),
    TimeoutException() => TimeoutFailure(error),
    FormatException() => ValidationFailure(error),
    // The phone said no (image_picker: camera_access_denied,
    // photo_access_denied).
    PlatformException(:final code) when code.endsWith('_access_denied') =>
      PermissionFailure(error),
    // A native reader that isn't ready yet (menu_scan: ML Kit's model is
    // still downloading), or a file that isn't an image.
    PlatformException(code: 'unavailable') => TimeoutFailure(error),
    PlatformException(code: 'unreadable') => ValidationFailure(error),
    // Backend errors (Supabase): core/backend/backend_errors.dart.
    _ => backendFailure(error) ?? UnknownFailure(error),
  };
}

/// No internet or the host can't be reached.
final class NetworkFailure extends AppFailure {
  const new([super.cause]);

  @override
  bool get isRetryable => true;
}

final class TimeoutFailure extends AppFailure {
  const new([super.cause]);

  @override
  bool get isRetryable => true;
}

/// Not signed in, session expired, or not allowed (RLS).
final class UnauthorizedFailure extends AppFailure {
  const new([super.cause]);
}

final class NotFoundFailure extends AppFailure {
  const new([super.cause]);
}

/// Invalid input or data in an unexpected shape.
final class ValidationFailure extends AppFailure {
  const new([super.cause]);
}

/// The person said no to something the phone asks about (the camera, the
/// photos). Not a bug: the screen explains how to allow it.
final class PermissionFailure extends AppFailure {
  const new([super.cause]);
}

final class ServerFailure extends AppFailure {
  const new([super.cause]);

  @override
  bool get isRetryable => true;
}

final class UnknownFailure extends AppFailure {
  const new([super.cause]);
}

/// An error that only means "no network right now" or "the server was down
/// for a moment": no connection, a timeout, or a gateway or server that
/// answered 502/503/504. Not a bug: the app already shows offline or
/// retries, so `Monitoring` never reports it (and Sentry's `beforeSend`
/// drops it). A 500, a permission error or anything unexpected is still
/// reported.
bool isOutage(Object error) =>
    backendOutage(error) ||
    switch (error) {
      // A file download (photos, clips) whose server was down.
      HttpExceptionWithStatus(:final statusCode) => const {
        502,
        503,
        504,
      }.contains(statusCode),
      _ => switch (AppFailure.from(error)) {
        NetworkFailure() || TimeoutFailure() => true,
        _ => false,
      },
    };
