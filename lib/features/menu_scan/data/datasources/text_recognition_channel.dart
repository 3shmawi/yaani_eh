import 'package:flutter/services.dart';

/// The native text readers (`yaanieh/text_recognition`): Apple Vision in
/// ios/Runner/AppDelegate.swift, ML Kit in android/.../
/// TextRecognitionChannel.kt. Throws [PlatformException] with code
/// `unavailable` (Android: the model is still downloading), `unreadable`
/// (not an image) or `failed`.
class TextRecognitionChannel {
  const new([this.channel = const MethodChannel('yaanieh/text_recognition')]);

  final MethodChannel channel;

  Future<List<String>> recognize(String imagePath) async {
    final lines = await channel.invokeListMethod<Object?>('recognize', {
      'path': imagePath,
    });
    return [
      for (final line in lines ?? const <Object?>[])
        if (line is String) line,
    ];
  }
}
