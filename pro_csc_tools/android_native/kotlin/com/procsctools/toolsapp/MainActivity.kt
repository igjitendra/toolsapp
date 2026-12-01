package com.procsctools.toolsapp

import android.os.Bundle
import com.tom_roush.pdfbox.android.PDFBoxResourceLoader
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File

class MainActivity : FlutterActivity() {
  private val ioScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

  override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    runCatching { PDFBoxResourceLoader.init(applicationContext) }
  }

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.procsctools.toolsapp/native")
      .setMethodCallHandler { call, result ->
        ioScope.launch {
          try {
            val out = handleCall(call)
            withContext(Dispatchers.Main) { result.success(out) }
          } catch (e: NativeUserError) {
            withContext(Dispatchers.Main) { result.error("USER_ERROR", e.message, null) }
          } catch (e: Exception) {
            withContext(Dispatchers.Main) { result.error("NATIVE_ERROR", e.message ?: e.toString(), null) }
          }
        }
      }
  }

  @Suppress("UNCHECKED_CAST")
  private fun handleCall(call: MethodCall): Any? {
    val ctx = applicationContext
    return when (call.method) {
      // Backwards-compatible byte-array methods + path-based methods (avoids 1MB Binder limit).
      "encryptPdf" -> {
        val bytes = call.argument<ByteArray>("bytes")!!
        val pw = call.argument<String>("password")!!
        val inF = File.createTempFile("enc-in-", ".pdf", ctx.cacheDir).apply { writeBytes(bytes) }
        val outF = File.createTempFile("enc-out-", ".pdf", ctx.cacheDir)
        try {
          NativePdfEngine.setPassword(inF.absolutePath, pw, outF.absolutePath)
          outF.readBytes()
        } finally {
          inF.delete(); outF.delete()
        }
      }
      "ocrPdf" -> {
        val bytes = call.argument<ByteArray>("bytes")!!
        val inF = File.createTempFile("ocr-in-", ".pdf", ctx.cacheDir).apply { writeBytes(bytes) }
        val outF = File.createTempFile("ocr-out-", ".pdf", ctx.cacheDir)
        try {
          NativePdfEngine.ocrPdf(inF.absolutePath, outF.absolutePath)
          outF.readBytes()
        } finally {
          inF.delete(); outF.delete()
        }
      }
      "ocrPdfFile" -> {
        NativePdfEngine.ocrPdf(call.argument<String>("path")!!, call.argument<String>("outPath")!!)
        true
      }
      "isEncryptedFile" -> NativePdfEngine.isEncrypted(call.argument<String>("path")!!)
      "unlockPdfFile" -> NativePdfEngine.unlockPdf(
        call.argument<String>("path")!!,
        call.argument<String>("password")!!,
        call.argument<String>("outPath")!!,
      )
      "removePasswordFile" -> {
        NativePdfEngine.removePassword(call.argument<String>("path")!!, call.argument<String>("outPath")!!)
        true
      }
      "setPasswordFile" -> {
        NativePdfEngine.setPassword(
          call.argument<String>("path")!!,
          call.argument<String>("password")!!,
          call.argument<String>("outPath")!!,
        )
        true
      }
      "extractPageTextsFile" -> NativePdfEngine.extractPageTexts(call.argument<String>("path")!!)
      "extractBookmarksFile" -> NativePdfEngine.extractBookmarks(call.argument<String>("path")!!)
      "mergePdfsFile" -> {
        NativePdfEngine.mergePdfs(call.argument<List<String>>("paths")!!, call.argument<String>("outPath")!!)
        true
      }
      "alternatePdfsFile" -> {
        NativePdfEngine.alternatePdfs(
          call.argument<List<String>>("paths")!!,
          call.argument<Boolean>("reverse") ?: false,
          call.argument<String>("outPath")!!,
        )
        true
      }
      "splitByGroupsFile" -> {
        val groups = (call.argument<List<List<Number>>>("groups")!!).map { g -> g.map { it.toInt() } }
        NativePdfEngine.splitByGroups(
          call.argument<String>("path")!!,
          groups,
          call.argument<List<String>>("names")!!,
          call.argument<String>("outDir")!!,
        )
      }
      "splitHalfFile" -> NativePdfEngine.splitHalf(
        call.argument<String>("path")!!,
        call.argument<String>("mode")!!,
        call.argument<String>("outDir")!!,
      )
      "splitBySizeFile" -> NativePdfEngine.splitBySize(
        ctx,
        call.argument<String>("path")!!,
        call.argument<String>("maxMb")!!,
        call.argument<String>("outDir")!!,
      )
      "organizePagesFile" -> {
        NativePdfEngine.organizePages(
          call.argument<String>("path")!!,
          call.argument<List<Map<String, Any?>>>("orders")!!,
          call.argument<String>("outPath")!!,
        )
        true
      }
      "rotatePagesFile" -> {
        NativePdfEngine.rotatePages(
          call.argument<String>("path")!!,
          call.argument<Int>("angle")!!,
          call.argument<String>("pagesSpec") ?: "",
          call.argument<String>("outPath")!!,
        )
        true
      }
      "flipPagesFile" -> {
        NativePdfEngine.flipPages(
          call.argument<String>("path")!!,
          call.argument<String>("axis")!!,
          call.argument<String>("outPath")!!,
        )
        true
      }
      "nUpPagesFile" -> {
        NativePdfEngine.nUpPages(
          call.argument<String>("path")!!,
          call.argument<String>("perSheet")!!,
          call.argument<Boolean>("lines") ?: false,
          call.argument<String>("outPath")!!,
        )
        true
      }
      "cropOrResizeFile" -> {
        val rawBoxes = (call.argument<Map<String, List<Number>>>("boxes")) ?: emptyMap()
        val boxes = rawBoxes.mapValues { (_, v) -> v.map { it.toDouble() } }
        NativePdfEngine.cropOrResize(
          call.argument<String>("path")!!,
          call.argument<String>("mode")!!,
          call.argument<String>("sizeName") ?: "A4",
          boxes,
          call.argument<String>("outPath")!!,
        )
        true
      }
      "fillAndSignFile" -> {
        NativePdfEngine.fillAndSign(
          call.argument<String>("path")!!,
          call.argument<List<Map<String, Any?>>>("items")!!,
          call.argument<Map<String, String>>("imagePaths") ?: emptyMap(),
          call.argument<String>("outPath")!!,
        )
        true
      }
      "watermarkFile" -> {
        NativePdfEngine.watermark(
          call.argument<String>("path")!!,
          call.argument<String>("text")!!,
          call.argument<Number>("opacity")!!.toDouble(),
          call.argument<Number>("scale")!!.toDouble(),
          call.argument<String>("outPath")!!,
        )
        true
      }
      "pageNumbersFile" -> {
        NativePdfEngine.pageNumbers(
          call.argument<String>("path")!!,
          call.argument<String>("position")!!,
          call.argument<String>("format")!!,
          call.argument<String>("outPath")!!,
        )
        true
      }
      "redactFile" -> {
        val rawBoxes = call.argument<Map<String, List<List<Number>>>>("boxes")!!
        val boxes = rawBoxes.mapValues { (_, rects) -> rects.map { r -> r.map { it.toDouble() } } }
        NativePdfEngine.redact(
          call.argument<String>("path")!!,
          boxes,
          call.argument<String>("outPath")!!,
        )
        true
      }
      "compressFile" -> {
        NativePdfEngine.compress(
          call.argument<String>("path")!!,
          call.argument<Int>("quality")!!,
          call.argument<Int>("maxSide"),
          call.argument<String>("outPath")!!,
        )
        true
      }
      "compressToSizeFile" -> {
        NativePdfEngine.compressToSize(
          ctx,
          call.argument<String>("path")!!,
          call.argument<String>("targetMb")!!,
          call.argument<String>("outPath")!!,
        )
        true
      }
      "readMetadataFile" -> NativePdfEngine.readMetadata(call.argument<String>("path")!!)
      "writeMetadataFile" -> {
        NativePdfEngine.writeMetadata(
          call.argument<String>("path")!!,
          call.argument<String>("title") ?: "",
          call.argument<String>("author") ?: "",
          call.argument<String>("subject") ?: "",
          call.argument<String>("keywords") ?: "",
          call.argument<String>("outPath")!!,
        )
        true
      }
      "removeBlankPagesFile" -> {
        NativePdfEngine.removeBlankPages(
          call.argument<String>("path")!!,
          call.argument<Boolean>("removeDuplicates") ?: false,
          call.argument<String>("outPath")!!,
        )
        true
      }
      "stampQrOnPdfFile" -> {
        NativePdfEngine.stampQrOnPdf(
          call.argument<String>("path")!!,
          call.argument<String>("data")!!,
          call.argument<String>("corner") ?: "br",
          call.argument<String>("outPath")!!,
        )
        true
      }
      "buildScanPdfFile" -> {
        NativePdfEngine.buildScanPdf(
          call.argument<List<Map<String, Any?>>>("sheets")!!,
          call.argument<List<String>>("imagePaths")!!,
          call.argument<String>("outPath")!!,
        )
        true
      }

      // OpenCV + DocAligner LC100 Scanner operations
      "detectScanFile" -> DocVision.detectFile(ctx, call.argument<String>("path")!!)
      "detectAutoCropFile" -> DocVision.autoCropFile(ctx, call.argument<String>("path")!!)
      "segmentPortraitFile" -> DocVision.segmentPortrait(call.argument<String>("path")!!)
      "detectLiveYuv" -> DocVision.detectLiveYuv(
        ctx,
        call.argument<ByteArray>("y")!!,
        call.argument<ByteArray>("u")!!,
        call.argument<ByteArray>("v")!!,
        call.argument<Int>("yRowStride")!!,
        call.argument<Int>("uvRowStride")!!,
        call.argument<Int>("uvPixelStride")!!,
        call.argument<Int>("width")!!,
        call.argument<Int>("height")!!,
        call.argument<Int>("rotation")!!,
        call.argument<Boolean>("detectDoc") ?: true,
        call.argument<Boolean>("detectQr") ?: false,
      )
      "processScanImage" -> {
        val rawStrokes = (call.argument<List<Map<String, Any?>>>("strokes")) ?: emptyList()
        val strokes = rawStrokes.map { m ->
          VisionStroke(
            shape = m["shape"] as? String ?: "path",
            points = (m["points"] as? List<Number>)?.map { it.toDouble() } ?: emptyList(),
            width = (m["width"] as? Number)?.toDouble() ?: 0.01,
            color = m["color"] as? String ?: "#000000",
          )
        }
        val corners = (call.argument<List<Number>>("corners"))?.map { it.toDouble() }
        DocVision.process(
          ctx,
          call.argument<String>("srcPath")!!,
          call.argument<String>("destPath"),
          corners,
          call.argument<Int>("rotation") ?: 0,
          call.argument<String>("filter") ?: "original",
          call.argument<Number>("brightness")?.toDouble() ?: 0.0,
          call.argument<Number>("contrast")?.toDouble() ?: 0.0,
          strokes,
          call.argument<Int>("maxSize") ?: 2400,
        )
      }
      else -> throw IllegalArgumentException("Unknown native method: ${call.method}")
    }
  }
}
