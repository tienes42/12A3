package com.tienes.lop12a3

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.app.Person
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.tienes.lop12a3/notify"
        private const val UPDATE_CHANNEL = "com.tienes.lop12a3/updater"
        private const val UPDATE_EVENTS = "com.tienes.lop12a3/updater_progress"
        private const val CHAT_CHANNEL_ID = "a3_chat"
        private const val ALERT_CHANNEL_ID = "a3_alerts"
        private const val REQ_POST_NOTIF = 1203
        private const val EXTRA_ROOM_ID = "a3_room_id"
        private const val EXTRA_PEER_ID = "a3_peer_id"
        private const val EXTRA_POST_ID = "a3_post_id"
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioExecutor = Executors.newSingleThreadExecutor()
    private val clipAudio by lazy { ClipAudio(this) }
    private var notifyChannel: MethodChannel? = null
    private var progressSink: EventChannel.EventSink? = null
    private var pendingPermResult: MethodChannel.Result? = null
    private var initialTarget: Map<String, String>? = null
    @Volatile
    private var downloading = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        clipAudio.attach(flutterEngine.dartExecutor.binaryMessenger)
        ensureChannels()
        initialTarget = extractTarget(intent)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        notifyChannel = ch
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "takeInitialTarget" -> {
                    result.success(initialTarget)
                    initialTarget = null
                }
                "hasPermission" -> result.success(hasNotificationPermission())
                "requestPermission" -> {
                    if (hasNotificationPermission() || Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
                        result.success(true)
                    } else {
                        pendingPermResult = result
                        ActivityCompat.requestPermissions(
                            this,
                            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                            REQ_POST_NOTIF,
                        )
                    }
                }
                "openBubbleSettings" -> {
                    openBubbleSettings()
                    result.success(null)
                }
                "showChat" -> {
                    val roomId = call.argument<String>("roomId") ?: "class"
                    val peerId = call.argument<String>("peerId") ?: ""
                    val title = call.argument<String>("title") ?: "12A3"
                    val sender = call.argument<String>("sender") ?: title
                    val body = call.argument<String>("body") ?: "Tin nhắn mới"
                    val bubble = call.argument<Boolean>("bubble") ?: true
                    val autoExpand = call.argument<Boolean>("autoExpand") ?: false
                    val avatar = call.argument<ByteArray>("avatar")
                    showChatNotification(roomId, peerId, title, sender, body, bubble, autoExpand, avatar)
                    result.success(null)
                }
                "showAlert" -> {
                    val id = call.argument<String>("id") ?: "alert"
                    val title = call.argument<String>("title") ?: "12A3"
                    val body = call.argument<String>("body") ?: ""
                    val postId = call.argument<String>("postId") ?: ""
                    showAlertNotification(id, title, body, postId)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, UPDATE_EVENTS)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    progressSink = events
                }

                override fun onCancel(arguments: Any?) {
                    progressSink = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, UPDATE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getDeviceInfo" -> result.success(deviceInfo())
                    "canInstall" -> result.success(canInstallPackages())
                    "openInstallSettings" -> {
                        openInstallSettings()
                        result.success(null)
                    }
                    "installCached" -> {
                        val sha = call.argument<String>("sha256").orEmpty()
                        installCachedApk(sha, result)
                    }
                    "downloadAndInstall" -> {
                        val url = call.argument<String>("url").orEmpty()
                        val sha = call.argument<String>("sha256").orEmpty()
                        downloadAndInstallApk(url, sha, result)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        clipAudio.close()
        ioExecutor.shutdownNow()
        super.onDestroy()
    }

    @Deprecated("FlutterActivity forwards results to plugins through this callback")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (!clipAudio.onPicked(requestCode, resultCode, data)) {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val target = extractTarget(intent) ?: return
        notifyChannel?.invokeMethod("openTarget", target)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_POST_NOTIF) {
            val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingPermResult?.success(granted)
            pendingPermResult = null
        }
    }

    private fun deviceInfo(): Map<String, Any> {
        val pkg = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.getPackageInfo(packageName, PackageManager.PackageInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            packageManager.getPackageInfo(packageName, 0)
        }
        val code = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            pkg.longVersionCode
        } else {
            @Suppress("DEPRECATION")
            pkg.versionCode.toLong()
        }
        return mapOf(
            "versionName" to (pkg.versionName ?: ""),
            "versionCode" to code,
            "abis" to Build.SUPPORTED_ABIS.toList(),
            "canInstall" to canInstallPackages(),
        )
    }

    private fun canInstallPackages(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return true
        return packageManager.canRequestPackageInstalls()
    }

    private fun openInstallSettings() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val intent = Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES).apply {
            data = Uri.parse("package:$packageName")
        }
        startActivity(intent)
    }

    private fun isTrustedDownloadUrl(url: String): Boolean {
        return url.startsWith("https://github.com/tienes42/12A3/releases/download/") ||
            url.startsWith("https://a3-86a26.web.app/")
    }

    private fun updateFile(): File {
        val dir = File(cacheDir, "updates")
        if (!dir.exists()) dir.mkdirs()
        return File(dir, "A3-update.apk")
    }

    private fun sha256Of(file: File): String {
        val md = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { input ->
            val buf = ByteArray(64 * 1024)
            while (true) {
                val n = input.read(buf)
                if (n <= 0) break
                md.update(buf, 0, n)
            }
        }
        return md.digest().joinToString("") { "%02x".format(it) }
    }

    private fun emitProgress(percent: Int, downloaded: Long, total: Long) {
        mainHandler.post {
            progressSink?.success(
                mapOf(
                    "percent" to percent,
                    "downloaded" to downloaded,
                    "total" to total,
                ),
            )
        }
    }

    private fun launchInstaller(file: File) {
        val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(intent)
    }

    private fun installCachedApk(expectedSha: String, result: MethodChannel.Result) {
        ioExecutor.execute {
            try {
                val target = updateFile()
                if (!target.exists() || target.length() <= 0L) {
                    mainHandler.post { result.success("missing") }
                    return@execute
                }
                if (expectedSha.isNotEmpty() && !sha256Of(target).equals(expectedSha, ignoreCase = true)) {
                    target.delete()
                    mainHandler.post { result.error("BAD_HASH", "Tệp cập nhật không khớp chữ ký kiểm tra.", null) }
                    return@execute
                }
                if (!canInstallPackages()) {
                    mainHandler.post {
                        openInstallSettings()
                        result.success("need_permission")
                    }
                    return@execute
                }
                mainHandler.post {
                    launchInstaller(target)
                    result.success("installing")
                }
            } catch (e: Exception) {
                mainHandler.post { result.error("INSTALL_ERR", e.message ?: "Không mở được trình cài đặt.", null) }
            }
        }
    }

    private fun downloadAndInstallApk(url: String, expectedSha: String, result: MethodChannel.Result) {
        if (downloading) {
            result.error("BUSY", "Đang tải bản cập nhật.", null)
            return
        }
        if (!isTrustedDownloadUrl(url) || !Regex("^[a-fA-F0-9]{64}$").matches(expectedSha)) {
            result.error("UNTRUSTED", "Nguồn bản cập nhật không hợp lệ.", null)
            return
        }
        downloading = true
        ioExecutor.execute {
            val target = updateFile()
            val temp = File(target.parentFile, "A3-update.part")
            try {
                if (target.exists() && sha256Of(target).equals(expectedSha, ignoreCase = true)) {
                    emitProgress(100, target.length(), target.length())
                    if (!canInstallPackages()) {
                        mainHandler.post {
                            openInstallSettings()
                            result.success("need_permission")
                        }
                        return@execute
                    }
                    mainHandler.post {
                        launchInstaller(target)
                        result.success("installing")
                    }
                    return@execute
                }

                var currentUrl = url
                var conn: HttpURLConnection? = null
                var redirects = 0
                while (redirects < 6) {
                    if (!currentUrl.startsWith("https://")) {
                        throw SecurityException("Chỉ chấp nhận liên kết tải HTTPS.")
                    }
                    val c = (URL(currentUrl).openConnection() as HttpURLConnection).apply {
                        instanceFollowRedirects = false
                        connectTimeout = 20_000
                        readTimeout = 30_000
                        setRequestProperty("User-Agent", "A3-Android-Updater/1.2")
                    }
                    val code = c.responseCode
                    if (code in 301..303 || code == 307 || code == 308) {
                        val loc = c.getHeaderField("Location")
                        c.disconnect()
                        if (loc.isNullOrBlank()) throw IllegalStateException("Thiếu địa chỉ chuyển hướng.")
                        currentUrl = URL(URL(currentUrl), loc).toString()
                        redirects++
                        continue
                    }
                    if (code != 200) {
                        c.disconnect()
                        throw IllegalStateException("Máy chủ trả mã HTTP $code.")
                    }
                    conn = c
                    break
                }
                val activeConn = conn ?: throw IllegalStateException("Quá nhiều lượt chuyển hướng.")
                val total = activeConn.contentLengthLong
                val md = MessageDigest.getInstance("SHA-256")
                var downloaded = 0L
                var lastPct = -1
                if (temp.exists()) temp.delete()
                try {
                    activeConn.inputStream.use { input ->
                        FileOutputStream(temp).use { out ->
                            val buf = ByteArray(64 * 1024)
                            while (true) {
                                val n = input.read(buf)
                                if (n <= 0) break
                                out.write(buf, 0, n)
                                md.update(buf, 0, n)
                                downloaded += n
                                val pct = if (total > 0L) ((downloaded * 100L) / total).toInt().coerceIn(0, 100) else -1
                                if (pct != lastPct) {
                                    lastPct = pct
                                    emitProgress(pct, downloaded, total)
                                }
                            }
                        }
                    }
                } finally {
                    activeConn.disconnect()
                }

                val actualSha = md.digest().joinToString("") { "%02x".format(it) }
                if (!actualSha.equals(expectedSha, ignoreCase = true)) {
                    temp.delete()
                    throw SecurityException("Mã kiểm tra SHA-256 không khớp. Đã hủy bản tải.")
                }
                if (target.exists()) target.delete()
                if (!temp.renameTo(target)) {
                    temp.copyTo(target, overwrite = true)
                    temp.delete()
                }
                emitProgress(100, downloaded, if (total > 0L) total else downloaded)

                if (!canInstallPackages()) {
                    mainHandler.post {
                        openInstallSettings()
                        result.success("need_permission")
                    }
                    return@execute
                }
                mainHandler.post {
                    launchInstaller(target)
                    result.success("installing")
                }
            } catch (e: Exception) {
                if (temp.exists()) temp.delete()
                mainHandler.post {
                    result.error("DOWNLOAD_ERR", e.message ?: "Không tải được bản cập nhật.", null)
                }
            } finally {
                downloading = false
            }
        }
    }

    private fun extractTarget(intent: Intent?): Map<String, String>? {
        if (intent == null) return null
        val roomId = intent.getStringExtra(EXTRA_ROOM_ID).orEmpty()
        val peerId = intent.getStringExtra(EXTRA_PEER_ID).orEmpty()
        val postId = intent.getStringExtra(EXTRA_POST_ID).orEmpty()
        if (roomId.isEmpty() && postId.isEmpty()) return null
        return mapOf("roomId" to roomId, "peerId" to peerId, "postId" to postId)
    }

    private fun hasNotificationPermission(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            return NotificationManagerCompat.from(this).areNotificationsEnabled()
        }
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.POST_NOTIFICATIONS,
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun ensureChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = getSystemService(NotificationManager::class.java) ?: return
        val chat = NotificationChannel(
            CHAT_CHANNEL_ID,
            "Tin nhắn 12A3",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Tin nhắn nhóm lớp, tin nhắn riêng và bong bóng chat"
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                setAllowBubbles(true)
            }
        }
        val alerts = NotificationChannel(
            ALERT_CHANNEL_ID,
            "Thông báo lớp 12A3",
            NotificationManager.IMPORTANCE_DEFAULT,
        ).apply {
            description = "Thông báo lớp, bình luận và cảm xúc mới"
        }
        nm.createNotificationChannel(chat)
        nm.createNotificationChannel(alerts)
    }

    private fun openBubbleSettings() {
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            Intent(Settings.ACTION_APP_NOTIFICATION_BUBBLE_SETTINGS).apply {
                putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
            }
        } else {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
            }
        }
        try {
            startActivity(intent)
        } catch (_: Exception) {
            startActivity(
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                    putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                },
            )
        }
    }

    private fun roundIcon(bytes: ByteArray?): IconCompat {
        if (bytes != null && bytes.isNotEmpty()) {
            val raw = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
            if (raw != null) {
                val side = minOf(raw.width, raw.height)
                val out = Bitmap.createBitmap(128, 128, Bitmap.Config.ARGB_8888)
                val canvas = Canvas(out)
                val paint = Paint(Paint.ANTI_ALIAS_FLAG)
                canvas.drawCircle(64f, 64f, 64f, paint)
                paint.xfermode = PorterDuffXfermode(PorterDuff.Mode.SRC_IN)
                val sx = (raw.width - side) / 2
                val sy = (raw.height - side) / 2
                canvas.drawBitmap(
                    raw,
                    android.graphics.Rect(sx, sy, sx + side, sy + side),
                    android.graphics.Rect(0, 0, 128, 128),
                    paint,
                )
                return IconCompat.createWithAdaptiveBitmap(out)
            }
        }
        return IconCompat.createWithResource(this, R.mipmap.ic_launcher)
    }

    private fun showChatNotification(
        roomId: String,
        peerId: String,
        title: String,
        sender: String,
        body: String,
        bubble: Boolean,
        autoExpand: Boolean,
        avatar: ByteArray?,
    ) {
        if (!hasNotificationPermission()) return
        ensureChannels()
        val shortcutId = "a3_room_$roomId"
        val icon = roundIcon(avatar)
        val person = Person.Builder()
            .setKey("a3_person_${if (peerId.isNotEmpty()) peerId else roomId}")
            .setName(sender)
            .setIcon(icon)
            .setImportant(true)
            .build()
        val openIntent = Intent(this, MainActivity::class.java).apply {
            action = Intent.ACTION_VIEW
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(EXTRA_ROOM_ID, roomId)
            putExtra(EXTRA_PEER_ID, peerId)
        }
        val reqCode = roomId.hashCode()
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or
            (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0)
        val pending = PendingIntent.getActivity(this, reqCode, openIntent, flags)

        val shortcut = ShortcutInfoCompat.Builder(this, shortcutId)
            .setShortLabel(title.take(24))
            .setLongLabel(title.take(40))
            .setLongLived(true)
            .setIcon(icon)
            .setPerson(person)
            .setIntent(openIntent)
            .build()
        ShortcutManagerCompat.pushDynamicShortcut(this, shortcut)

        val style = NotificationCompat.MessagingStyle(person)
            .setConversationTitle(if (roomId == "class") title else null)
            .setGroupConversation(roomId == "class")
            .addMessage(body, System.currentTimeMillis(), person)

        val builder = NotificationCompat.Builder(this, CHAT_CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setCategory(NotificationCompat.CATEGORY_MESSAGE)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setShortcutId(shortcutId)
            .setStyle(style)
            .setContentIntent(pending)
            .setAutoCancel(true)
            .addPerson(person)

        if (bubble && Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val meta = NotificationCompat.BubbleMetadata.Builder(pending, icon)
                .setDesiredHeight(580)
                .setAutoExpandBubble(autoExpand)
                .setSuppressNotification(false)
                .build()
            builder.setBubbleMetadata(meta)
        }

        NotificationManagerCompat.from(this).notify(reqCode, builder.build())
    }

    private fun showAlertNotification(id: String, title: String, body: String, postId: String) {
        if (!hasNotificationPermission()) return
        ensureChannels()
        val openIntent = Intent(this, MainActivity::class.java).apply {
            action = Intent.ACTION_VIEW
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(EXTRA_POST_ID, postId)
        }
        val reqCode = id.hashCode()
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or
            (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0)
        val pending = PendingIntent.getActivity(this, reqCode, openIntent, flags)

        val builder = NotificationCompat.Builder(this, ALERT_CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setContentIntent(pending)
            .setAutoCancel(true)

        NotificationManagerCompat.from(this).notify(reqCode, builder.build())
    }
}
