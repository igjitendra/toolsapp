package com.procsctools.toolsapp

import android.content.Context
import io.flutter.FlutterInjector
import org.opencv.core.CvType
import org.opencv.core.Mat
import org.opencv.core.MatOfByte
import org.opencv.core.MatOfPoint
import org.opencv.core.MatOfPoint2f
import org.opencv.core.Point
import org.opencv.core.Scalar
import org.opencv.core.Size
import org.opencv.dnn.Dnn
import org.opencv.dnn.Net
import org.opencv.imgproc.Imgproc

/** DocAligner LC100 ONNX model predicting 4 corner heatmaps for document boundary detection. */
object DocModel {
  private const val ASSET = "assets/models/docaligner_lc100.onnx"
  private const val SIZE = 256.0
  private const val THRESHOLD = 0.3f

  private var net: Net? = null
  private var failed = false

  @Synchronized
  fun corners(ctx: Context, rgb: Mat): Array<Point>? {
    val n = net ?: load(ctx) ?: return null
    val input = Mat()
    Imgproc.resize(rgb, input, Size(SIZE, SIZE), 0.0, 0.0, Imgproc.INTER_AREA)
    n.setInput(Dnn.blobFromImage(input, 1 / 255.0, Size(SIZE, SIZE), Scalar(0.0), false, false))
    val out = n.forward()
    input.release()
    val hw = out.size(2)
    val data = FloatArray(4 * hw * hw)
    out.get(intArrayOf(0, 0, 0, 0), data)
    out.release()
    val pts = Array(4) { c -> peak(data, c * hw * hw, hw) ?: return null }
    val q = PageDetector.order(pts)
    val area = Imgproc.contourArea(MatOfPoint2f(*q))
    val convex = Imgproc.isContourConvex(MatOfPoint(*q.map { Point(it.x * 1000, it.y * 1000) }.toTypedArray()))
    if (area < 0.05 || !convex) return null
    return q
  }

  private fun load(ctx: Context): Net? {
    if (failed) return null
    return try {
      val key = FlutterInjector.instance().flutterLoader().getLookupKeyForAsset(ASSET)
      val bytes = ctx.assets.open(key).use { it.readBytes() }
      Dnn.readNetFromONNX(MatOfByte(*bytes)).also { net = it }
    } catch (_: Exception) {
      failed = true
      null
    }
  }

  private fun peak(data: FloatArray, offset: Int, hw: Int): Point? {
    val mask = Mat(hw, hw, CvType.CV_8U)
    val bytes = ByteArray(hw * hw) { if (data[offset + it] >= THRESHOLD) 1 else 0 }
    mask.put(0, 0, bytes)
    val labels = Mat()
    val stats = Mat()
    val cents = Mat()
    val count = Imgproc.connectedComponentsWithStats(mask, labels, stats, cents)
    var best = -1
    var bestArea = 0.0
    for (i in 1 until count) {
      val a = stats.get(i, Imgproc.CC_STAT_AREA)[0]
      if (a > bestArea) {
        bestArea = a
        best = i
      }
    }
    var result: Point? = null
    if (best > 0) {
      val lab = IntArray(hw * hw)
      labels.get(0, 0, lab)
      var sx = 0.0
      var sy = 0.0
      var sw = 0.0
      for (i in lab.indices) {
        if (lab[i] == best) {
          val wgt = data[offset + i].toDouble()
          sx += (i % hw) * wgt
          sy += (i / hw) * wgt
          sw += wgt
        }
      }
      if (sw > 0) result = Point((sx / sw + 0.5) / hw, (sy / sw + 0.5) / hw)
    }
    listOf(mask, labels, stats, cents).forEach { it.release() }
    return result
  }
}
