package com.procsctools.toolsapp

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.segmentation.Segmentation
import com.google.mlkit.vision.segmentation.selfie.SelfieSegmenterOptions
import com.google.zxing.BinaryBitmap
import com.google.zxing.PlanarYUVLuminanceSource
import com.google.zxing.common.HybridBinarizer
import com.google.zxing.qrcode.QRCodeReader
import org.opencv.android.OpenCVLoader
import org.opencv.android.Utils
import org.opencv.core.Core
import org.opencv.core.CvType
import org.opencv.core.Mat
import org.opencv.core.MatOfInt
import org.opencv.core.MatOfPoint
import org.opencv.core.MatOfPoint2f
import org.opencv.core.Point
import org.opencv.core.Scalar
import org.opencv.core.Size
import org.opencv.imgcodecs.Imgcodecs
import org.opencv.imgproc.Imgproc
import java.io.File
import java.util.UUID
import java.util.concurrent.TimeUnit
import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.pow
import kotlin.math.roundToInt

data class VisionStroke(
  val shape: String,
  val points: List<Double>,
  val width: Double,
  val color: String,
)

object DocVision {
  private val loaded: Boolean by lazy { OpenCVLoader.initLocal() }

  fun ready(): Boolean = loaded

  fun detectBitmap(ctx: Context, bmp: Bitmap): DoubleArray? {
    if (!ready()) return null
    val scale = 720.0 / max(bmp.width, bmp.height)
    val small = if (scale < 1.0) {
      Bitmap.createScaledBitmap(bmp, (bmp.width * scale).roundToInt().coerceAtLeast(1), (bmp.height * scale).roundToInt().coerceAtLeast(1), true)
    } else bmp
    val rgba = Mat()
    Utils.bitmapToMat(small, rgba)
    Imgproc.cvtColor(rgba, rgba, Imgproc.COLOR_RGBA2RGB)
    return PageDetector.detect(ctx, rgba).also {
      rgba.release()
      if (small !== bmp) small.recycle()
    }
  }

  fun detectFile(ctx: Context, path: String): Map<String, Any?> {
    val bmp = load(path, 1400)
    val w = bmp.width
    val h = bmp.height
    val corners = detectBitmap(ctx, bmp)?.toList()
    bmp.recycle()
    return mapOf("width" to w, "height" to h, "corners" to corners)
  }

  fun autoCropFile(ctx: Context, path: String): List<Double>? {
    if (!ready()) return null
    val bmp = load(path, 800)
    try {
      val rgba = Mat()
      Utils.bitmapToMat(bmp, rgba)
      val gray = Mat()
      Imgproc.cvtColor(rgba, gray, Imgproc.COLOR_RGBA2GRAY)
      rgba.release()
      val w = gray.cols().toDouble()
      val h = gray.rows().toDouble()

      val px = ByteArray(gray.cols() * gray.rows())
      gray.get(0, 0, px)
      val hist = IntArray(256)
      for (b in px) hist[b.toInt() and 0xFF]++
      var paper = 255
      var seen = 0
      while (paper > 0 && seen + hist[paper] < px.size / 10) seen += hist[paper--]
      val ink = Mat()
      Imgproc.threshold(gray, ink, (paper - 35).coerceAtLeast(30).toDouble(), 255.0, Imgproc.THRESH_BINARY_INV)
      Imgproc.morphologyEx(ink, ink, Imgproc.MORPH_OPEN, Imgproc.getStructuringElement(Imgproc.MORPH_RECT, Size(3.0, 3.0)))
      val r = Imgproc.boundingRect(ink)
      gray.release()
      ink.release()

      val pad = 0.015
      val found = if (r.width > 0 && r.height > 0) {
        doubleArrayOf(r.x / w - pad, r.y / h - pad, (r.x + r.width) / w + pad, (r.y + r.height) / h + pad)
      } else null
      val edges = found == null || (found[2] - found[0] >= 0.97 && found[3] - found[1] >= 0.97)
      val box = if (!edges) found else detectBitmap(ctx, bmp)?.let { c ->
        val xs = listOf(c[0], c[2], c[4], c[6])
        val ys = listOf(c[1], c[3], c[5], c[7])
        doubleArrayOf(xs.min(), ys.min(), xs.max(), ys.max())
      }
      if (box == null) return null
      val x0 = box[0].coerceIn(0.0, 1.0)
      val y0 = box[1].coerceIn(0.0, 1.0)
      val x1 = box[2].coerceIn(0.0, 1.0)
      val y1 = box[3].coerceIn(0.0, 1.0)
      if (x1 - x0 < 0.06 || y1 - y0 < 0.06 || (x1 - x0 >= 0.97 && y1 - y0 >= 0.97)) return null
      return listOf(x0, y0, x1 - x0, y1 - y0)
    } finally {
      bmp.recycle()
    }
  }

  /** Detects page corners and/or QR code from a Flutter CameraImage (Android YUV_420_888). */
  fun detectLiveYuv(
    ctx: Context,
    yBytes: ByteArray,
    uBytes: ByteArray,
    vBytes: ByteArray,
    yRowStride: Int,
    uvRowStride: Int,
    uvPixelStride: Int,
    width: Int,
    height: Int,
    rotationDegrees: Int,
    detectDoc: Boolean,
    detectQr: Boolean,
  ): Map<String, Any?> {
    var qrText: String? = null
    if (detectQr && yBytes.isNotEmpty() && width > 0 && height > 0) {
      val lum = if (yRowStride == width && yBytes.size >= width * height) {
        yBytes
      } else {
        ByteArray(width * height).also { out ->
          for (row in 0 until height) {
            val srcOff = row * yRowStride
            val copyLen = minOf(width, yBytes.size - srcOff).coerceAtLeast(0)
            if (copyLen > 0) System.arraycopy(yBytes, srcOff, out, row * width, copyLen)
          }
        }
      }
      qrText = try {
        QRCodeReader().decode(
          BinaryBitmap(HybridBinarizer(PlanarYUVLuminanceSource(lum, width, height, 0, 0, width, height, false))),
        ).text
      } catch (_: Exception) {
        null
      }
    }

    var corners: List<Double>? = null
    if (detectDoc && ready() && width > 0 && height > 0) {
      // Build I420 planar YUV buffer so any row/pixel stride converts reliably to OpenCV RGB.
      val frameSize = width * height
      val cw = width / 2
      val ch = height / 2
      val i420 = ByteArray(frameSize + cw * ch * 2)
      for (row in 0 until height) {
        val srcOff = row * yRowStride
        val copyLen = minOf(width, yBytes.size - srcOff).coerceAtLeast(0)
        if (copyLen > 0) System.arraycopy(yBytes, srcOff, i420, row * width, copyLen)
      }
      var uDst = frameSize
      var vDst = frameSize + cw * ch
      for (row in 0 until ch) {
        val rowOff = row * uvRowStride
        for (col in 0 until cw) {
          val idx = rowOff + col * uvPixelStride
          i420[uDst++] = if (idx < uBytes.size) uBytes[idx] else 128.toByte()
          i420[vDst++] = if (idx < vBytes.size) vBytes[idx] else 128.toByte()
        }
      }
      val yuvMat = Mat(height + ch, width, CvType.CV_8UC1)
      yuvMat.put(0, 0, i420)
      val rgb = Mat()
      Imgproc.cvtColor(yuvMat, rgb, Imgproc.COLOR_YUV2RGB_I420)
      yuvMat.release()

      when (((rotationDegrees % 360) + 360) % 360) {
        90 -> Core.rotate(rgb, rgb, Core.ROTATE_90_CLOCKWISE)
        180 -> Core.rotate(rgb, rgb, Core.ROTATE_180)
        270 -> Core.rotate(rgb, rgb, Core.ROTATE_90_COUNTERCLOCKWISE)
      }
      corners = PageDetector.detect(ctx, rgb)?.toList()
      rgb.release()
    }

    return mapOf("corners" to corners, "qr" to qrText)
  }

  fun process(
    ctx: Context,
    srcPath: String,
    destPath: String?,
    corners: List<Double>?,
    rotation: Int,
    filterName: String,
    brightness: Double,
    contrast: Double,
    strokes: List<VisionStroke>,
    maxSize: Int,
  ): Map<String, Any?> {
    if (!ready()) throw IllegalStateException("OpenCV is unavailable.")
    val bmp = load(srcPath, maxSize)
    val rgba = Mat()
    Utils.bitmapToMat(bmp, rgba)
    bmp.recycle()
    var img = Mat()
    Imgproc.cvtColor(rgba, img, Imgproc.COLOR_RGBA2RGB)
    rgba.release()

    corners?.takeIf { it.size == 8 }?.let { c ->
      img = warp(img, DoubleArray(8) { c[it] })
    }
    when (((rotation % 360) + 360) % 360) {
      90 -> Core.rotate(img, img, Core.ROTATE_90_CLOCKWISE)
      180 -> Core.rotate(img, img, Core.ROTATE_180)
      270 -> Core.rotate(img, img, Core.ROTATE_90_COUNTERCLOCKWISE)
    }
    applyFilter(img, filterName)
    if (brightness != 0.0 || contrast != 0.0) {
      val alpha = 1.0 + contrast * 0.8
      img.convertTo(img, -1, alpha, 128.0 * (1.0 - alpha) + brightness * 90.0)
    }
    val bg = Core.mean(img)
    for (s in strokes) drawStroke(img, s)

    val outFile = destPath?.let { File(it) } ?: File(File(ctx.cacheDir, "doc-scans").apply { mkdirs() }, "${UUID.randomUUID()}.jpg")
    outFile.parentFile?.mkdirs()
    saveRgbJpeg(img, outFile)
    val bgHex = "#%02x%02x%02x".format(
      bg.`val`[0].roundToInt().coerceIn(0, 255),
      bg.`val`[1].roundToInt().coerceIn(0, 255),
      bg.`val`[2].roundToInt().coerceIn(0, 255),
    )
    val result = mapOf(
      "path" to outFile.absolutePath,
      "width" to img.cols(),
      "height" to img.rows(),
      "bgHex" to bgHex,
    )
    img.release()
    return result
  }

  fun load(path: String, maxSize: Int): Bitmap {
    val clean = path.removePrefix("file://")
    val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    BitmapFactory.decodeFile(clean, bounds)
    var sample = 1
    while (max(bounds.outWidth, bounds.outHeight) / (sample * 2) >= maxSize) sample *= 2
    val bmp = BitmapFactory.decodeFile(clean, BitmapFactory.Options().apply { inSampleSize = sample })
      ?: throw IllegalArgumentException("Could not read photo: $clean")
    val degrees = runCatching {
      when (ExifInterface(clean).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)) {
        ExifInterface.ORIENTATION_ROTATE_90 -> 90f
        ExifInterface.ORIENTATION_ROTATE_180 -> 180f
        ExifInterface.ORIENTATION_ROTATE_270 -> 270f
        else -> 0f
      }
    }.getOrDefault(0f)
    return rotateBitmap(bmp, degrees)
  }

  private fun rotateBitmap(bmp: Bitmap, degrees: Float): Bitmap {
    if (degrees == 0f) return bmp
    val out = Bitmap.createBitmap(bmp, 0, 0, bmp.width, bmp.height, Matrix().apply { postRotate(degrees) }, true)
    if (out !== bmp) bmp.recycle()
    return out
  }

  private fun saveRgbJpeg(rgb: Mat, file: File) {
    val bgr = Mat()
    Imgproc.cvtColor(rgb, bgr, Imgproc.COLOR_RGB2BGR)
    Imgcodecs.imwrite(file.absolutePath, bgr, MatOfInt(Imgcodecs.IMWRITE_JPEG_QUALITY, 90))
    bgr.release()
  }

  private fun warp(src: Mat, c: DoubleArray): Mat {
    val w = src.cols().toDouble()
    val h = src.rows().toDouble()
    val p = PageDetector.order(Array(4) { Point(c[it * 2].coerceIn(0.0, 1.0) * w, c[it * 2 + 1].coerceIn(0.0, 1.0) * h) })
    val dist = { a: Point, b: Point -> hypot(a.x - b.x, a.y - b.y) }
    val outW = max(dist(p[0], p[1]), dist(p[3], p[2])).coerceAtLeast(16.0)
    val outH = max(dist(p[0], p[3]), dist(p[1], p[2])).coerceAtLeast(16.0)
    val srcQuad = MatOfPoint2f(*p)
    val dstQuad = MatOfPoint2f(Point(0.0, 0.0), Point(outW, 0.0), Point(outW, outH), Point(0.0, outH))
    val m = Imgproc.getPerspectiveTransform(srcQuad, dstQuad)
    val out = Mat()
    Imgproc.warpPerspective(src, out, m, Size(outW, outH), Imgproc.INTER_LINEAR, Core.BORDER_REPLICATE)
    srcQuad.release()
    dstQuad.release()
    src.release()
    m.release()
    return out
  }

  private fun flatten(img: Mat) {
    val channels = ArrayList<Mat>()
    Core.split(img, channels)
    val kernel = Imgproc.getStructuringElement(Imgproc.MORPH_ELLIPSE, Size(5.0, 5.0))
    for (ch in channels) {
      val bg = Mat()
      Imgproc.resize(ch, bg, Size(), 0.125, 0.125, Imgproc.INTER_AREA)
      Imgproc.dilate(bg, bg, kernel)
      Imgproc.medianBlur(bg, bg, 9)
      Imgproc.resize(bg, bg, ch.size(), 0.0, 0.0, Imgproc.INTER_LINEAR)
      Core.divide(ch, bg, ch, 255.0)
      bg.release()
    }
    Core.merge(channels, img)
    channels.forEach { it.release() }
    kernel.release()
  }

  private fun saturate(img: Mat, factor: Double) {
    Imgproc.cvtColor(img, img, Imgproc.COLOR_RGB2HSV)
    val ch = ArrayList<Mat>()
    Core.split(img, ch)
    ch[1].convertTo(ch[1], -1, factor, 0.0)
    Core.merge(ch, img)
    ch.forEach { it.release() }
    Imgproc.cvtColor(img, img, Imgproc.COLOR_HSV2RGB)
  }

  private fun toGray(img: Mat) {
    Imgproc.cvtColor(img, img, Imgproc.COLOR_RGB2GRAY)
    Imgproc.cvtColor(img, img, Imgproc.COLOR_GRAY2RGB)
  }

  private fun applyFilter(img: Mat, name: String) {
    when (name) {
      "auto" -> {
        flatten(img)
        img.convertTo(img, -1, 1.12, -14.0)
        saturate(img, 1.2)
      }
      "light" -> {
        flatten(img)
        toGray(img)
        Core.LUT(img, lightTextCurve, img)
      }
      "gray" -> {
        toGray(img)
        Core.normalize(img, img, 0.0, 255.0, Core.NORM_MINMAX)
      }
      "whiteboard" -> {
        flatten(img)
        img.convertTo(img, -1, 1.35, -60.0)
        saturate(img, 1.6)
      }
    }
  }

  private fun drawStroke(img: Mat, s: VisionStroke) {
    if (s.points.size < 2) return
    val w = img.cols()
    val h = img.rows()
    val color = (s.color.removePrefix("#").toLongOrNull(16) ?: 0L).let {
      Scalar(((it shr 16) and 255).toDouble(), ((it shr 8) and 255).toDouble(), (it and 255).toDouble())
    }
    val pts = s.points.chunked(2).filter { it.size == 2 }.map { Point(it[0] * w, it[1] * h) }
    val thickness = (s.width * w).roundToInt().coerceAtLeast(1)
    when (s.shape) {
      "rect", "fill" -> Imgproc.rectangle(
        img,
        pts.first(),
        pts.last(),
        color,
        if (s.shape == "fill") Imgproc.FILLED else thickness,
        Imgproc.LINE_AA,
      )
      "ellipse" -> {
        val a = pts.first()
        val b = pts.last()
        Imgproc.ellipse(
          img,
          Point((a.x + b.x) / 2, (a.y + b.y) / 2),
          Size(abs(b.x - a.x) / 2, abs(b.y - a.y) / 2),
          0.0,
          0.0,
          360.0,
          color,
          thickness,
          Imgproc.LINE_AA,
        )
      }
      else -> {
        if (pts.size == 1) {
          Imgproc.circle(img, pts[0], (thickness / 2).coerceAtLeast(1), color, Imgproc.FILLED, Imgproc.LINE_AA)
        } else {
          Imgproc.polylines(img, listOf(MatOfPoint(*pts.toTypedArray())), false, color, thickness, Imgproc.LINE_AA)
        }
      }
    }
  }

  private val lightTextCurve: Mat by lazy {
    Mat(1, 256, CvType.CV_8U).apply {
      put(0, 0, ByteArray(256) { i -> (if (i >= 232) 255.0 else 255.0 * (i / 232.0).pow(2.6)).roundToInt().toByte() })
    }
  }

  /**
   * Offline ML Kit Selfie Segmentation for passport photos (removes any complex
   * background and returns a smoothed 0..255 alpha mask plus normalized person bounds).
   */
  fun segmentPortrait(path: String): Map<String, Any?>? {
    val raw = BitmapFactory.decodeFile(path) ?: return null
    val scale = 448.0 / max(raw.width, raw.height)
    val bmp = if (scale < 1.0) {
      Bitmap.createScaledBitmap(
        raw,
        (raw.width * scale).roundToInt().coerceAtLeast(1),
        (raw.height * scale).roundToInt().coerceAtLeast(1),
        true,
      )
    } else {
      raw
    }

    val options = SelfieSegmenterOptions.Builder()
      .setDetectorMode(SelfieSegmenterOptions.SINGLE_IMAGE_MODE)
      .build()
    val segmenter = Segmentation.getClient(options)
    try {
      val segMask = Tasks.await(
        segmenter.process(InputImage.fromBitmap(bmp, 0)),
        30,
        TimeUnit.SECONDS,
      )
      val mw = segMask.width
      val mh = segMask.height
      val buf = segMask.buffer
      buf.rewind()

      val rawBytes = ByteArray(mw * mh)
      var minX = mw
      var minY = mh
      var maxX = -1
      var maxY = -1
      var fgCount = 0

      for (y in 0 until mh) {
        val rowOff = y * mw
        for (x in 0 until mw) {
          val conf = buf.float.coerceIn(0f, 1f)
          rawBytes[rowOff + x] = (conf * 255f).roundToInt().coerceIn(0, 255).toByte()
          if (conf >= 0.55f) {
            fgCount++
            if (x < minX) minX = x
            if (x > maxX) maxX = x
            if (y < minY) minY = y
            if (y > maxY) maxY = y
          }
        }
      }

      val outBytes = if (ready()) {
        val mat = Mat(mh, mw, CvType.CV_8UC1)
        mat.put(0, 0, rawBytes)
        Imgproc.GaussianBlur(mat, mat, Size(3.0, 3.0), 0.0)
        val smoothed = ByteArray(mw * mh)
        mat.get(0, 0, smoothed)
        mat.release()
        smoothed
      } else {
        rawBytes
      }

      val box = if (fgCount > (mw * mh) / 40 && maxX > minX && maxY > minY) {
        listOf(
          minX.toDouble() / mw,
          minY.toDouble() / mh,
          (maxX + 1).toDouble() / mw,
          (maxY + 1).toDouble() / mh,
        )
      } else {
        null
      }

      return mapOf(
        "width" to mw,
        "height" to mh,
        "maskBytes" to outBytes,
        "box" to box,
      )
    } finally {
      segmenter.close()
      if (bmp !== raw) bmp.recycle()
      raw.recycle()
    }
  }
}
