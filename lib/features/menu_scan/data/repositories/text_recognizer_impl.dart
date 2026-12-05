import 'package:yaani_eh/core/network/result.dart';
import 'package:yaani_eh/features/menu_scan/data/datasources/text_recognition_channel.dart';
import 'package:yaani_eh/features/menu_scan/domain/repositories/text_recognizer.dart';

/// The native readers, behind [guard]: `unavailable` (Play services is
/// still fetching the model) is a `TimeoutFailure`, retried once after two
/// seconds; `unreadable` (not an image) a `ValidationFailure`; anything else
/// is unexpected and reported to monitoring (no photo, no text).
class TextRecognizerImpl implements TextRecognizer {
  const new(this._channel);

  final TextRecognitionChannel _channel;

  /// A big photo takes a second or two on an older phone.
  static const timeout = Duration(seconds: 20);

  @override
  Future<Result<List<String>>> recognize(String imagePath) => guard(
    () => _channel.recognize(imagePath),
    retries: 1,
    delay: const Duration(seconds: 2),
  );
}
