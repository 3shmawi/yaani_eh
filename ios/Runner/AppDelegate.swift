import Flutter
import UIKit
import Vision

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // The menu scanner reads menu photos on the phone.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "TextRecognitionPlugin") {
      TextRecognitionPlugin.register(with: registrar)
    }
  }
}

/// Reads the text in a menu photo, on the phone, with Apple's Vision
/// framework (`VNRecognizeTextRequest`, built into iOS: nothing added to
/// the app; developer.apple.com/documentation/vision/vnrecognizetextrequest,
/// read 2026-12-05). Dart side: lib/features/menu_scan/data/datasources/.
///
/// `recognize {path}` → the lines, top to bottom. The photo and its text
/// never leave the phone and are never logged.
final class TextRecognitionPlugin: NSObject, FlutterPlugin {
  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "yaanieh/text_recognition",
      binaryMessenger: registrar.messenger()
    )
    registrar.addMethodCallDelegate(TextRecognitionPlugin(), channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "recognize" else {
      result(FlutterMethodNotImplemented)
      return
    }
    guard let args = call.arguments as? [String: Any],
      let path = args["path"] as? String, !path.isEmpty
    else {
      result(FlutterError(code: "bad_args", message: "No photo path", details: nil))
      return
    }
    DispatchQueue.global(qos: .userInitiated).async {
      let answer = Self.recognize(path: path)
      DispatchQueue.main.async { result(answer) }
    }
  }

  private static func recognize(path: String) -> Any {
    guard let image = UIImage(contentsOfFile: path), let cgImage = image.cgImage else {
      return FlutterError(code: "unreadable", message: "The photo can't be read", details: nil)
    }
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    // Menu names are Italian, French, Spanish…: an English dictionary would
    // "correct" them. The app's matching already allows one typo.
    request.usesLanguageCorrection = false
    let handler = VNImageRequestHandler(
      cgImage: cgImage,
      orientation: CGImagePropertyOrientation(image.imageOrientation),
      options: [:]
    )
    do {
      try handler.perform([request])
    } catch {
      return FlutterError(code: "failed", message: String(describing: type(of: error)), details: nil)
    }
    // Vision's origin is the bottom-left corner: higher lines first.
    return (request.results ?? [])
      .sorted { $0.boundingBox.midY > $1.boundingBox.midY }
      .compactMap { $0.topCandidates(1).first?.string }
  }
}

extension CGImagePropertyOrientation {
  init(_ orientation: UIImage.Orientation) {
    switch orientation {
    case .up: self = .up
    case .upMirrored: self = .upMirrored
    case .down: self = .down
    case .downMirrored: self = .downMirrored
    case .left: self = .left
    case .leftMirrored: self = .leftMirrored
    case .right: self = .right
    case .rightMirrored: self = .rightMirrored
    @unknown default: self = .up
    }
  }
}
