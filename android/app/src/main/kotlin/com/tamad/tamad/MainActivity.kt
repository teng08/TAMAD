package com.tamad.tamad

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.pdf.PdfRenderer
import android.media.ExifInterface
import android.os.ParcelFileDescriptor
import com.googlecode.tesseract.android.TessBaseAPI
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.UUID
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val worker = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, "com.tamad.tamad/ocr")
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
                worker.execute {
                    var bitmap: Bitmap? = null
                    try {
                        val dataPath = prepareModel()
                        bitmap = decodeOrientedBitmap(imagePath)
                            ?: throw IllegalStateException("Could not decode image for OCR.")
                        val tess = TessBaseAPI()
                        val text = try {
                            if (!tess.init(dataPath.absolutePath, "eng")) {
                                throw IllegalStateException("The bundled OCR model could not initialize.")
                            }
                            tess.setImage(bitmap)
                            tess.getUTF8Text() ?: ""
                        } finally {
                            tess.recycle()
                        }
                        runOnUiThread { result.success(text) }
                    } catch (error: Exception) {
                        runOnUiThread {
                            result.error("ocr_failed", error.message ?: "OCR failed.", null)
                        }
                    } finally {
                        bitmap?.recycle()
                    }
                }
            }

        MethodChannel(messenger, "com.tamad.tamad/pdf_render")
            .setMethodCallHandler { call, result ->
                if (call.method != "renderPages") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val pdfPath = call.argument<String>("pdfPath")
                val maxPages = call.argument<Int>("maxPages") ?: 30
                if (pdfPath.isNullOrBlank() || !File(pdfPath).exists()) {
                    result.error("invalid_pdf", "PDF file is missing.", null)
                    return@setMethodCallHandler
                }
                worker.execute {
                    try {
                        val outDir = File(cacheDir, "tamad_pdf_render_${UUID.randomUUID()}")
                        if (!outDir.mkdirs()) {
                            throw IllegalStateException("Could not create temporary render directory.")
                        }
                        val renderedPaths = mutableListOf<String>()
                        ParcelFileDescriptor.open(File(pdfPath), ParcelFileDescriptor.MODE_READ_ONLY).use { pfd ->
                            PdfRenderer(pfd).use { renderer ->
                                val count = minOf(renderer.pageCount, maxPages.coerceAtLeast(1))
                                for (i in 0 until count) {
                                    renderer.openPage(i).use { page ->
                                        val pageW = page.width.coerceAtLeast(1)
                                        val pageH = page.height.coerceAtLeast(1)
                                        val scale = minOf(2.0f, 2400f / pageW, 3400f / pageH)
                                        val width = (pageW * scale).toInt().coerceAtLeast(1)
                                        val height = (pageH * scale).toInt().coerceAtLeast(1)
                                        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                                        try {
                                            val canvas = Canvas(bitmap)
                                            canvas.drawColor(Color.WHITE)
                                            page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                                            val outFile = File(outDir, String.format("page_%03d.jpg", i + 1))
                                            FileOutputStream(outFile).use { stream ->
                                                bitmap.compress(Bitmap.CompressFormat.JPEG, 90, stream)
                                            }
                                            renderedPaths.add(outFile.absolutePath)
                                        } finally {
                                            bitmap.recycle()
                                        }
                                    }
                                }
                            }
                        }
                        runOnUiThread { result.success(renderedPaths) }
                    } catch (error: Exception) {
                        runOnUiThread {
                            result.error("render_failed", error.message ?: "Could not render PDF pages.", null)
                        }
                    }
                }
            }
    }

    private fun decodeOrientedBitmap(imagePath: String): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(imagePath, bounds)
        val maxDim = maxOf(bounds.outWidth, bounds.outHeight)
        var sampleSize = 1
        while (maxDim / sampleSize > 3200) {
            sampleSize *= 2
        }
        val opts = BitmapFactory.Options().apply { inSampleSize = sampleSize }
        val raw = BitmapFactory.decodeFile(imagePath, opts) ?: return null
        val matrix = Matrix()
        try {
            val exif = ExifInterface(imagePath)
            when (exif.getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)) {
                ExifInterface.ORIENTATION_ROTATE_90 -> matrix.postRotate(90f)
                ExifInterface.ORIENTATION_ROTATE_180 -> matrix.postRotate(180f)
                ExifInterface.ORIENTATION_ROTATE_270 -> matrix.postRotate(270f)
                ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> matrix.postScale(-1f, 1f)
                ExifInterface.ORIENTATION_FLIP_VERTICAL -> matrix.postScale(1f, -1f)
                ExifInterface.ORIENTATION_TRANSPOSE -> {
                    matrix.postRotate(90f)
                    matrix.postScale(-1f, 1f)
                }
                ExifInterface.ORIENTATION_TRANSVERSE -> {
                    matrix.postRotate(270f)
                    matrix.postScale(-1f, 1f)
                }
                else -> return raw
            }
        } catch (_: Exception) {
            return raw
        }
        val rotated = Bitmap.createBitmap(raw, 0, 0, raw.width, raw.height, matrix, true)
        if (rotated !== raw) {
            raw.recycle()
        }
        return rotated
    }

    private fun prepareModel(): File {
        val dataPath = File(filesDir, "tesseract")
        val tessdata = File(dataPath, "tessdata")
        if (!tessdata.isDirectory && !tessdata.mkdirs()) {
            throw IllegalStateException("Could not create local OCR storage.")
        }
        val model = File(tessdata, "eng.traineddata")
        if (!model.exists() || model.length() < 100_000L) {
            val assetKey = FlutterInjector.instance().flutterLoader()
                .getLookupKeyForAsset("assets/tessdata/eng.traineddata")
            val staging = File(tessdata, "eng.traineddata.tmp")
            assets.open(assetKey).use { input ->
                staging.outputStream().use { output -> input.copyTo(output) }
            }
            if (model.exists() && !model.delete()) {
                staging.delete()
                throw IllegalStateException("The old OCR model could not be replaced.")
            }
            if (staging.length() < 100_000L || !staging.renameTo(model)) {
                staging.delete()
                throw IllegalStateException("The bundled OCR model could not be installed.")
            }
        }
        return dataPath
    }

    override fun onDestroy() {
        worker.shutdown()
        super.onDestroy()
    }
}
