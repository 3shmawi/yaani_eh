import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaani_eh/core/network/app_failure.dart';
import 'package:yaani_eh/core/network/result.dart';
import 'package:yaani_eh/features/menu_scan/data/datasources/text_recognition_channel.dart';
import 'package:yaani_eh/features/menu_scan/data/repositories/text_recognizer_impl.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('yaanieh/text_recognition');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const recognizer = TextRecognizerImpl(TextRecognitionChannel());
  final calls = <MethodCall>[];

  void answer(Object? Function(MethodCall call) handler) {
    calls.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return handler(call);
    });
  }

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('sends the path and returns the lines, strings only', () async {
    answer((_) => ['Latte 45', 42, null, 'Mocha']);
    final result = await recognizer.recognize('/tmp/menu.jpg');
    expect(calls.single.method, 'recognize');
    expect(calls.single.arguments, {'path': '/tmp/menu.jpg'});
    expect((result as Success<List<String>>).value, ['Latte 45', 'Mocha']);
  });

  test('no text: an empty list, not a failure', () async {
    answer((_) => null);
    final result = await recognizer.recognize('/tmp/blank.jpg');
    expect((result as Success<List<String>>).value, isEmpty);
  });

  test('not an image: a validation failure, not retried', () async {
    answer((_) => throw PlatformException(code: 'unreadable'));
    final result = await recognizer.recognize('/tmp/menu.txt');
    expect((result as Failed).failure, isA<ValidationFailure>());
    expect(calls, hasLength(1));
  });

  test('the model is still downloading: retried once, then a timeout', () {
    fakeAsync((async) {
      answer((_) => throw PlatformException(code: 'unavailable'));
      Result<List<String>>? result;
      unawaited(recognizer.recognize('/tmp/menu.jpg').then((r) => result = r));
      async.elapse(const Duration(seconds: 3));
      expect(calls, hasLength(2));
      expect((result! as Failed).failure, isA<TimeoutFailure>());
    });
  });

  test('anything else is an unknown failure', () async {
    answer((_) => throw PlatformException(code: 'failed'));
    final result = await recognizer.recognize('/tmp/menu.jpg');
    expect((result as Failed).failure, isA<UnknownFailure>());
  });

  test('a phone without the channel fails safely', () async {
    // No handler: MissingPluginException.
    final result = await recognizer.recognize('/tmp/menu.jpg');
    expect(result, isA<Failed<List<String>>>());
  });
}
