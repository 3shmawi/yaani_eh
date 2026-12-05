import 'dart:async';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:yaani_eh/core/network/app_failure.dart';
import 'package:yaani_eh/core/network/result.dart';
import 'package:yaani_eh/features/menu_scan/domain/repositories/menu_photos.dart';
import 'package:yaani_eh/features/menu_scan/domain/repositories/text_recognizer.dart';
import 'package:yaani_eh/features/menu_scan/presentation/menu_scan_controller.dart';

/// A menu as the phone reads it off a photo: a café board with prices.
const sampleMenuLines = [
  'COFFEE BAR',
  'Espresso ......... 45',
  'Cortado            60',
  'Flat White         75',
  'Spanish Latte      85',
  'Iced Spanish Latte 95',
  'Croissant          40',
  'Cold Brew - 80 EGP',
];

/// The camera without a camera: [next] is what the next pick returns
/// (a path, null for "backed out", or a failure).
class FakeMenuPhotos implements MenuPhotos {
  Result<String?> next = const Success('/tmp/menu.jpg');
  String? lost;
  final picked = <PhotoSource>[];
  final discarded = <String>[];

  /// Waits before answering (a demo shows the camera's moment).
  Duration delay = Duration.zero;

  @override
  Future<Result<String?>> pick(PhotoSource source) async {
    picked.add(source);
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    return next;
  }

  @override
  Future<String?> recoverLost() async => lost;

  @override
  Future<void> discard(String path) async => discarded.add(path);
}

/// Reads [lines] off any photo, or fails with [failWith].
class FakeTextRecognizer implements TextRecognizer {
  List<String> lines = sampleMenuLines;
  AppFailure? failWith;
  final read = <String>[];

  /// Completes the reading when set (to see the "reading" state).
  Completer<void>? gate;
  Duration delay = Duration.zero;

  @override
  Future<Result<List<String>>> recognize(String imagePath) async {
    read.add(imagePath);
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    await gate?.future;
    final failure = failWith;
    return failure == null ? Success(lines) : Failed(failure);
  }
}

List<Override> menuScanOverrides({
  FakeMenuPhotos? photos,
  FakeTextRecognizer? recognizer,
  bool enabled = true,
}) => [
  menuPhotosProvider.overrideWithValue(photos ?? FakeMenuPhotos()),
  textRecognizerProvider.overrideWithValue(recognizer ?? FakeTextRecognizer()),
  menuScannerEnabledProvider.overrideWith((ref) async => enabled),
];
