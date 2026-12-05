package com.mohager.yaanieh

import android.content.Context
import android.net.Uri
import com.google.mlkit.common.MlKitException
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Reads the text in a menu photo, on the phone: ML Kit text recognition v2,
 * Latin script, with the model from Google Play services (nothing bundled;
 * developers.google.com/ml-kit/vision/text-recognition/v2/android, read
 * 2026-12-05). Dart side: lib/features/menu_scan/data/datasources/.
 *
 * `recognize {path}` → the lines, block by block (ML Kit's reading order).
 * The photo and its text never leave the phone and are never logged.
 */
object TextRecognitionChannel {
    private const val NAME = "yaanieh/text_recognition"

    fun register(messenger: BinaryMessenger, context: Context) {
        val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        MethodChannel(messenger, NAME).setMethodCallHandler { call, result ->
            if (call.method != "recognize") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val path = call.argument<String>("path")
            if (path.isNullOrEmpty()) {
                result.error("bad_args", "No photo path", null)
                return@setMethodCallHandler
            }
            val image = try {
                InputImage.fromFilePath(context, Uri.fromFile(File(path)))
            } catch (e: Exception) {
                result.error("unreadable", "The photo can't be read", null)
                return@setMethodCallHandler
            }
            recognizer.process(image)
                .addOnSuccessListener { text ->
                    result.success(text.textBlocks.flatMap { block -> block.lines.map { it.text } })
                }
                .addOnFailureListener { e ->
                    // The model is still downloading through Play services.
                    val code = if (e is MlKitException && e.errorCode == MlKitException.UNAVAILABLE) {
                        "unavailable"
                    } else {
                        "failed"
                    }
                    result.error(code, e.javaClass.simpleName, null)
                }
        }
    }
}
