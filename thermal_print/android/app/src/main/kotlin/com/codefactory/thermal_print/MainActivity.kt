package com.codefactory.thermal_print

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    companion object {
        private const val TAG = "MainActivity"
        private const val PRINT_FILE_CHANNEL = "com.codefactory.thermal_print/print_file"
    }

    // Holds a file path received before the Flutter engine / Dart handler is ready.
    private var pendingFilePath: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        ensureServiceNotificationChannel()
        super.onCreate(savedInstanceState)
        handlePrintFileIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handlePrintFileIntent(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PRINT_FILE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // Dart polls this on cold start to get a file that arrived before
                    // the Dart method handler was registered.
                    "getPendingFile" -> {
                        Log.d(TAG, "getPendingFile: returning $pendingFilePath")
                        result.success(pendingFilePath)
                        pendingFilePath = null
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun handlePrintFileIntent(intent: Intent?) {
        if (intent?.action != CodePrintService.ACTION_PRINT_FILE) return
        val path = intent.getStringExtra(CodePrintService.EXTRA_FILE_PATH) ?: return
        Log.d(TAG, "handlePrintFileIntent: path=$path")

        val engine = flutterEngine
        if (engine != null) {
            // App is already running — Dart handler is live, deliver directly.
            MethodChannel(engine.dartExecutor.binaryMessenger, PRINT_FILE_CHANNEL)
                .invokeMethod("printFile", path)
        } else {
            // Cold start — engine not ready yet; Dart will poll via getPendingFile.
            pendingFilePath = path
        }
    }

    private fun ensureServiceNotificationChannel() {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val channelId = "printer_service_channel"
        val existing = manager.getNotificationChannel(channelId)
        if (existing != null && existing.importance == NotificationManager.IMPORTANCE_NONE) {
            manager.deleteNotificationChannel(channelId)
        }
        if (manager.getNotificationChannel(channelId) == null) {
            val channel = NotificationChannel(
                channelId,
                "Printer Service",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Thermal printer background connection"
                setShowBadge(false)
            }
            manager.createNotificationChannel(channel)
        }
    }
}
