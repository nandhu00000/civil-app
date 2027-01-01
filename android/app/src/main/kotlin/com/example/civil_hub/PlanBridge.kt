package com.example.civil_hub

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.Paint
import android.graphics.pdf.PdfDocument
import android.net.Uri
import android.os.Bundle
import android.os.CancellationSignal
import android.os.ParcelFileDescriptor
import android.print.*
import android.text.StaticLayout
import android.text.TextPaint
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel.Result
import java.io.File
import java.io.FileOutputStream
import kotlin.concurrent.thread

class PlanBridge(private val activity: Activity) {
    companion object { const val SAVE = 4203 }
    private var pending: Pair<File, Result>? = null
    private val prefs by lazy { activity.getSharedPreferences("cutting", Context.MODE_PRIVATE) }

    fun handle(call: MethodCall, result: Result) {
        when (call.method) {
            "load" -> result.success(prefs.getString("ledger", null))
            "save" -> thread {
                val saved = runCatching {
                    prefs.edit().putString("ledger", call.arguments as String).commit()
                }.getOrDefault(false)
                activity.runOnUiThread {
                    if (saved) result.success(null) else result.error("save", "Storage error", null)
                }
            }
            "download", "print", "share" -> thread {
                try {
                    val folder = File(activity.cacheDir, "plans").apply { mkdirs() }
                    val file = File.createTempFile("CivilHub-", ".pdf", folder)
                    val pages = PlanPdf().write(call.arguments as Map<*, *>, file)
                    activity.runOnUiThread {
                        try {
                            when (call.method) {
                                "download" -> {
                                    check(pending == null)
                                    pending = file to result
                                    val save = Intent(Intent.ACTION_CREATE_DOCUMENT)
                                        .addCategory(Intent.CATEGORY_OPENABLE)
                                        .setType("application/pdf")
                                        .putExtra(Intent.EXTRA_TITLE, "CivilHub-Cutting.pdf")
                                    activity.startActivityForResult(save, SAVE)
                                }
                                "share" -> {
                                    val uri = FileProvider.getUriForFile(activity, activity.packageName + ".plans", file)
                                    val send = Intent(Intent.ACTION_SEND)
                                        .setType("application/pdf").putExtra(Intent.EXTRA_STREAM, uri)
                                        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                    activity.startActivity(Intent.createChooser(send, "Civil Hub"))
                                    result.success(true)
                                }
                                else -> {
                                    val printer = activity.getSystemService(Context.PRINT_SERVICE) as PrintManager
                                    printer.print("Civil Hub", PlanPrint(file, pages), null)
                                    result.success(true)
                                }
                            }
                        } catch (_: Exception) {
                            if (pending?.second == result) pending = null
                            result.error("export", "Action unavailable", null)
                        }
                    }
                } catch (_: Exception) {
                    activity.runOnUiThread { result.error("pdf", "Cannot create PDF", null) }
                }
            }
            else -> result.notImplemented()
        }
    }

    fun download(code: Int, uri: Uri?) {
        val (file, result) = pending ?: return
        pending = null
        if (code != Activity.RESULT_OK || uri == null) {
            result.success(false)
            return
        }
        thread {
            val ok = runCatching {
                checkNotNull(activity.contentResolver.openOutputStream(uri)).use { dest ->
                    file.inputStream().use { it.copyTo(dest) }
                }
            }.isSuccess
            activity.runOnUiThread {
                if (ok) result.success(true) else result.error("save", "Cannot write PDF", null)
            }
        }
    }
}

private class PlanPrint(val file: File, val pages: Int) : PrintDocumentAdapter() {
    override fun onLayout(old: PrintAttributes?, new: PrintAttributes?, signal: CancellationSignal,
                          callback: LayoutResultCallback, extras: Bundle?) {
        if (signal.isCanceled) callback.onLayoutCancelled()
        else callback.onLayoutFinished(PrintDocumentInfo.Builder(file.name)
            .setContentType(PrintDocumentInfo.CONTENT_TYPE_DOCUMENT).setPageCount(pages).build(), false)
    }

    override fun onWrite(ranges: Array<out PageRange>, destination: ParcelFileDescriptor,
                         signal: CancellationSignal, callback: WriteResultCallback) {
        thread {
            try {
                ParcelFileDescriptor.AutoCloseOutputStream(destination).use { out ->
                    file.inputStream().use { it.copyTo(out) }
                }
                if (signal.isCanceled) callback.onWriteCancelled()
                else callback.onWriteFinished(arrayOf(PageRange.ALL_PAGES))
            } catch (_: Exception) { callback.onWriteFailed("Cannot print PDF") }
        }
    }
}

private class PlanPdf {
    private val pdf = PdfDocument()
    private lateinit var page: PdfDocument.Page
    private val pen = Paint(Paint.ANTI_ALIAS_FLAG)
    private val textPaint = TextPaint(Paint.ANTI_ALIAS_FLAG)
    private var y = 0
    private var count = 0

    private fun newPage() {
        if (count > 0) pdf.finishPage(page)
        page = pdf.startPage(PdfDocument.PageInfo.Builder(595, 842, ++count).create())
        textPaint.color = Color.rgb(15, 56, 72)
        textPaint.textSize = 16f
        page.canvas.drawText("Civil Hub   /   $count", 34f, 42f, textPaint)
        y = 60
    }

    private fun line(value: String, size: Float = 11f) {
        textPaint.textSize = size
        val layout = StaticLayout.Builder.obtain(value, 0, value.length, textPaint, 525).build()
        if (y + layout.height > 800) newPage()
        page.canvas.save()
        page.canvas.translate(34f, y.toFloat())
        layout.draw(page.canvas)
        page.canvas.restore()
        y += layout.height + 6
    }

    fun write(data: Map<*, *>, file: File): Int {
        try {
            newPage()
            line(data["title"].toString(), 15f)
            for (s in data["summary"] as List<*>) line(s.toString())
            for (entry in data["rods"] as List<*>) {
                val rod = entry as Map<*, *>
                if (y > 650) newPage()
                y += 12
                line(rod["title"].toString(), 13f)
                val pieces = rod["pieces"] as List<*>
                val top = y.toFloat()
                pen.color = if (rod["reuse"] == true) Color.rgb(255,211,76) else Color.DKGRAY
                page.canvas.drawRect(34f, top, 559f, top+17f, pen)
                for (item in pieces) {
                    val p = item as Map<*, *>
                    fun x(key: String) = 34f + 525f * (p[key] as Number).toFloat()
                    pen.color = if (p["done"] == true) Color.rgb(33,169,104) else Color.rgb(71,160,234)
                    page.canvas.drawRect(x("start"),top,x("end"),top+17f,pen)
                    pen.color = Color.DKGRAY
                    page.canvas.drawRect(x("end"),top,x("after"),top+17f,pen)
                }
                pen.color = Color.RED
                pen.strokeWidth = 1.5f
                for (item in pieces) {
                    val p = item as Map<*, *>
                    val x = 34f + 525f * (p["end"] as Number).toFloat()
                    if (p["cut"] == true) page.canvas.drawLine(x,top-3f,x,top+20f,pen)
                }
                y += 25
                line("${pieces.size} pcs   /   ${rod["tail"]}")
                for (item in pieces) {
                    val p = item as Map<*, *>
                    if (y > 730) { newPage(); line(rod["title"].toString()) }
                    line((if (p["done"] == true) "[x]  " else "[ ]  ") + p["text"], 10f)
                }
            }
            pdf.finishPage(page)
            FileOutputStream(file).use { pdf.writeTo(it) }
            return count
        } finally { pdf.close() }
    }
}
