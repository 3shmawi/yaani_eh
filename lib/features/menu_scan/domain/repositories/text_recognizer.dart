import 'package:yaani_eh/core/network/result.dart';

/// Reads the lines of text in a photo, on the phone (Apple Vision on iOS,
/// ML Kit on Android). The photo and the text never leave the device.
abstract interface class TextRecognizer {
  /// The photo's lines, top to bottom; empty when it has no text.
  Future<Result<List<String>>> recognize(String imagePath);
}
