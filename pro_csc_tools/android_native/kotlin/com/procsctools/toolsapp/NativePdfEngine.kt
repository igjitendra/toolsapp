package com.procsctools.toolsapp

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import com.google.zxing.BarcodeFormat
import com.google.zxing.qrcode.QRCodeWriter
import com.tom_roush.harmony.awt.geom.AffineTransform
import com.tom_roush.pdfbox.cos.COSArray
import com.tom_roush.pdfbox.cos.COSName
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.pdmodel.PDDocumentInformation
import com.tom_roush.pdfbox.pdmodel.PDPage
import com.tom_roush.pdfbox.pdmodel.PDPageContentStream
import com.tom_roush.pdfbox.pdmodel.PDResources
import com.tom_roush.pdfbox.pdmodel.common.PDRectangle
import com.tom_roush.pdfbox.pdmodel.common.PDStream
import com.tom_roush.pdfbox.pdmodel.encryption.AccessPermission
import com.tom_roush.pdfbox.pdmodel.encryption.InvalidPasswordException
import com.tom_roush.pdfbox.pdmodel.encryption.StandardProtectionPolicy
import com.tom_roush.pdfbox.pdmodel.font.PDType1Font
import com.tom_roush.pdfbox.pdmodel.graphics.form.PDFormXObject
import com.tom_roush.pdfbox.pdmodel.graphics.image.JPEGFactory
import com.tom_roush.pdfbox.pdmodel.graphics.image.LosslessFactory
import com.tom_roush.pdfbox.pdmodel.graphics.image.PDImageXObject
import com.tom_roush.pdfbox.pdmodel.graphics.state.PDExtendedGraphicsState
import com.tom_roush.pdfbox.pdmodel.graphics.state.RenderingMode
import com.tom_roush.pdfbox.text.PDFTextStripper
import com.tom_roush.pdfbox.util.Matrix
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.security.MessageDigest
import java.util.concurrent.TimeUnit
import kotlin.math.PI
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

class NativeUserError(message: String) : Exception(message)

private fun fail(message: String): Nothing = throw NativeUserError(message)

object NativePdfEngine {
  private val SIZES: Map<String, Pair<Float, Float>> = mapOf(
    "A4" to (595.28f to 841.89f),
    "A5" to (419.53f to 595.28f),
    "Letter" to (612f to 792f),
    "Legal" to (612f to 1008f),
  )
  private val A4 = SIZES.getValue("A4")
  private val MAX_SIDE = mapOf(80 to 0, 60 to 2400, 35 to 1600)
  private val SIZE_STEPS = listOf(80 to 0, 60 to 2400, 45 to 2000, 35 to 1600, 25 to 1200, 20 to 900)
  private val GRID = mapOf("2" to (2 to 1), "4" to (2 to 2), "6" to (2 to 3), "9" to (3 to 3), "16" to (4 to 4))
  private const val DESCENT = 0.79f

  private val PDPage.rot get() = ((rotation % 360) + 360) % 360

  private fun loadPdf(path: String): PDDocument = try {
    PDDocument.load(File(path))
  } catch (_: InvalidPasswordException) {
    fail("This PDF is password-protected. Unlock it first.")
  } catch (_: Exception) {
    fail("Could not read this PDF. The file may be damaged.")
  }

  private fun renderer(path: String) =
    PdfRenderer(ParcelFileDescriptor.open(File(path), ParcelFileDescriptor.MODE_READ_ONLY))

  private fun PDDocument.adopt(p: PDPage): PDPage {
    val n = importPage(p)
    if (!n.cosObject.containsKey(COSName.RESOURCES)) n.resources = p.resources ?: PDResources()
    return n
  }

  private fun pickToFile(src: PDDocument, indices: List<Int>, outFile: File) {
    PDDocument().use { out ->
      for (i in indices) out.adopt(src.getPage(i))
      out.save(outFile)
    }
  }

  private fun cleanStem(name: String): String =
    name.replace(Regex("[\\\\/:*?\"<>|]+"), "_").trim().ifEmpty { "part" }

  private fun winAnsi(s: String): String = s
    .replace(Regex("[‘’]"), "'")
    .replace(Regex("[“”]"), "\"")
    .replace(Regex("[–—]"), "-")
    .replace(Regex("₹\\s?"), "Rs. ")
    .filter { it.code in 0x20..0x7E || it.code in 0xA0..0xFF }

  private fun parseRanges(str: String, n: Int): List<List<Int>> {
    if (n <= 0) fail("This PDF has no pages.")
    val parts = str.split(',').map { it.trim() }.filter { it.isNotEmpty() }
    if (parts.isEmpty()) fail("Enter page ranges, e.g. 1-3, 5")
    return parts.map { part ->
      val ab = part.split('-').map { it.trim() }
      if (ab.size > 2 || ab[0].isEmpty()) fail("Invalid range \"$part\". Use e.g. 1-3, 5.")
      val rawStart = ab[0].toIntOrNull() ?: fail("Invalid range \"$part\".")
      val rawEnd = if (ab.size == 2 && ab[1].isNotEmpty()) {
        ab[1].toIntOrNull() ?: fail("Invalid range \"$part\".")
      } else null
      val start = max(1, rawStart)
      val end = min(n, if (ab.size < 2) start else (rawEnd ?: n))
      if (rawStart < 1 || start > end) fail("\"$part\" is outside pages 1–$n")
      (start - 1 until end).toList()
    }
  }

  private fun unrotate(b: List<Float>, rot: Int): List<Float> {
    val x = b[0]; val y = b[1]; val w = b[2]; val h = b[3]
    return when (rot) {
      90 -> listOf(y, x, h, w)
      180 -> listOf(1 - x - w, y, w, h)
      270 -> listOf(1 - y - h, 1 - x - w, h, w)
      else -> listOf(x, 1 - y - h, w, h)
    }
  }

  private class Placement(val x: Float, val y: Float, val w: Float, val h: Float)

  private fun placeOnPage(rect: List<Float>, rot: Int, W: Float, H: Float): Placement {
    val u = unrotate(rect, rot)
    val X = u[0] * W; val Y = u[1] * H; val RW = u[2] * W; val RH = u[3] * H
    return when (rot) {
      90 -> Placement(X + RW, Y, RH, RW)
      180 -> Placement(X + RW, Y + RH, RW, RH)
      270 -> Placement(X, Y + RH, RH, RW)
      else -> Placement(X, Y, RW, RH)
    }
  }

  private class Turned(val x: Float, val y: Float, val rotate: Float)

  private fun placeTurned(x: Float, y: Float, w: Float, h: Float, oy: Float, angle: Float, rot: Int, W: Float, H: Float): Turned {
    val (dw, dh) = if (rot % 180 != 0) H to W else W to H
    val cx = x * dw + w / 2
    val cy = dh - y * dh - h / 2
    val t = -angle * PI.toFloat() / 180
    val lx = -w / 2
    val ly = oy - h / 2
    val X = cx + lx * cos(t) - ly * sin(t)
    val Y = cy + lx * sin(t) + ly * cos(t)
    val (u, v) = when (rot) {
      90 -> (W - Y) to X
      180 -> (W - X) to (H - Y)
      270 -> Y to (H - X)
      else -> X to Y
    }
    return Turned(u, v, rot - angle)
  }

  private fun PDDocument.newPage(w: Float, h: Float) = PDPage(PDRectangle(w, h)).also { addPage(it) }
  private fun PDDocument.draw(p: PDPage, block: PDPageContentStream.() -> Unit) =
    PDPageContentStream(this, p, PDPageContentStream.AppendMode.APPEND, true, true).use(block)

  private fun PDPageContentStream.alpha(a: Float) {
    if (a >= 1f) return
    setGraphicsStateParameters(PDExtendedGraphicsState().apply { nonStrokingAlphaConstant = a; strokingAlphaConstant = a })
  }

  private fun PDPageContentStream.putText(font: PDType1Font, size: Float, text: String, x: Float, y: Float, deg: Float) {
    beginText()
    setFont(font, size)
    setTextMatrix(Matrix.getRotateInstance(Math.toRadians(deg.toDouble()), x, y))
    showText(text)
    endText()
  }

  private class Shown(val form: PDFormXObject, val w: Float, val h: Float, val rot: Int) {
    val shownW get() = if (rot % 180 != 0) h else w
    val shownH get() = if (rot % 180 != 0) w else h
  }

  private fun PDDocument.embedShown(p: PDPage): Shown {
    val cb = p.cropBox
    val stream = p.contents ?: java.io.ByteArrayInputStream(ByteArray(0))
    val form = PDFormXObject(PDStream(this, stream, COSName.FLATE_DECODE))
    form.resources = p.resources ?: PDResources()
    form.bBox = PDRectangle(cb.lowerLeftX, cb.lowerLeftY, cb.width, cb.height)
    form.setMatrix(AffineTransform.getTranslateInstance(-cb.lowerLeftX.toDouble(), -cb.lowerLeftY.toDouble()))
    return Shown(form, cb.width, cb.height, p.rot)
  }

  private fun PDPageContentStream.place(form: PDFormXObject, x: Float, y: Float, sx: Float, sy: Float = sx, deg: Float = 0f) {
    saveGraphicsState()
    transform(Matrix.getTranslateInstance(x, y))
    if (deg != 0f) transform(Matrix.getRotateInstance(Math.toRadians(deg.toDouble()), 0f, 0f))
    transform(Matrix.getScaleInstance(sx, sy))
    drawForm(form)
    restoreGraphicsState()
  }

  private fun PDPageContentStream.drawShown(e: Shown, x: Float, y: Float, s: Float) {
    val w = e.w * s
    val h = e.h * s
    val (ox, oy) = when (e.rot) {
      90 -> x to y + w
      180 -> x + w to y + h
      270 -> x + h to y
      else -> x to y
    }
    place(e.form, ox, oy, s, s, -e.rot.toFloat())
  }

  fun isEncrypted(path: String): Boolean = try {
    PDDocument.load(File(path)).use { it.isEncrypted }
  } catch (_: InvalidPasswordException) {
    true
  } catch (_: Exception) {
    false
  }

  fun unlockPdf(path: String, password: String, outPath: String): Boolean = try {
    PDDocument.load(File(path), password).use { doc ->
      doc.isAllSecurityToBeRemoved = true
      doc.save(File(outPath))
      true
    }
  } catch (_: InvalidPasswordException) {
    false
  }

  fun removePassword(path: String, outPath: String) {
    loadPdf(path).use { doc ->
      if (doc.numberOfPages <= 0) fail("This PDF has no pages.")
      doc.isAllSecurityToBeRemoved = true
      doc.save(File(outPath))
    }
  }

  fun setPassword(path: String, password: String, outPath: String) {
    if (password.isEmpty()) fail("Enter a password.")
    val doc = try {
      PDDocument.load(File(path))
    } catch (_: InvalidPasswordException) {
      fail("This PDF already has a password.")
    }
    doc.use {
      if (it.numberOfPages <= 0) fail("This PDF has no pages.")
      if (it.isEncrypted) fail("This PDF already has a password.")
      it.protect(StandardProtectionPolicy(password, password, AccessPermission()).apply { encryptionKeyLength = 256 })
      it.save(File(outPath))
    }
  }

  fun extractPageTexts(path: String): List<String> = loadPdf(path).use { doc ->
    val stripper = PDFTextStripper()
    (0 until doc.numberOfPages).map { i ->
      stripper.startPage = i + 1
      stripper.endPage = i + 1
      runCatching { stripper.getText(doc) }.getOrDefault("")
    }
  }

  fun extractBookmarks(path: String): List<Map<String, Any>> = loadPdf(path).use { src ->
    val marks = ArrayList<Map<String, Any>>()
    var guard = 0
    fun walk(startItem: com.tom_roush.pdfbox.pdmodel.interactive.documentnavigation.outline.PDOutlineItem?) {
      var item = startItem
      while (item != null && guard++ < 10000) {
        val page = runCatching { item.findDestinationPage(src) }.getOrNull()
        val idx = page?.let { src.pages.indexOf(it) } ?: -1
        if (idx >= 0) {
          marks.add(
            mapOf(
              "title" to (item.title?.takeIf { it.isNotBlank() } ?: "Section ${marks.size + 1}"),
              "pageIndex" to idx,
            ),
          )
        }
        walk(item.firstChild)
        item = item.nextSibling
      }
    }
    walk(src.documentCatalog.documentOutline?.firstChild)
    marks
  }

  fun mergePdfs(paths: List<String>, outPath: String) {
    if (paths.isEmpty()) fail("Pick at least one PDF.")
    val sources = paths.map { loadPdf(it) }
    try {
      PDDocument().use { out ->
        for (src in sources) for (p in src.pages) out.adopt(p)
        if (out.numberOfPages == 0) fail("These PDFs have no pages.")
        out.save(File(outPath))
      }
    } finally {
      sources.forEach { runCatching { it.close() } }
    }
  }

  fun alternatePdfs(paths: List<String>, reverse: Boolean, outPath: String) {
    if (paths.isEmpty()) fail("Pick at least two PDFs.")
    val sources = paths.map { loadPdf(it) }
    try {
      val stacks = sources.mapIndexed { i, src ->
        src.pages.toList().let { if (reverse && i > 0) it.reversed() else it }
      }
      PDDocument().use { out ->
        val maxLen = stacks.maxOfOrNull { it.size } ?: 0
        for (i in 0 until maxLen) for (s in stacks) s.getOrNull(i)?.let { out.adopt(it) }
        if (out.numberOfPages == 0) fail("These PDFs have no pages.")
        out.save(File(outPath))
      }
    } finally {
      sources.forEach { runCatching { it.close() } }
    }
  }

  fun splitByGroups(path: String, groups: List<List<Int>>, names: List<String>, outDir: String): List<Map<String, String>> {
    val dir = File(outDir).apply { mkdirs() }
    val outList = ArrayList<Map<String, String>>()
    loadPdf(path).use { src ->
      groups.forEachIndexed { idx, g ->
        val rawName = names.getOrElse(idx) { "part-${idx + 1}" }
        val file = File(dir, "${idx + 1}-${cleanStem(rawName)}.pdf")
        pickToFile(src, g, file)
        outList.add(mapOf("name" to rawName, "path" to file.absolutePath))
      }
    }
    return outList
  }

  fun splitHalf(path: String, mode: String, outDir: String): List<Map<String, String>> {
    val dir = File(outDir).apply { mkdirs() }
    loadPdf(path).use { src ->
      val n = src.numberOfPages
      if (n <= 0) fail("This PDF has no pages.")
      if (mode == "file") {
        if (n < 2) fail("Need at least 2 pages to split in half.")
        val h = (n + 1) / 2
        val f1 = File(dir, "first-half.pdf")
        val f2 = File(dir, "second-half.pdf")
        pickToFile(src, (0 until h).toList(), f1)
        pickToFile(src, (h until n).toList(), f2)
        return listOf(
          mapOf("name" to "first-half", "path" to f1.absolutePath),
          mapOf("name" to "second-half", "path" to f2.absolutePath),
        )
      }
      val shown = if (mode == "vertical") listOf(listOf(0f, 0f, 0.5f, 1f), listOf(0.5f, 0f, 0.5f, 1f))
      else listOf(listOf(0f, 0f, 1f, 0.5f), listOf(0f, 0.5f, 1f, 0.5f))
      val fOut = File(dir, "sliced.pdf")
      PDDocument().use { out ->
        for (p in src.pages) {
          val cb = p.cropBox
          for (half in shown) {
            val q = out.adopt(p)
            val u = unrotate(half, p.rot)
            val box = PDRectangle(cb.lowerLeftX + u[0] * cb.width, cb.lowerLeftY + u[1] * cb.height, u[2] * cb.width, u[3] * cb.height)
            q.mediaBox = box
            q.cropBox = box
          }
        }
        out.save(fOut)
      }
      return listOf(mapOf("name" to "sliced", "path" to fOut.absolutePath))
    }
  }

  fun splitBySize(ctx: Context, path: String, maxMb: String, outDir: String): List<Map<String, String>> {
    val limit = ((maxMb.trim().toDoubleOrNull() ?: 0.0) * 1024 * 1024).toLong()
    if (limit <= 0L) fail("Enter a size limit in MB.")
    val dir = File(outDir).apply { mkdirs() }
    val outList = ArrayList<Map<String, String>>()
    loadPdf(path).use { src ->
      if (src.numberOfPages <= 0) fail("This PDF has no pages.")
      var cur = ArrayList<Int>()
      var partIdx = 1
      val tmp = File(ctx.cacheDir, "split-probe-${System.currentTimeMillis()}.pdf")
      var lastGoodBytes: ByteArray? = null
      try {
        for (i in 0 until src.numberOfPages) {
          val next = cur + i
          pickToFile(src, next, tmp)
          val sz = tmp.length()
          if (sz > limit && cur.isNotEmpty() && lastGoodBytes != null) {
            val outFile = File(dir, "part-$partIdx.pdf").apply { writeBytes(lastGoodBytes!!) }
            outList.add(mapOf("name" to "part-$partIdx", "path" to outFile.absolutePath))
            partIdx++
            cur = arrayListOf(i)
            pickToFile(src, cur, tmp)
            lastGoodBytes = tmp.readBytes()
          } else {
            cur.add(i)
            lastGoodBytes = tmp.readBytes()
          }
        }
        lastGoodBytes?.let { bytes ->
          val outFile = File(dir, "part-$partIdx.pdf").apply { writeBytes(bytes) }
          outList.add(mapOf("name" to "part-$partIdx", "path" to outFile.absolutePath))
        }
      } finally {
        tmp.delete()
      }
    }
    return outList
  }

  fun organizePages(path: String, orders: List<Map<String, Any?>>, outPath: String) {
    val kept = orders.filter { (it["del"] as? Boolean) != true }
    if (kept.isEmpty()) fail("Keep at least one page.")
    loadPdf(path).use { src ->
      if (src.numberOfPages <= 0) fail("This PDF has no pages.")
      PDDocument().use { out ->
        for (o in kept) {
          val idx = (o["i"] as? Number)?.toInt() ?: fail("Invalid page index.")
          if (idx !in 0 until src.numberOfPages) fail("Page ${idx + 1} is out of range.")
          val rot = (o["rot"] as? Number)?.toInt() ?: 0
          out.adopt(src.getPage(idx)).let {
            it.rotation = (((it.rotation + rot) % 360) + 360) % 360
          }
        }
        out.save(File(outPath))
      }
    }
  }

  fun rotatePages(path: String, angle: Int, pagesSpec: String, outPath: String) {
    loadPdf(path).use { doc ->
      if (doc.numberOfPages <= 0) fail("This PDF has no pages.")
      val sel = if (pagesSpec.isNotBlank()) parseRanges(pagesSpec, doc.numberOfPages).flatten().toSet()
      else (0 until doc.numberOfPages).toSet()
      for (i in sel) {
        doc.getPage(i).let { it.rotation = (((it.rotation + angle) % 360) + 360) % 360 }
      }
      doc.save(File(outPath))
    }
  }

  fun flipPages(path: String, axis: String, outPath: String) {
    if (axis != "h" && axis != "v" && axis != "both") {
      fail("Choose Horizontal, Vertical, or Both.")
    }
    loadPdf(path).use { src ->
      if (src.numberOfPages <= 0) fail("This PDF has no pages.")
      PDDocument().use { out ->
        for (p in src.pages) {
          val e = out.embedShown(p)
          val fx = if (e.rot % 180 != 0) axis != "h" else axis != "v"
          val fy = if (e.rot % 180 != 0) axis != "v" else axis != "h"
          val page = out.newPage(e.w, e.h)
          out.draw(page) {
            place(e.form, if (fx) e.w else 0f, if (fy) e.h else 0f, if (fx) -1f else 1f, if (fy) -1f else 1f)
          }
          page.rotation = e.rot
        }
        out.save(File(outPath))
      }
    }
  }

  fun nUpPages(path: String, perSheet: String, lines: Boolean, outPath: String) {
    val (c0, r0) = GRID[perSheet] ?: fail("Choose 2, 4, 6, 9 or 16 pages per sheet.")
    loadPdf(path).use { src ->
      if (src.numberOfPages <= 0) fail("This PDF has no pages.")
      PDDocument().use { out ->
        val shown = src.pages.map { out.embedShown(it) }
        val m = 18f
        val portrait = A4
        val landscape = A4.second to A4.first
        val w0 = shown.first().shownW.coerceAtLeast(1f)
        val h0 = shown.first().shownH.coerceAtLeast(1f)
        data class L(val cols: Int, val rows: Int, val w: Float, val h: Float)
        val a = if (c0 > r0) L(c0, r0, landscape.first, landscape.second) else L(c0, r0, portrait.first, portrait.second)
        val b = if (c0 > r0) L(r0, c0, portrait.first, portrait.second) else L(r0, c0, landscape.first, landscape.second)
        fun fit(l: L) = min((l.w - m * 2) / l.cols / w0, (l.h - m * 2) / l.rows / h0)
        val (cols, rows, W, H) = if (fit(b) > fit(a)) b else a
        val cw = (W - m * 2) / cols
        val ch = (H - m * 2) / rows
        var cs: PDPageContentStream? = null
        try {
          shown.forEachIndexed { i, e ->
            val k = i % (cols * rows)
            if (k == 0) {
              cs?.close()
              cs = PDPageContentStream(out, out.newPage(W, H)).also { s ->
                if (lines) {
                  s.setStrokingColor(0.6f, 0.6f, 0.6f)
                  s.setLineWidth(0.5f)
                  for (col in 1 until cols) { s.moveTo(m + col * cw, m); s.lineTo(m + col * cw, H - m) }
                  for (row in 1 until rows) { s.moveTo(m, H - m - row * ch); s.lineTo(W - m, H - m - row * ch) }
                  s.stroke()
                }
              }
            }
            val ew = e.shownW.coerceAtLeast(1f)
            val eh = e.shownH.coerceAtLeast(1f)
            val s = min((cw - 8) / ew, (ch - 8) / eh)
            val col = k % cols
            val row = k / cols
            cs!!.drawShown(e, m + col * cw + (cw - ew * s) / 2, H - m - (row + 1) * ch + (ch - eh * s) / 2, s)
          }
        } finally {
          cs?.close()
        }
        out.save(File(outPath))
      }
    }
  }

  fun cropOrResize(path: String, mode: String, sizeName: String, boxes: Map<String, List<Double>>, outPath: String) {
    loadPdf(path).use { src ->
      if (src.numberOfPages <= 0) fail("This PDF has no pages.")
      if (mode == "crop") {
        var applied = 0
        src.pages.forEachIndexed { i, p ->
          val box = boxes[i.toString()] ?: return@forEachIndexed
          if (box.size < 4) return@forEachIndexed
          val x0 = box[0].toFloat().coerceIn(0f, 1f)
          val y0 = box[1].toFloat().coerceIn(0f, 1f)
          val w0 = box[2].toFloat().coerceIn(0f, 1f - x0)
          val h0 = box[3].toFloat().coerceIn(0f, 1f - y0)
          val cb = p.cropBox
          if (cb.width <= 0f || cb.height <= 0f) fail("Page ${i + 1} has an invalid size.")
          val u = unrotate(listOf(x0, y0, w0, h0), p.rot)
          if (u[2] * cb.width < 1f || u[3] * cb.height < 1f) fail("The crop on page ${i + 1} is too small.")
          p.cropBox = PDRectangle(cb.lowerLeftX + u[0] * cb.width, cb.lowerLeftY + u[1] * cb.height, u[2] * cb.width, u[3] * cb.height)
          applied++
        }
        if (applied == 0) fail("Pull a page’s corners in, or tap Auto crop, to choose what to keep.")
        src.save(File(outPath))
        return
      }
      val (a, b) = SIZES[sizeName] ?: A4
      PDDocument().use { out ->
        for (p in src.pages) {
          val e = out.embedShown(p)
          val ew = e.shownW.coerceAtLeast(1f)
          val eh = e.shownH.coerceAtLeast(1f)
          val (W, H) = if (ew > eh) b to a else a to b
          val s = min(W / ew, H / eh)
          val page = out.newPage(W, H)
          out.draw(page) { drawShown(e, (W - ew * s) / 2, (H - eh * s) / 2, s) }
        }
        out.save(File(outPath))
      }
    }
  }

  private fun hexRgb(hex: String?): Triple<Float, Float, Float> {
    val clean = (hex ?: "#0F172A").removePrefix("#")
    val n = clean.toLongOrNull(16) ?: 0x0F172AL
    return Triple(((n shr 16) and 255) / 255f, ((n shr 8) and 255) / 255f, (n and 255) / 255f)
  }

  fun fillAndSign(path: String, items: List<Map<String, Any?>>, imagePaths: Map<String, String>, outPath: String) {
    if (items.isEmpty()) fail("Add some text or a signature to a page first.")
    loadPdf(path).use { doc ->
      if (doc.numberOfPages <= 0) fail("This PDF has no pages.")
      val embedded = HashMap<String, PDImageXObject>()
      val font = PDType1Font.HELVETICA
      for (it in items) {
        val pageIdx = (it["page"] as? Number)?.toInt() ?: continue
        if (pageIdx !in 0 until doc.numberOfPages) continue
        val p = doc.getPage(pageIdx)
        val rot = p.rot
        val cb = p.cropBox
        val W = cb.width; val H = cb.height
        if (W <= 0f || H <= 0f) continue
        val (dw, dh) = if (rot % 180 != 0) H to W else W to H
        val kind = it["kind"] as? String ?: "text"
        val x = ((it["x"] as? Number)?.toFloat() ?: 0.1f).coerceIn(0f, 1f)
        val y = ((it["y"] as? Number)?.toFloat() ?: 0.1f).coerceIn(0f, 1f)
        val angle = (it["angle"] as? Number)?.toFloat() ?: 0f
        val op = ((it["opacity"] as? Number)?.toFloat() ?: 1f).coerceIn(0.05f, 1f)
        if (kind == "image") {
          val uri = it["uri"] as? String ?: ""
          val img = embedded[uri] ?: run {
            val filePath = imagePaths[uri] ?: uri
            val file = File(filePath.removePrefix("file://"))
            if (!file.exists()) return@run null
            val bytes = file.readBytes()
            when {
              bytes.size > 1 && bytes[0] == 0x89.toByte() ->
                LosslessFactory.createFromImage(doc, BitmapFactory.decodeByteArray(bytes, 0, bytes.size) ?: fail("Could not read image."))
              bytes.size > 1 && bytes[0] == 0xFF.toByte() && bytes[1] == 0xD8.toByte() ->
                JPEGFactory.createFromByteArray(doc, bytes)
              else ->
                LosslessFactory.createFromImage(doc, BitmapFactory.decodeByteArray(bytes, 0, bytes.size) ?: fail("Could not read image."))
            }.also { xObj -> embedded[uri] = xObj }
          } ?: continue
          val w = ((it["w"] as? Number)?.toFloat() ?: 0.2f).coerceAtLeast(0.01f) * dw
          val h = ((it["h"] as? Number)?.toFloat() ?: 0.1f).coerceAtLeast(0.01f) * dh
          val at = placeTurned(x, y, w, h, 0f, angle, rot, W, H)
          doc.draw(p) {
            alpha(op)
            transform(Matrix.getTranslateInstance(cb.lowerLeftX + at.x, cb.lowerLeftY + at.y))
            transform(Matrix.getRotateInstance(Math.toRadians(at.rotate.toDouble()), 0f, 0f))
            drawImage(img, 0f, 0f, w, h)
          }
          continue
        }
        val text = winAnsi(it["text"] as? String ?: "")
        if (text.isEmpty()) continue
        val size = ((it["size"] as? Number)?.toFloat() ?: 0.028f).coerceAtLeast(0.005f) * dh
        val at = placeTurned(x, y, font.getStringWidth(text) / 1000f * size, size, size * (1 - DESCENT), angle, rot, W, H)
        val (r, g, b) = hexRgb(it["color"] as? String)
        doc.draw(p) {
          alpha(op)
          setNonStrokingColor(r, g, b)
          putText(font, size, text, cb.lowerLeftX + at.x, cb.lowerLeftY + at.y, at.rotate)
        }
      }
      doc.save(File(outPath))
    }
  }

  fun watermark(path: String, typed: String, opacity: Double, scale: Double, outPath: String) {
    if (typed.isBlank()) fail("Enter watermark text.")
    val text = winAnsi(typed).trim()
    if (text.isEmpty()) fail("Watermarks can only use Latin letters, numbers and common symbols.")
    loadPdf(path).use { doc ->
      if (doc.numberOfPages <= 0) fail("This PDF has no pages.")
      val font = PDType1Font.HELVETICA_BOLD
      for (p in doc.pages) {
        val cb = p.cropBox
        val width = cb.width; val height = cb.height
        if (width <= 0f || height <= 0f) continue
        val w1 = font.getStringWidth(text) / 1000f
        val k = if (scale > 0) scale.toFloat() else 1f
        val size = min(110f * k, hypot(width, height) * 0.65f * k / max(0.5f, w1))
        val textWidth = w1 * size
        val angle = atan2(height, width)
        val cs = cos(angle); val sn = sin(angle)
        val up = size * 0.35f
        doc.draw(p) {
          alpha(opacity.toFloat().coerceIn(0.05f, 1f))
          setNonStrokingColor(0.82f, 0.27f, 0.17f)
          putText(
            font, size, text,
            cb.lowerLeftX + width / 2 - cs * textWidth / 2 + sn * up,
            cb.lowerLeftY + height / 2 - sn * textWidth / 2 - cs * up,
            (angle * 180 / PI).toFloat(),
          )
        }
      }
      doc.save(File(outPath))
    }
  }

  fun pageNumbers(path: String, position: String, format: String, outPath: String) {
    loadPdf(path).use { doc ->
      if (doc.numberOfPages <= 0) fail("This PDF has no pages.")
      val font = PDType1Font.HELVETICA
      val n = doc.numberOfPages
      doc.pages.forEachIndexed { i, p ->
        val label = if (format == "of") "Page ${i + 1} of $n" else "${i + 1}"
        val tw = font.getStringWidth(label) / 1000f * 10
        val cb = p.cropBox
        if (cb.width <= 0f || cb.height <= 0f) return@forEachIndexed
        val rot = p.rot
        val (dw, dh) = if (rot % 180 != 0) cb.height to cb.width else cb.width to cb.height
        val lx = when (position) {
          "left" -> 28f
          "right" -> dw - 28f - tw
          else -> (dw - tw) / 2f
        }.coerceIn(8f, (dw - tw).coerceAtLeast(8f))
        val yFrac = ((dh - 20f - 10f * DESCENT).coerceAtLeast(6f)) / dh
        val at = placeOnPage(listOf(lx / dw, yFrac, 0f, 10f * DESCENT / dh), rot, cb.width, cb.height)
        doc.draw(p) {
          setNonStrokingColor(0.2f, 0.2f, 0.2f)
          putText(font, 10f, label, cb.lowerLeftX + at.x, cb.lowerLeftY + at.y, rot.toFloat())
        }
      }
      doc.save(File(outPath))
    }
  }

  fun redact(path: String, boxes: Map<String, List<List<Double>>>, outPath: String) {
    loadPdf(path).use { doc ->
      if (doc.numberOfPages <= 0) fail("This PDF has no pages.")
      val redacted = mutableSetOf<Int>()
      renderer(path).use { r ->
        for ((key, list) in boxes) {
          val i = key.toIntOrNull() ?: continue
          if (list.isEmpty() || i !in 0 until minOf(r.pageCount, doc.numberOfPages)) continue
          val (w, h, img) = r.openPage(i).use { p ->
            val pw = p.width.coerceAtLeast(1)
            val ph = p.height.coerceAtLeast(1)
            val bw = (pw * 3).coerceIn(1, 3000)
            val bh = (ph * bw.toFloat() / pw).toInt().coerceIn(1, 3000)
            val bitmap = Bitmap.createBitmap(bw, bh, Bitmap.Config.ARGB_8888)
            try {
              bitmap.eraseColor(Color.WHITE)
              p.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
              val canvas = Canvas(bitmap)
              val black = Paint().apply { color = Color.BLACK; style = Paint.Style.FILL }
              for (b in list) {
                if (b.size < 4) continue
                val x = b[0].toFloat().coerceIn(0f, 1f) * bw
                val y = b[1].toFloat().coerceIn(0f, 1f) * bh
                val rw = b[2].toFloat().coerceIn(0f, 1f) * bw
                val rh = b[3].toFloat().coerceIn(0f, 1f) * bh
                canvas.drawRect(x, y, x + rw, y + rh, black)
              }
              bitmap.setHasAlpha(false)
              val embedded = JPEGFactory.createFromImage(doc, bitmap, 0.9f)
              Triple(pw.toFloat(), ph.toFloat(), embedded)
            } finally {
              bitmap.recycle()
            }
          }
          val page = doc.getPage(i)
          for (name in listOf("Annots", "Thumb", "PieceInfo", "Metadata", "StructParents", "B", "AA", "Tabs", "ArtBox", "BleedBox", "TrimBox", "UserUnit", "Group", "VP", "SeparationInfo", "ID", "PZ")) {
            page.cosObject.removeItem(COSName.getPDFName(name))
          }
          val box = PDRectangle(w, h)
          page.mediaBox = box
          page.cropBox = box
          page.rotation = 0
          page.resources = PDResources()
          PDPageContentStream(doc, page, PDPageContentStream.AppendMode.OVERWRITE, true).use { it.drawImage(img, 0f, 0f, w, h) }
          redacted += i
        }
      }
      if (redacted.isEmpty()) fail("Drag across at least one area to black it out.")
      val catalog = doc.documentCatalog.cosObject
      listOf("AcroForm", "StructTreeRoot", "MarkInfo", "Metadata").forEach { catalog.removeItem(COSName.getPDFName(it)) }
      doc.documentInformation = PDDocumentInformation()
      for ((i, page) in doc.pages.withIndex()) {
        if (i in redacted) continue
        for (annot in page.annotations) {
          annot.cosObject.removeItem(COSName.getPDFName("Parent"))
          annot.cosObject.removeItem(COSName.getPDFName("IRT"))
        }
      }
      doc.save(File(outPath))
    }
  }

  private fun jpegSize(b: ByteArray): Pair<Int, Int>? {
    fun u(i: Int) = b[i].toInt() and 0xFF
    var i = 2
    while (i + 8 < b.size) {
      if (u(i) != 0xFF) return null
      val m = u(i + 1)
      if (m == 0xFF) { i++; continue }
      if (m in 0xC0..0xCF && m != 0xC4 && m != 0xC8 && m != 0xCC) {
        return ((u(i + 7) shl 8) or u(i + 8)) to ((u(i + 5) shl 8) or u(i + 6))
      }
      i += 2 + ((u(i + 2) shl 8) or u(i + 3))
    }
    return null
  }

  private fun recompressJpeg(bytes: ByteArray, quality: Int, maxSide: Int): ByteArray? {
    val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
    if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
    val long = maxOf(bounds.outWidth, bounds.outHeight)
    var sample = 1
    while (maxSide > 0 && long / (sample * 2) >= maxSide) sample *= 2
    val decoded = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = sample }) ?: return null
    var bitmap = decoded
    try {
      val k = if (maxSide > 0) minOf(1f, maxSide.toFloat() / maxOf(decoded.width, decoded.height)) else 1f
      if (k < 1f) {
        bitmap = Bitmap.createScaledBitmap(decoded, (decoded.width * k).toInt().coerceAtLeast(1), (decoded.height * k).toInt().coerceAtLeast(1), true)
      }
      return ByteArrayOutputStream(maxOf(1024, bytes.size / 2)).use { out ->
        bitmap.compress(Bitmap.CompressFormat.JPEG, quality.coerceIn(1, 100), out)
        out.toByteArray()
      }
    } finally {
      if (bitmap !== decoded) decoded.recycle()
      bitmap.recycle()
    }
  }

  fun compress(path: String, quality: Int, maxSide: Int?, outPath: String) {
    val srcFile = File(path)
    val side = maxSide ?: (MAX_SIDE[quality] ?: 0)
    loadPdf(path).use { doc ->
      if (doc.numberOfPages <= 0) fail("This PDF has no pages.")
      for (obj in doc.document.objects) {
        val st = obj.getObject() as? com.tom_roush.pdfbox.cos.COSStream ?: continue
        if (st.getCOSName(COSName.SUBTYPE) != COSName.IMAGE) continue
        val filter = st.getDictionaryObject(COSName.FILTER)
        val jpeg = filter == COSName.DCT_DECODE || (filter is COSArray && filter.size() == 1 && filter.getObject(0) == COSName.DCT_DECODE)
        if (!jpeg) continue
        try {
          val raw = st.createRawInputStream().use { it.readBytes() }
          val out = recompressJpeg(raw, quality, side) ?: continue
          val (w, h) = jpegSize(out) ?: continue
          if (out.size >= raw.size) continue
          st.createRawOutputStream().use { it.write(out) }
          st.setItem(COSName.FILTER, COSName.DCT_DECODE)
          st.setItem(COSName.COLORSPACE, COSName.DEVICERGB)
          st.setInt(COSName.BITS_PER_COMPONENT, 8)
          st.setInt(COSName.WIDTH, w)
          st.setInt(COSName.HEIGHT, h)
          st.removeItem(COSName.DECODE)
          st.removeItem(COSName.DECODE_PARMS)
        } catch (_: Exception) {}
      }
      doc.documentCatalog.cosObject.removeItem(COSName.METADATA)
      val outFile = File(outPath)
      doc.save(outFile)
      if (outFile.length() >= srcFile.length()) {
        srcFile.copyTo(outFile, overwrite = true)
      }
    }
  }

  fun compressToSize(ctx: Context, path: String, targetMb: String, outPath: String) {
    val target = ((targetMb.trim().toDoubleOrNull() ?: 0.0) * 1024 * 1024).toLong()
    if (target <= 0L) fail("Enter the size to fit under, in MB.")
    val srcFile = File(path)
    if (srcFile.length() <= target) {
      compress(path, 80, 0, outPath)
      return
    }
    val tmp = File.createTempFile("cmp-", ".pdf", ctx.cacheDir)
    val bestFile = File.createTempFile("cmp-best-", ".pdf", ctx.cacheDir)
    var hasBest = false
    try {
      for ((q, side) in SIZE_STEPS) {
        compress(path, q, side, tmp.absolutePath)
        if (!hasBest || tmp.length() < bestFile.length()) {
          tmp.copyTo(bestFile, overwrite = true)
          hasBest = true
        }
        if (tmp.length() <= target) {
          tmp.copyTo(File(outPath), overwrite = true)
          return
        }
      }
      (if (hasBest) bestFile else srcFile).copyTo(File(outPath), overwrite = true)
    } finally {
      tmp.delete()
      bestFile.delete()
    }
  }

  fun readMetadata(path: String): Map<String, String> = loadPdf(path).use { doc ->
    val info = doc.documentInformation
    mapOf(
      "title" to info.title.orEmpty(),
      "author" to info.author.orEmpty(),
      "subject" to info.subject.orEmpty(),
      "keywords" to info.keywords.orEmpty(),
    )
  }

  fun writeMetadata(path: String, title: String, author: String, subject: String, keywords: String, outPath: String) {
    loadPdf(path).use { doc ->
      val info = doc.documentInformation
      info.title = title.trim().ifEmpty { null }
      info.author = author.trim().ifEmpty { null }
      info.subject = subject.trim().ifEmpty { null }
      info.keywords = keywords.trim().ifEmpty { null }
      doc.documentInformation = info
      doc.documentCatalog.cosObject.removeItem(COSName.METADATA)
      doc.save(File(outPath))
    }
  }

  private fun realChars(text: String) = text.count { it.isLetterOrDigit() && it.code !in 0xE000..0xF8FF }

  private fun hasScanImage(res: PDResources?, depth: Int = 0): Boolean = res != null && res.xObjectNames.any { name ->
    when (val x = runCatching { res.getXObject(name) }.getOrNull()) {
      is PDImageXObject -> x.width >= 600 && x.height >= 600 && x.width.toLong() * x.height >= 600_000L
      is PDFormXObject -> depth < 2 && hasScanImage(x.resources, depth + 1)
      else -> false
    }
  }

  private fun displayMatrix(box: PDRectangle, rot: Int): Matrix {
    val x = box.lowerLeftX
    val y = box.lowerLeftY
    return when (rot) {
      90 -> Matrix(0f, 1f, -1f, 0f, x + box.width, y)
      180 -> Matrix(-1f, 0f, 0f, -1f, x + box.width, y + box.height)
      270 -> Matrix(0f, -1f, 1f, 0f, x, y + box.height)
      else -> Matrix(1f, 0f, 0f, 1f, x, y)
    }
  }

  fun ocrPdf(path: String, outPath: String) {
    val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
    try {
      loadPdf(path).use { doc ->
        if (doc.numberOfPages <= 0) fail("This PDF has no pages.")
        val stripper = PDFTextStripper()
        var added = 0
        var searchable = 0
        var count = 0
        renderer(path).use { r ->
          count = minOf(doc.numberOfPages, r.pageCount)
          for (i in 0 until count) {
            stripper.startPage = i + 1
            stripper.endPage = i + 1
            val chars = realChars(runCatching { stripper.getText(doc) }.getOrDefault(""))
            if (chars >= (if (hasScanImage(doc.getPage(i).resources)) 300 else 50)) {
              searchable++
              continue
            }
            val lines = r.openPage(i).use { p ->
              val pw0 = p.width.coerceAtLeast(1)
              val ph0 = p.height.coerceAtLeast(1)
              val bw = (pw0 * 3).coerceIn(1, 3000)
              val bh = (ph0 * bw.toFloat() / pw0).toInt().coerceIn(1, 3000)
              val bitmap = Bitmap.createBitmap(bw, bh, Bitmap.Config.ARGB_8888)
              bitmap.eraseColor(Color.WHITE)
              p.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
              try {
                Tasks.await(recognizer.process(InputImage.fromBitmap(bitmap, 0)), 120, TimeUnit.SECONDS)
                  .textBlocks.flatMap { it.lines }
                  .mapNotNull { line ->
                    val box = line.boundingBox ?: return@mapNotNull null
                    val text = winAnsi(line.text).trim()
                    val width = try { PDType1Font.HELVETICA.getStringWidth(text) } catch (_: Exception) { 0f }
                    if (text.isEmpty() || width <= 0f || box.width() <= 0 || box.height() <= 0) null
                    else Triple(text, RectF(box.left / bw.toFloat(), box.top / bh.toFloat(), box.right / bw.toFloat(), box.bottom / bh.toFloat()), width)
                  }
              } finally {
                bitmap.recycle()
              }
            }
            if (lines.isEmpty()) continue
            val page = doc.getPage(i)
            val rot = page.rot
            val box = page.cropBox
            val pw = if (rot % 180 == 0) box.width else box.height
            val ph = if (rot % 180 == 0) box.height else box.width
            if (pw <= 0f || ph <= 0f) continue
            PDPageContentStream(doc, page, PDPageContentStream.AppendMode.APPEND, true, true).use { cs ->
              cs.transform(displayMatrix(box, rot))
              cs.beginText()
              cs.setRenderingMode(RenderingMode.NEITHER)
              for ((text, rect, width) in lines) {
                val size = ((rect.bottom - rect.top) * ph).coerceAtLeast(1f)
                val hScale = (((rect.right - rect.left) * pw) / (width / 1000f * size) * 100f).coerceIn(5f, 1000f)
                cs.setFont(PDType1Font.HELVETICA, size)
                cs.setHorizontalScaling(hScale)
                cs.setTextMatrix(Matrix.getTranslateInstance(rect.left * pw, ph - rect.bottom * ph))
                cs.showText(text)
                added++
              }
              cs.endText()
            }
          }
        }
        if (added > 0) {
          doc.save(File(outPath))
          return
        }
        if (count > 0 && searchable == count) {
          fail("This PDF already has text on every page. Open it in the viewer and hold a word to select and copy it.")
        }
        fail("No text could be read on the pages. They may be blank, handwritten, or too blurry or small to read.")
      }
    } finally {
      recognizer.close()
    }
  }

  fun removeBlankPages(path: String, removeDuplicates: Boolean, outPath: String) {
    loadPdf(path).use { src ->
      if (src.numberOfPages <= 0) fail("This PDF has no pages.")
      val kept = ArrayList<Int>()
      val seen = HashSet<String>()
      renderer(path).use { r ->
        val n = minOf(src.numberOfPages, r.pageCount)
        for (i in 0 until n) {
          val (isBlank, hash) = r.openPage(i).use { p ->
            val bw = 220
            val pw = p.width.coerceAtLeast(1)
            val ph = p.height.coerceAtLeast(1)
            val bh = (ph * bw.toFloat() / pw).toInt().coerceIn(1, 2000)
            val bmp = Bitmap.createBitmap(bw, bh, Bitmap.Config.ARGB_8888)
            try {
              bmp.eraseColor(Color.WHITE)
              p.render(bmp, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
              val pixels = IntArray(bw * bh)
              bmp.getPixels(pixels, 0, bw, 0, 0, bw, bh)
              var dark = 0
              for (px in pixels) {
                val lum = 0.299 * Color.red(px) + 0.587 * Color.green(px) + 0.114 * Color.blue(px)
                if (lum < 235) dark++
              }
              val blank = pixels.isNotEmpty() && (dark.toDouble() / pixels.size) < 0.0025
              val digest = if (!blank && removeDuplicates) {
                val bos = ByteArrayOutputStream()
                bmp.compress(Bitmap.CompressFormat.JPEG, 70, bos)
                MessageDigest.getInstance("MD5").digest(bos.toByteArray()).joinToString("") { "%02x".format(it) }
              } else ""
              blank to digest
            } finally {
              bmp.recycle()
            }
          }
          if (isBlank) continue
          if (removeDuplicates && !seen.add(hash)) continue
          kept.add(i)
        }
      }
      if (kept.isEmpty()) fail("Every page in this PDF looks blank. Nothing to keep.")
      pickToFile(src, kept, File(outPath))
    }
  }

  fun stampQrOnPdf(path: String, data: String, corner: String, outPath: String) {
    val clean = data.trim()
    if (clean.isEmpty()) fail("Enter text or a URL for the QR code.")
    val matrix = try {
      QRCodeWriter().encode(clean, BarcodeFormat.QR_CODE, 0, 0)
    } catch (_: Exception) {
      fail("Text is too long to encode into a QR code.")
    }
    loadPdf(path).use { doc ->
      if (doc.numberOfPages <= 0) fail("This PDF has no pages.")
      val boxSize = 72f
      val pad = 5f
      val outer = boxSize + pad * 2
      val margin = 20f
      for (p in doc.pages) {
        val cb = p.cropBox
        if (cb.width <= 0f || cb.height <= 0f) continue
        val rot = p.rot
        val (dw, dh) = if (rot % 180 != 0) cb.height to cb.width else cb.width to cb.height
        val rawX = when (corner) {
          "tl", "bl" -> margin
          else -> dw - margin - outer
        }
        val rawYTop = when (corner) {
          "tl", "tr" -> margin
          else -> dh - margin - outer
        }
        val sx = rawX.coerceIn(4f, (dw - outer - 4f).coerceAtLeast(4f))
        val syTop = rawYTop.coerceIn(4f, (dh - outer - 4f).coerceAtLeast(4f))
        val at = placeOnPage(listOf(sx / dw, syTop / dh, outer / dw, outer / dh), rot, cb.width, cb.height)
        doc.draw(p) {
          saveGraphicsState()
          transform(Matrix.getTranslateInstance(cb.lowerLeftX + at.x, cb.lowerLeftY + at.y))
          transform(Matrix.getRotateInstance(Math.toRadians(rot.toDouble()), 0f, 0f))
          setNonStrokingColor(1f, 1f, 1f)
          addRect(0f, 0f, outer, outer)
          fill()
          setNonStrokingColor(0f, 0f, 0f)
          val mw = boxSize / matrix.width
          val mh = boxSize / matrix.height
          for (my in 0 until matrix.height) {
            for (mx in 0 until matrix.width) {
              if (matrix.get(mx, my)) {
                addRect(pad + mx * mw, pad + (matrix.height - 1 - my) * mh, mw, mh)
              }
            }
          }
          fill()
          restoreGraphicsState()
        }
      }
      doc.save(File(outPath))
    }
  }

  fun buildScanPdf(sheets: List<Map<String, Any?>>, imagePaths: List<String>, outPath: String) {
    PDDocument().use { doc ->
      val embedded = arrayOfNulls<PDImageXObject>(imagePaths.size)
      for (sheet in sheets) {
        val W = (sheet["w"] as Number).toFloat()
        val H = (sheet["h"] as Number).toFloat()
        val page = PDPage(PDRectangle(W, H))
        doc.addPage(page)
        @Suppress("UNCHECKED_CAST")
        val items = (sheet["items"] as? List<Map<String, Any?>>) ?: emptyList()
        PDPageContentStream(doc, page).use { cs ->
          for (it in items) {
            val imgIdx = (it["img"] as Number).toInt()
            val x = (it["x"] as Number).toFloat()
            val y = (it["y"] as Number).toFloat()
            val w = (it["w"] as Number).toFloat()
            val h = (it["h"] as Number).toFloat()
            val cx = (it["cx"] as Number).toFloat()
            val cy = (it["cy"] as Number).toFloat()
            val cw = (it["cw"] as Number).toFloat().coerceAtLeast(0.01f)
            val ch = (it["ch"] as Number).toFloat().coerceAtLeast(0.01f)
            val image = embedded[imgIdx] ?: run {
              val f = File(imagePaths[imgIdx].removePrefix("file://"))
              val head = ByteArray(2)
              f.inputStream().use { s -> s.read(head) }
              if (head[0] == 0xFF.toByte() && head[1] == 0xD8.toByte()) {
                f.inputStream().use { s -> JPEGFactory.createFromStream(doc, s) }
              } else {
                val bmp = BitmapFactory.decodeFile(f.path) ?: fail("Could not read ${f.name}")
                try {
                  JPEGFactory.createFromImage(doc, bmp, 0.92f)
                } finally {
                  bmp.recycle()
                }
              }.also { e -> embedded[imgIdx] = e }
            }
            val fullW = w / cw
            val fullH = h / ch
            cs.saveGraphicsState()
            cs.addRect(x, y, w, h)
            cs.clip()
            cs.drawImage(image, x - cx * fullW, y - (1f - cy - ch) * fullH, fullW, fullH)
            cs.restoreGraphicsState()
          }
        }
      }
      doc.save(File(outPath))
    }
  }
}
