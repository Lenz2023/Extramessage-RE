package com.yishijie.yishijie_comm

import android.app.Activity
import android.app.ActivityManager
import android.app.AlarmManager
import android.app.ApplicationExitInfo
import android.app.NotificationManager
import android.content.ComponentName
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.os.PowerManager
import android.os.Process
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.PrintWriter
import java.io.StringWriter
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class MainActivity : FlutterActivity() {
    private var websiteChannel: MethodChannel? = null
    private val pendingWebsiteLinks = java.util.ArrayDeque<String>()
    private var pendingSaveResult: MethodChannel.Result? = null
    private var pendingSaveBytes: ByteArray? = null
    private var pendingSaveFilename: String? = null
    private var pendingPickResult: MethodChannel.Result? = null

    private fun captureWebsiteLink(intent: Intent?) {
        val data = intent?.data ?: return
        if (intent?.action != Intent.ACTION_VIEW ||
            data.scheme != "yishijie" || data.host != "library") return
        if (!pendingWebsiteLinks.contains(data.toString())) pendingWebsiteLinks.addLast(data.toString())
        websiteChannel?.invokeMethod("linkReady", null)
    }
    companion object {
        private const val DIAG_CHANNEL = "yishijie/diag"
        private const val KEEPALIVE_CHANNEL = "yishijie/keepalive"
        private const val FILES_CHANNEL = "yishijie/files"
        private const val REQ_SAVE_FILE = 4101
        private const val REQ_PICK_FILE = 4102
        private const val MAX_PICK_BYTES = 20 * 1024 * 1024
        @Volatile
        private var handlerInstalled = false
    }

    private fun nowStr(): String {
        return SimpleDateFormat("HH:mm:ss.SSS", Locale.US).format(Date())
    }

    private fun appendLifecycle(event: String) {
        try {
            val file = File(filesDir, "diag_lifecycle.log")
            val line = "${nowStr()} [pid=${Process.myPid()}] $event\n"
            file.appendText(line)
            val lines = file.readLines()
            if (lines.size > 60) {
                file.writeText(lines.takeLast(50).joinToString("\n") + "\n")
            }
        } catch (_: Throwable) {
        }
    }

    private fun installUncaughtHandler() {
        if (handlerInstalled) return
        handlerInstalled = true
        val prev = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, throwable ->
            try {
                val sw = StringWriter()
                throwable.printStackTrace(PrintWriter(sw))
                val file = File(filesDir, "diag_uncaught.log")
                file.writeText(
                    "time=${nowStr()} pid=${Process.myPid()} thread=${thread.name}\n$sw\n"
                )
            } catch (_: Throwable) {
            }
            prev?.uncaughtException(thread, throwable)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        captureWebsiteLink(intent)
        installUncaughtHandler()
        appendLifecycle("onCreate saved=${savedInstanceState != null} action=${intent?.action} flags=0x${Integer.toHexString(intent?.flags ?: 0)}")
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        appendLifecycle("onNewIntent action=${intent.action} flags=0x${Integer.toHexString(intent.flags)}")
        super.onNewIntent(intent)
        setIntent(intent)
        captureWebsiteLink(intent)
    }

    override fun onStart() {
        appendLifecycle("onStart")
        super.onStart()
    }

    override fun onResume() {
        appendLifecycle("onResume")
        super.onResume()
    }

    override fun onPause() {
        appendLifecycle("onPause isFinishing=$isFinishing isChangingConfig=$isChangingConfigurations")
        super.onPause()
    }

    override fun onStop() {
        appendLifecycle("onStop isFinishing=$isFinishing isChangingConfig=$isChangingConfigurations")
        super.onStop()
    }

    override fun onDestroy() {
        appendLifecycle("onDestroy isFinishing=$isFinishing isChangingConfig=$isChangingConfigurations")
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "yishijie/profile")
            .setMethodCallHandler { call, result ->
                if (call.method == "userName") {
                    result.success(runCatching { getSystemService(android.os.UserManager::class.java)?.userName }.getOrNull())
                } else result.notImplemented()
            }
        websiteChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "yishijie/website")
        websiteChannel?.setMethodCallHandler { call, result ->
            if (call.method == "takeLink") {
                val link = pendingWebsiteLinks.pollFirst()
                if (pendingWebsiteLinks.isEmpty() && intent?.data?.scheme == "yishijie") intent.data = null
                result.success(link)
            } else if (call.method == "openWebsite") {
                val raw = call.arguments as? String
                val target = raw?.let { Uri.parse(it) }
                if (target == null || target.scheme !in listOf("http", "https") ||
                    target.host.isNullOrBlank() || !target.userInfo.isNullOrEmpty()) {
                    result.success(false)
                } else {
                    try {
                        startActivity(Intent(Intent.ACTION_VIEW, target).apply {
                            addCategory(Intent.CATEGORY_BROWSABLE)
                        })
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }
            } else {
                result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, DIAG_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "getDiagReport") {
                    result.success(buildDiagReport())
                } else {
                    result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, KEEPALIVE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getPermissionStatus" -> result.success(getKeepAlivePermissionStatus())
                    "requestIgnoreBatteryOptimizations" -> {
                        requestIgnoreBatteryOptimizations()
                        result.success(null)
                    }
                    "openNotificationSettings" -> {
                        openNotificationSettings()
                        result.success(null)
                    }
                    "openExactAlarmSettings" -> {
                        openExactAlarmSettings()
                        result.success(null)
                    }
                    "openManufacturerAutoStart" -> {
                        openManufacturerAutoStart()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, FILES_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveToDownloads" -> {
                        val filename = call.argument<String>("filename") ?: "yishijie_save.zip"
                        val bytes = call.argument<ByteArray>("bytes")
                        val mimeType = call.argument<String>("mimeType") ?: "application/zip"
                        if (bytes == null) {
                            result.success(mapOf("saved" to false, "error" to "存档数据为空"))
                        } else {
                            handleSaveToDownloads(filename, bytes, mimeType, result)
                        }
                    }
                    "saveWithPicker" -> {
                        val filename = call.argument<String>("filename") ?: "yishijie_save.zip"
                        val bytes = call.argument<ByteArray>("bytes")
                        val mimeType = call.argument<String>("mimeType") ?: "application/zip"
                        if (bytes == null) {
                            result.success(mapOf("saved" to false, "error" to "存档数据为空"))
                        } else {
                            launchSavePicker(filename, bytes, mimeType, result)
                        }
                    }
                    "shareContentUri" -> {
                        val uriStr = call.argument<String>("uri")
                        val mimeType = call.argument<String>("mimeType") ?: "application/zip"
                        val subject = call.argument<String>("subject") ?: "异次元通讯存档备份"
                        result.success(shareContentUri(uriStr, mimeType, subject))
                    }
                    "pickFile" -> {
                        launchPickFile(result)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun handleSaveToDownloads(
        filename: String,
        bytes: ByteArray,
        mimeType: String,
        result: MethodChannel.Result,
    ) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            var insertedUri: Uri? = null
            try {
                val values = ContentValues().apply {
                    put(MediaStore.Downloads.DISPLAY_NAME, filename)
                    put(MediaStore.Downloads.MIME_TYPE, mimeType)
                    put(
                        MediaStore.Downloads.RELATIVE_PATH,
                        "${Environment.DIRECTORY_DOWNLOADS}/异次元通讯",
                    )
                    put(MediaStore.Downloads.IS_PENDING, 1)
                }
                val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                if (uri != null) {
                    insertedUri = uri
                    contentResolver.openOutputStream(uri)?.use { out ->
                        out.write(bytes)
                        out.flush()
                    } ?: error("无法打开下载目录输出流")
                    val done = ContentValues().apply {
                        put(MediaStore.Downloads.IS_PENDING, 0)
                    }
                    contentResolver.update(uri, done, null, null)
                    val displayName = queryDisplayName(uri) ?: filename
                    result.success(
                        mapOf(
                            "saved" to true,
                            "location" to "Download/异次元通讯/$displayName",
                            "uri" to uri.toString(),
                        ),
                    )
                    return
                }
            } catch (_: Throwable) {
                insertedUri?.let { runCatching { contentResolver.delete(it, null, null) } }
            }
        }
        // Fallback for Android < 10 or OEM MediaStore restrictions: SAF "Save As"
        launchSavePicker(filename, bytes, mimeType, result)
    }

    private fun launchSavePicker(
        filename: String,
        bytes: ByteArray,
        mimeType: String,
        result: MethodChannel.Result,
    ) {
        pendingSaveResult?.success(mapOf("saved" to false, "cancelled" to true))
        pendingSaveResult = result
        pendingSaveBytes = bytes
        pendingSaveFilename = filename
        try {
            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = mimeType
                putExtra(Intent.EXTRA_TITLE, filename)
            }
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQ_SAVE_FILE)
        } catch (e: Throwable) {
            pendingSaveResult = null
            pendingSaveBytes = null
            pendingSaveFilename = null
            result.success(mapOf("saved" to false, "error" to "无法打开系统文件保存器：${e.message}"))
        }
    }

    private fun launchPickFile(result: MethodChannel.Result) {
        pendingPickResult?.success(mapOf("cancelled" to true))
        pendingPickResult = result
        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "*/*"
            }
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQ_PICK_FILE)
        } catch (e: Throwable) {
            pendingPickResult = null
            result.error("PICK_ERROR", "无法打开系统文件选择器：${e.message}", null)
        }
    }

    private fun shareContentUri(uriStr: String?, mimeType: String, subject: String): Boolean {
        if (uriStr.isNullOrBlank()) return false
        return try {
            val uri = Uri.parse(uriStr)
            val send = Intent(Intent.ACTION_SEND).apply {
                type = mimeType
                putExtra(Intent.EXTRA_STREAM, uri)
                putExtra(Intent.EXTRA_SUBJECT, subject)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            val chooser = Intent.createChooser(send, "分享存档文件")
            startActivity(chooser)
            true
        } catch (_: Throwable) {
            false
        }
    }

    private fun queryDisplayName(uri: Uri): String? {
        return runCatching {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { cursor ->
                    if (cursor.moveToFirst()) cursor.getString(0) else null
                }
        }.getOrNull()
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        when (requestCode) {
            REQ_SAVE_FILE -> {
                val res = pendingSaveResult
                val bytes = pendingSaveBytes
                val fallbackName = pendingSaveFilename ?: "backup"
                pendingSaveResult = null
                pendingSaveBytes = null
                pendingSaveFilename = null
                if (res == null) return
                val uri = data?.data
                if (resultCode != Activity.RESULT_OK || uri == null || bytes == null) {
                    res.success(mapOf("saved" to false, "cancelled" to true))
                    return
                }
                try {
                    contentResolver.openOutputStream(uri, "wt")?.use { out ->
                        out.write(bytes)
                        out.flush()
                    } ?: contentResolver.openOutputStream(uri)?.use { out ->
                        out.write(bytes)
                        out.flush()
                    } ?: error("无法写入所选路径")
                    val name = queryDisplayName(uri) ?: fallbackName
                    res.success(
                        mapOf(
                            "saved" to true,
                            "location" to name,
                            "uri" to uri.toString(),
                        ),
                    )
                } catch (e: Throwable) {
                    res.success(mapOf("saved" to false, "error" to "写入文件失败：${e.message}"))
                }
            }
            REQ_PICK_FILE -> {
                val res = pendingPickResult
                pendingPickResult = null
                if (res == null) return
                val uri = data?.data
                if (resultCode != Activity.RESULT_OK || uri == null) {
                    res.success(mapOf("cancelled" to true))
                    return
                }
                try {
                    val bytes = contentResolver.openInputStream(uri)?.use { input ->
                        val out = ByteArrayOutputStream()
                        val buf = ByteArray(16384)
                        var total = 0
                        while (true) {
                            val n = input.read(buf)
                            if (n <= 0) break
                            total += n
                            if (total > MAX_PICK_BYTES) {
                                error("文件超过 20MB，请确认选择的是存档文件")
                            }
                            out.write(buf, 0, n)
                        }
                        out.toByteArray()
                    } ?: error("无法读取所选文件")
                    val name = queryDisplayName(uri) ?: "backup"
                    res.success(mapOf("name" to name, "bytes" to bytes))
                } catch (e: Throwable) {
                    res.error("READ_ERROR", e.message ?: "读取文件失败", null)
                }
            }
        }
    }

    private fun getKeepAlivePermissionStatus(): Map<String, Any> {
        val notificationsEnabled = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.areNotificationsEnabled()
        } else {
            true
        }
        val ignoringBattery = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
            pm.isIgnoringBatteryOptimizations(packageName)
        } else {
            true
        }
        val canExactAlarm = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val am = getSystemService(Context.ALARM_SERVICE) as AlarmManager
            am.canScheduleExactAlarms()
        } else {
            true
        }
        return mapOf(
            "sdkInt" to Build.VERSION.SDK_INT,
            "manufacturer" to (Build.MANUFACTURER ?: ""),
            "notificationsEnabled" to notificationsEnabled,
            "ignoringBatteryOptimizations" to ignoringBattery,
            "canScheduleExactAlarms" to canExactAlarm,
        )
    }

    private fun openAppDetailsFallback() {
        try {
            val intent = Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.parse("package:$packageName"),
            )
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
        } catch (_: Throwable) {
        }
    }

    private fun requestIgnoreBatteryOptimizations() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
        try {
            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
            if (!pm.isIgnoringBatteryOptimizations(packageName)) {
                val intent = Intent(
                    Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                    Uri.parse("package:$packageName"),
                )
                startActivity(intent)
                return
            }
        } catch (_: Throwable) {
        }
        try {
            startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
        } catch (_: Throwable) {
            openAppDetailsFallback()
        }
    }

    private fun openNotificationSettings() {
        try {
            val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                    putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                }
            } else {
                Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.parse("package:$packageName"),
                )
            }
            startActivity(intent)
        } catch (_: Throwable) {
            openAppDetailsFallback()
        }
    }

    private fun openExactAlarmSettings() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            try {
                val intent = Intent(
                    Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
                    Uri.parse("package:$packageName"),
                )
                startActivity(intent)
                return
            } catch (_: Throwable) {
            }
        }
        openAppDetailsFallback()
    }

    private fun openManufacturerAutoStart() {
        val candidates = listOf(
            Intent().setComponent(
                ComponentName(
                    "com.miui.securitycenter",
                    "com.miui.permcenter.autostart.AutoStartManagementActivity",
                )
            ),
            Intent().setComponent(
                ComponentName(
                    "com.miui.powerkeeper",
                    "com.miui.powerkeeper.ui.HiddenAppsConfigActivity",
                )
            ).apply {
                putExtra("package_name", packageName)
                putExtra("package_label", "异次元通讯")
            },
            Intent().setComponent(
                ComponentName(
                    "com.coloros.safecenter",
                    "com.coloros.safecenter.startupapp.StartupAppListActivity",
                )
            ),
            Intent().setComponent(
                ComponentName(
                    "com.oplus.safecenter",
                    "com.oplus.safecenter.startupapp.StartupAppListActivity",
                )
            ),
            Intent().setComponent(
                ComponentName(
                    "com.oplus.battery",
                    "com.oplus.powermanager.fuelgaue.PowerUsageModelActivity",
                )
            ),
            Intent().setComponent(
                ComponentName(
                    "com.iqoo.secure",
                    "com.iqoo.secure.ui.phoneoptimize.BgStartUpManager",
                )
            ),
            Intent().setComponent(
                ComponentName(
                    "com.vivo.permissionmanager",
                    "com.vivo.permissionmanager.activity.BgStartUpManagerActivity",
                )
            ),
            Intent().setComponent(
                ComponentName(
                    "com.huawei.systemmanager",
                    "com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity",
                )
            ),
        )
        for (intent in candidates) {
            try {
                if (packageManager.resolveActivity(intent, 0) != null) {
                    intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    startActivity(intent)
                    return
                }
            } catch (_: Throwable) {
            }
        }
        openAppDetailsFallback()
    }

    private fun exitReasonName(reason: Int): String {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return "API<30($reason)"
        return when (reason) {
            ApplicationExitInfo.REASON_UNKNOWN -> "UNKNOWN"
            ApplicationExitInfo.REASON_EXIT_SELF -> "EXIT_SELF"
            ApplicationExitInfo.REASON_SIGNALED -> "SIGNALED"
            ApplicationExitInfo.REASON_LOW_MEMORY -> "LOW_MEMORY"
            ApplicationExitInfo.REASON_CRASH -> "CRASH(Java)"
            ApplicationExitInfo.REASON_CRASH_NATIVE -> "CRASH_NATIVE"
            ApplicationExitInfo.REASON_ANR -> "ANR"
            ApplicationExitInfo.REASON_INITIALIZATION_FAILURE -> "INIT_FAILURE"
            ApplicationExitInfo.REASON_PERMISSION_CHANGE -> "PERMISSION_CHANGE"
            ApplicationExitInfo.REASON_EXCESSIVE_RESOURCE_USAGE -> "EXCESSIVE_RESOURCE"
            ApplicationExitInfo.REASON_USER_REQUESTED -> "USER_REQUESTED"
            ApplicationExitInfo.REASON_USER_STOPPED -> "USER_STOPPED"
            ApplicationExitInfo.REASON_DEPENDENCY_DIED -> "DEPENDENCY_DIED"
            ApplicationExitInfo.REASON_OTHER -> "OTHER"
            else -> "CODE_$reason"
        }
    }

    private fun buildDiagReport(): String {
        val sb = StringBuilder()
        sb.appendLine("=== DEVICE ===")
        sb.appendLine("Brand/Model: ${Build.MANUFACTURER} ${Build.MODEL}")
        sb.appendLine("Android: ${Build.VERSION.RELEASE} (SDK ${Build.VERSION.SDK_INT})")
        sb.appendLine("Display: ${Build.DISPLAY}")
        sb.appendLine("Current PID: ${Process.myPid()}")
        sb.appendLine()

        sb.appendLine("=== HISTORICAL EXIT REASONS (API 30+) ===")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            try {
                val am = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
                val list = am.getHistoricalProcessExitReasons(packageName, 0, 5)
                if (list.isEmpty()) {
                    sb.appendLine("(none)")
                } else {
                    val fmt = SimpleDateFormat("MM-dd HH:mm:ss.SSS", Locale.US)
                    for ((idx, info) in list.withIndex()) {
                        sb.appendLine(
                            "#$idx time=${fmt.format(Date(info.timestamp))} pid=${info.pid} " +
                                "reason=${exitReasonName(info.reason)} status=${info.status} " +
                                "importance=${info.importance}"
                        )
                        if (!info.description.isNullOrBlank()) {
                            sb.appendLine("  desc: ${info.description}")
                        }
                        try {
                            info.traceInputStream?.use { stream ->
                                val bytes = ByteArray(3500)
                                val n = stream.read(bytes)
                                if (n > 0) {
                                    sb.appendLine("  trace(head ${n}B):")
                                    sb.appendLine(String(bytes, 0, n))
                                }
                            }
                        } catch (e: Throwable) {
                            sb.appendLine("  trace err: ${e.message}")
                        }
                    }
                }
            } catch (e: Throwable) {
                sb.appendLine("error reading exit reasons: $e")
            }
        } else {
            sb.appendLine("Unsupported on SDK ${Build.VERSION.SDK_INT}")
        }
        sb.appendLine()

        sb.appendLine("=== UNCAUGHT JAVA/KOTLIN ===")
        try {
            val f = File(filesDir, "diag_uncaught.log")
            sb.appendLine(if (f.exists()) f.readText() else "(none)")
        } catch (e: Throwable) {
            sb.appendLine("read err: $e")
        }

        sb.appendLine("=== LIFECYCLE LOG ===")
        try {
            val f = File(filesDir, "diag_lifecycle.log")
            sb.appendLine(if (f.exists()) f.readText() else "(none)")
        } catch (e: Throwable) {
            sb.appendLine("read err: $e")
        }

        return sb.toString()
    }
}
