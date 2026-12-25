package com.yishijie.yishijie_comm

import android.app.ActivityManager
import android.app.AlarmManager
import android.app.ApplicationExitInfo
import android.app.NotificationManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.os.Process
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.PrintWriter
import java.io.StringWriter
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class MainActivity : FlutterActivity() {
    private var websiteChannel: MethodChannel? = null
    private var pendingWebsiteLink: String? = null

    private fun captureWebsiteLink(intent: Intent?) {
        val data = intent?.data ?: return
        if (intent?.action != Intent.ACTION_VIEW ||
            data.scheme != "yishijie" || data.host != "library") return
        pendingWebsiteLink = data.toString()
        websiteChannel?.invokeMethod("linkReady", null)
    }
    companion object {
        private const val DIAG_CHANNEL = "yishijie/diag"
        private const val KEEPALIVE_CHANNEL = "yishijie/keepalive"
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
        websiteChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "yishijie/website")
        websiteChannel?.setMethodCallHandler { call, result ->
            if (call.method == "takeLink") {
                val link = pendingWebsiteLink
                pendingWebsiteLink = null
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
