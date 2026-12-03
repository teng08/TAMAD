package com.tamad.tamad

import com.googlecode.tesseract.android.TessBaseAPI
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val ocrWorker = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.tamad.tamad/ocr")
            .setMethodCallHandler { call, result ->
                if (call.method != "recognize") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val imagePath = call.argument<String>("imagePath")
                if (imagePath.isNullOrBlank()) {
                    result.error("invalid_image", "An image path is required.", null)
                    return@setMethodCallHandler
                }
                ocrWorker.execute {
                    try {
                        val dataPath = prepareModel()
                        val tess = TessBaseAPI()
                        val text = try {
                            if (!tess.init(dataPath.absolutePath, "eng")) {
                                throw IllegalStateException("The bundled OCR model could not initialize.")
                            }
                            tess.setImage(File(imagePath))
                            tess.getUTF8Text() ?: ""
                        } finally {
                            tess.recycle()
                        }
                        runOnUiThread { result.success(text) }
                    } catch (error: Exception) {
                        runOnUiThread {
                            result.error("ocr_failed", error.message ?: "OCR failed.", null)
                        }
                    }
                }
            }
    }

    private fun prepareModel(): File {
        val dataPath = File(filesDir, "tesseract")
        val tessdata = File(dataPath, "tessdata")
        if (!tessdata.isDirectory && !tessdata.mkdirs()) {
            throw IllegalStateException("Could not create local OCR storage.")
        }
        val model = File(tessdata, "eng.traineddata")
        if (model.length() != 4113088L) {
            val assetKey = FlutterInjector.instance().flutterLoader()
                .getLookupKeyForAsset("assets/tessdata/eng.traineddata")
            val staging = File(tessdata, "eng.traineddata.tmp")
            assets.open(assetKey).use { input ->
                staging.outputStream().use { output -> input.copyTo(output) }
            }
            if (model.exists() && !model.delete()) {
                throw IllegalStateException("The old OCR model could not be replaced.")
            }
            if (staging.length() != 4113088L || !staging.renameTo(model)) {
                staging.delete()
                throw IllegalStateException("The bundled OCR model could not be installed.")
            }
        }
        return dataPath
    }

    override fun onDestroy() {
        ocrWorker.shutdown()
        super.onDestroy()
    }
}
