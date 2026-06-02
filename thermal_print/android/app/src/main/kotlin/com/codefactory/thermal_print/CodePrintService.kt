package com.codefactory.thermal_print

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.pdf.PdfRenderer
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.print.PrintAttributes
import android.print.PrinterCapabilitiesInfo
import android.print.PrinterId
import android.print.PrinterInfo
import android.printservice.PrintJob
import android.printservice.PrintService
import android.printservice.PrinterDiscoverySession
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.net.InetSocketAddress
import java.net.Socket

class CodePrintService : PrintService() {

    companion object {
        private const val TAG = "CodePrintService"
        // shared_preferences_android 2.x StringList prefix
        private const val SP_LIST_PREFIX = "VGhpcyBpcyB0aGUgcHJlZml4IGZvciBhIGxpc3Qu!"
        // 80 mm at 203 DPI = 576 dots; 576/8 = 72 bytes per raster line
        private const val PAPER_WIDTH_DOTS = 576
        private const val BAND_HEIGHT = 4096          // dots per render band (~9 MB ARGB_8888 each)
        private const val SOCKET_CONNECT_TIMEOUT_MS = 8_000
        private const val SOCKET_WRITE_TIMEOUT_MS = 15_000
        private const val KEEP_ALIVE_INTERVAL_MS = 5_000L
        // Kept so MainActivity.kt compiles; this service no longer sends the intent.
        const val ACTION_PRINT_FILE = "com.codefactory.thermal_print.PRINT_FILE"
        const val EXTRA_FILE_PATH = "file_path"
    }

    // ---------------------------------------------------------------------------
    // Keep-alive machinery — re-sends addPrinters() every 5 s while tracking is
    // active. This is what keeps the printer IDLE (not "unavailable") on Android 16.
    // ---------------------------------------------------------------------------

    private val handler = Handler(Looper.getMainLooper())
    private var activeSession: PrinterDiscoverySession? = null

    private val keepAliveRunnable = object : Runnable {
        override fun run() {
            activeSession?.let { s ->
                val printer = buildPrinter()
                s.addPrinters(listOf(printer))
                Log.d(TAG, "keepAlive: addPrinters status=${printer.status}")
            }
            handler.postDelayed(this, KEEP_ALIVE_INTERVAL_MS)
        }
    }

    // ---------------------------------------------------------------------------
    // PrintService lifecycle
    // ---------------------------------------------------------------------------

    override fun onConnected() {
        Log.d(TAG, "onConnected()")
    }

    override fun onDisconnected() {
        Log.d(TAG, "onDisconnected()")
        handler.removeCallbacks(keepAliveRunnable)
        activeSession = null
    }

    // ---------------------------------------------------------------------------
    // SharedPreferences helpers
    // ---------------------------------------------------------------------------

    private data class PrinterConfig(val name: String, val host: String, val port: Int)

    private fun loadDefaultPrinter(): PrinterConfig? {
        return try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val raw = prefs.getString("flutter.printers", null)
            Log.d(TAG, "loadDefaultPrinter: raw=${raw?.take(120)}")
            if (raw == null || !raw.startsWith(SP_LIST_PREFIX)) return null
            val arr = JSONArray(raw.substring(SP_LIST_PREFIX.length))
            for (i in 0 until arr.length()) {
                val obj = JSONObject(arr.getString(i))
                if (obj.optBoolean("isDefault", false)) {
                    val host = obj.optString("host", "").trim()
                    val port = obj.optInt("port", 9100)
                    val name = obj.optString("name", "printer")
                    if (host.isNotEmpty()) {
                        Log.d(TAG, "loadDefaultPrinter: '$name' at $host:$port")
                        return PrinterConfig(name, host, port)
                    }
                }
            }
            Log.w(TAG, "loadDefaultPrinter: no default printer with host")
            null
        } catch (e: Exception) {
            Log.e(TAG, "loadDefaultPrinter: ${e.message}", e)
            null
        }
    }

    private fun defaultPrinterLabel(): String {
        return try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val raw = prefs.getString("flutter.printers", null) ?: return "code_print"
            if (!raw.startsWith(SP_LIST_PREFIX)) return "code_print"
            val arr = JSONArray(raw.substring(SP_LIST_PREFIX.length))
            for (i in 0 until arr.length()) {
                val obj = JSONObject(arr.getString(i))
                if (obj.optBoolean("isDefault", false)) {
                    return obj.optString("name", "code_print")
                }
            }
            "code_print"
        } catch (e: Exception) {
            Log.e(TAG, "defaultPrinterLabel: ${e.message}", e)
            "code_print"
        }
    }

    // ---------------------------------------------------------------------------
    // Printer builder — called from discovery session AND from keep-alive runnable
    // ---------------------------------------------------------------------------

    private fun buildPrinter(): PrinterInfo {
        val id = generatePrinterId("code_print_main")
        val label = defaultPrinterLabel()
        // 80 mm ≈ 3150 mils; height 200000 mils = 200 in (~5 m) — prevents WebView pagination
        val roll80mm = PrintAttributes.MediaSize("THERMAL_80MM", "Thermal 80mm", 3150, 200_000)
        val roll57mm = PrintAttributes.MediaSize("THERMAL_57MM", "Thermal 57mm", 2244, 200_000)
        val caps = PrinterCapabilitiesInfo.Builder(id).apply {
            addMediaSize(roll80mm, true)
            addMediaSize(roll57mm, false)
            addResolution(PrintAttributes.Resolution("RES_203", "203 DPI", 203, 203), true)
            setColorModes(
                PrintAttributes.COLOR_MODE_MONOCHROME,
                PrintAttributes.COLOR_MODE_MONOCHROME
            )
        }.build()
        Log.d(TAG, "buildPrinter: label='$label'")
        return PrinterInfo.Builder(id, label, PrinterInfo.STATUS_IDLE)
            .setCapabilities(caps)
            .build()
    }

    // ---------------------------------------------------------------------------
    // Printer discovery
    // ---------------------------------------------------------------------------

    override fun onCreatePrinterDiscoverySession(): PrinterDiscoverySession {
        Log.d(TAG, "onCreatePrinterDiscoverySession()")
        return object : PrinterDiscoverySession() {

            init {
                activeSession = this
            }

            override fun onStartPrinterDiscovery(priorityList: MutableList<PrinterId>) {
                Log.d(TAG, "onStartPrinterDiscovery")
                addPrinters(listOf(buildPrinter()))
            }

            override fun onStopPrinterDiscovery() {
                Log.d(TAG, "onStopPrinterDiscovery")
            }

            override fun onValidatePrinters(printerIds: MutableList<PrinterId>) {
                Log.d(TAG, "onValidatePrinters: ${printerIds.size} ids")
            }

            override fun onStartPrinterStateTracking(printerId: PrinterId) {
                Log.d(TAG, "onStartPrinterStateTracking: $printerId")
                addPrinters(listOf(buildPrinter()))
                // Kick off periodic keep-alive so Android 16 doesn't mark printer unavailable
                handler.removeCallbacks(keepAliveRunnable)
                handler.postDelayed(keepAliveRunnable, KEEP_ALIVE_INTERVAL_MS)
            }

            override fun onStopPrinterStateTracking(printerId: PrinterId) {
                Log.d(TAG, "onStopPrinterStateTracking: $printerId")
                handler.removeCallbacks(keepAliveRunnable)
            }

            override fun onDestroy() {
                Log.d(TAG, "PrinterDiscoverySession.onDestroy()")
                handler.removeCallbacks(keepAliveRunnable)
                activeSession = null
            }
        }
    }

    // ---------------------------------------------------------------------------
    // Print job handling — RawBT pattern: get pfd, start, then blocking pipe read
    // ---------------------------------------------------------------------------

    override fun onPrintJobQueued(printJob: PrintJob) {
        Log.d(TAG, "onPrintJobQueued: jobId=${printJob.id} label=${printJob.info.label}")

        // Get the document descriptor BEFORE calling start() — the pipe's read end is
        // pre-allocated by the spooler. After start(), the spooler triggers
        // PrintDocumentAdapter.onWrite() which writes the PDF into the write end and
        // closes it. Our blocking read below drains everything until EOF.
        val pfd = printJob.document.data
        if (pfd == null) {
            Log.e(TAG, "onPrintJobQueued: document.data is null before start — failing")
            printJob.fail("No document data")
            return
        }

        printJob.start()
        Log.d(TAG, "onPrintJobQueued: started, dispatching blocking read to background thread")

        Thread {
            var tempFile: File? = null
            try {
                // Step 1: blocking pipe drain — reads until Android closes the write end (EOF)
                Log.d(TAG, "pipeRead: opening FileInputStream on pfd")
                val pdfBytes = ByteArrayOutputStream().also { baos ->
                    val buf = ByteArray(8192)
                    pfd.use {
                        FileInputStream(it.fileDescriptor).use { fis ->
                            var n: Int
                            while (fis.read(buf).also { n = it } != -1) {
                                baos.write(buf, 0, n)
                            }
                        }
                    }
                }.toByteArray()
                Log.d(TAG, "pipeRead: got ${pdfBytes.size} bytes of PDF")

                if (pdfBytes.isEmpty()) {
                    printJob.fail("PDF pipe closed with 0 bytes")
                    return@Thread
                }

                // Step 2: write PDF to seekable temp file (PdfRenderer needs seekable fd)
                tempFile = File(cacheDir, "printjob_${System.currentTimeMillis()}.pdf")
                tempFile.writeBytes(pdfBytes)
                Log.d(TAG, "tempFile: ${tempFile.absolutePath} (${tempFile.length()} bytes)")

                // Step 3: read printer config
                val config = loadDefaultPrinter()
                if (config == null) {
                    printJob.fail("No default printer configured with a host address")
                    return@Thread
                }

                // Step 4: render PDF → ESC/POS raster
                Log.d(TAG, "render: starting PDF→ESC/POS conversion")
                val escPos = renderPdfToEscPos(tempFile)
                Log.d(TAG, "render: ${escPos.size} ESC/POS bytes ready")

                // Step 5: send via TCP
                Log.d(TAG, "tcp: connecting to ${config.host}:${config.port}")
                sendViaTcp(config.host, config.port, escPos)
                Log.d(TAG, "tcp: sent successfully")

                // complete() enforces main-thread access — dispatch via handler
                handler.post {
                    try { printJob.complete() } catch (ex: Exception) {
                        Log.e(TAG, "complete() failed: ${ex.message}", ex)
                    }
                }
                Log.d(TAG, "job completed")
                // Hold so the main-thread IPC can finish before Android idles the process
                try { Thread.sleep(3000) } catch (_: InterruptedException) {}
            } catch (e: Exception) {
                Log.e(TAG, "job failed: ${e.message}", e)
                // fail() also enforces main-thread access
                handler.post {
                    try { printJob.fail(e.message ?: "unknown error") } catch (_: Exception) {}
                }
                try { Thread.sleep(1000) } catch (_: InterruptedException) {}
            } finally {
                tempFile?.delete()
            }
        }.start()
    }

    override fun onRequestCancelPrintJob(printJob: PrintJob) {
        Log.d(TAG, "onRequestCancelPrintJob: ${printJob.id}")
        printJob.cancel()
    }

    // ---------------------------------------------------------------------------
    // PDF → ESC/POS raster rendering using android.graphics.pdf.PdfRenderer (API 21+)
    // ---------------------------------------------------------------------------

    private fun renderPdfToEscPos(pdfFile: File): ByteArray {
        val out = ByteArrayOutputStream()

        // ESC @ — initialize / reset printer state
        out.write(byteArrayOf(0x1B, 0x40))

        val pfd = ParcelFileDescriptor.open(pdfFile, ParcelFileDescriptor.MODE_READ_ONLY)
        PdfRenderer(pfd).use { renderer ->
            Log.d(TAG, "render: ${renderer.pageCount} page(s)")
            for (i in 0 until renderer.pageCount) {
                renderer.openPage(i).use { page ->
                    Log.d(TAG, "render: page $i — ${page.width}×${page.height} pts")
                    out.write(renderPageBanded(page))
                }
                if (i < renderer.pageCount - 1) {
                    out.write(byteArrayOf(0x1B, 0x64, 1))  // ESC d 1 — feed 1 line (no cut between pages)
                }
            }
        }

        // Final feed + partial cut
        out.write(byteArrayOf(0x1B, 0x64, 6))           // ESC d 6 — feed 6 lines
        out.write(byteArrayOf(0x1D, 0x56, 0x42, 0))     // GS V B 0 — partial cut

        return out.toByteArray()
    }

    private fun trimTrailingWhitespace(src: Bitmap): Bitmap {
        val width = src.width
        val height = src.height
        val row = IntArray(width)
        var lastContentRow = -1

        // Recorre de abajo hacia arriba; en cuanto encuentra contenido, para.
        for (y in height - 1 downTo 0) {
            src.getPixels(row, 0, width, 0, y, width, 1)
            var hasDark = false
            for (x in 0 until width) {
                val p = row[x]
                val lum = (Color.red(p) * 0.299 +
                           Color.green(p) * 0.587 +
                           Color.blue(p) * 0.114)
                if (lum < 128) { hasDark = true; break }
            }
            if (hasDark) { lastContentRow = y; break }
        }

        // Si no hay contenido, deja una franja mínima para no crashear.
        if (lastContentRow < 0) lastContentRow = 0

        // Deja un pequeño margen inferior (ej. 24 dots ≈ 3mm) para que no quede pegado al corte.
        val bottomMargin = 24
        val newHeight = (lastContentRow + 1 + bottomMargin).coerceAtMost(height)

        if (newHeight >= height) return src  // nada que recortar

        return Bitmap.createBitmap(src, 0, 0, width, newHeight)
    }

    // Renders a page as a sequence of BAND_HEIGHT-dot tall bands.
    // Each band is rendered with a width-anchored Matrix so content always fills 576 dots.
    // Stops early when a fully blank band is found after content, avoiding OOM on 200-inch PDFs.
    private fun renderPageBanded(page: PdfRenderer.Page): ByteArray {
        val scale = PAPER_WIDTH_DOTS.toFloat() / page.width.toFloat()
        val totalH = (page.height * scale).toInt().coerceAtLeast(1)
        val out = ByteArrayOutputStream()
        Log.d(TAG, "renderPageBanded: scale=$scale totalH=$totalH")

        // prevBand: the last non-blank band seen — held in memory so we can trim it
        // once we know it's truly the last (either next band is blank or page ends).
        var prevBand: Bitmap? = null
        var y = 0

        while (y < totalH) {
            val bandH = BAND_HEIGHT.coerceAtMost(totalH - y)

            // Scale uniformly anchored to width; translate so this band's rows land at y=0.
            val renderBmp = Bitmap.createBitmap(PAPER_WIDTH_DOTS, bandH, Bitmap.Config.ARGB_8888)
            val matrix = Matrix().apply {
                setScale(scale, scale)
                postTranslate(0f, -y.toFloat())
            }
            page.render(renderBmp, null, matrix, PdfRenderer.Page.RENDER_MODE_FOR_PRINT)
            val bandBmp = toBW(renderBmp)
            renderBmp.recycle()

            if (bandHasContent(bandBmp)) {
                // prevBand (if any) is confirmed full-content — flush it without trimming.
                prevBand?.let { prev ->
                    out.write(encodeRaster(prev))
                    prev.recycle()
                }
                prevBand = bandBmp
            } else {
                bandBmp.recycle()
                if (prevBand != null) {
                    // prevBand is the last content band — trim trailing whitespace and encode.
                    val trimmed = trimTrailingWhitespace(prevBand!!)
                    out.write(encodeRaster(trimmed))
                    if (trimmed !== prevBand) trimmed.recycle()
                    prevBand!!.recycle()
                    prevBand = null
                    Log.d(TAG, "renderPageBanded: blank band at y=$y, early stop")
                    break
                }
                // No content encountered yet — skip leading blank bands.
            }

            y += bandH
        }

        // Flush last content band if page ended without a trailing blank band.
        prevBand?.let { prev ->
            val trimmed = trimTrailingWhitespace(prev)
            out.write(encodeRaster(trimmed))
            if (trimmed !== prev) trimmed.recycle()
            prev.recycle()
        }

        return out.toByteArray()
    }

    private fun bandHasContent(bmp: Bitmap): Boolean {
        val row = IntArray(bmp.width)
        for (y in 0 until bmp.height) {
            bmp.getPixels(row, 0, bmp.width, 0, y, bmp.width, 1)
            for (x in 0 until bmp.width) {
                val p = row[x]
                val lum = Color.red(p) * 0.299 + Color.green(p) * 0.587 + Color.blue(p) * 0.114
                if (lum < 128) return true
            }
        }
        return false
    }

    // Composites the rendered page onto a white background so transparent areas
    // become white (not black) after 1-bit quantisation.
    private fun toBW(src: Bitmap): Bitmap {
        val bw = Bitmap.createBitmap(src.width, src.height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bw)
        canvas.drawColor(Color.WHITE)
        canvas.drawBitmap(src, 0f, 0f, null)
        return bw
    }

    private fun encodeRaster(bitmap: Bitmap): ByteArray {
        val width = bitmap.width
        val height = bitmap.height
        val bytesPerLine = (width + 7) / 8
        val out = ByteArrayOutputStream()
    
        out.write(0x1D); out.write(0x76); out.write(0x30); out.write(0x00)
        out.write(bytesPerLine and 0xFF)
        out.write((bytesPerLine shr 8) and 0xFF)
        out.write(height and 0xFF)
        out.write((height shr 8) and 0xFF)
    
        val rowPixels = IntArray(width)
        for (y in 0 until height) {
            bitmap.getPixels(rowPixels, 0, width, 0, y, width, 1)
            for (xByte in 0 until bytesPerLine) {
                var b = 0
                for (bit in 0 until 8) {
                    val x = xByte * 8 + bit
                    if (x < width) {
                        val pixel = rowPixels[x]
                        val lum = (Color.red(pixel) * 0.299 +
                                   Color.green(pixel) * 0.587 +
                                   Color.blue(pixel) * 0.114).toInt()
                        if (lum < 128) b = b or (0x80 ushr bit)
                    }
                }
                out.write(b)
            }
        }
        return out.toByteArray()
    }

    // ---------------------------------------------------------------------------
    // TCP send
    // ---------------------------------------------------------------------------

    private fun sendViaTcp(host: String, port: Int, data: ByteArray) {
        Socket().use { socket ->
            socket.connect(InetSocketAddress(host, port), SOCKET_CONNECT_TIMEOUT_MS)
            socket.soTimeout = SOCKET_WRITE_TIMEOUT_MS
            Log.d(TAG, "sendViaTcp: connected to $host:$port, writing ${data.size} bytes")
            socket.getOutputStream().apply {
                write(data)
                flush()
            }
            Log.d(TAG, "sendViaTcp: done")
        }
    }
}
