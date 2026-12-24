package com.simplefinancialplanner.simple_financial_planner

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.MediaStore
import android.provider.Settings
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsets
import android.widget.ImageView
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest

class MainActivity : FlutterActivity() {
    companion object {
        private const val INSTALLER_CHANNEL = "com.simplefinancialplanner.app/apk_installer"
        private const val STORAGE_CHANNEL = "com.simplefinancialplanner.app/local_storage"
        private const val HOME_WIDGET_CHANNEL = "com.simplefinancialplanner.app/home_widget"
        private const val PRIVACY_CHANNEL = "com.simplefinancialplanner.app/privacy_shield"
        private const val DOWNLOAD_NOTIF_CHANNEL_ID = "fimo_download_complete"
        private const val REQ_POST_NOTIFICATIONS = 9042
    }

    private var privacyShieldView: ImageView? = null
    private var homeWidgetChannel: MethodChannel? = null
    private var privacyChannel: MethodChannel? = null
    private var pendingWidgetAction: String? = null
    private var ignoreBottomEdgeTouchSequence: Boolean = false
    private var hasActiveFlutterTouch: Boolean = false
    private var lastScreenshotGestureUptimeMs: Long = 0L
    private var screenCaptureCallback: Any? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private var pendingFocusLossShield: Runnable? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        captureWidgetAction(intent)
        enableHighestRefreshRate()
        setupPrivacyShieldOverlay()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val action = captureWidgetAction(intent)
        if (!action.isNullOrBlank()) {
            homeWidgetChannel?.invokeMethod("onWidgetAction", action)
        }
    }

    private fun captureWidgetAction(intent: Intent?): String? {
        val action = intent?.getStringExtra(FimoWidgetStore.EXTRA_WIDGET_ACTION)?.trim()
        if (!action.isNullOrEmpty()) {
            pendingWidgetAction = action
            intent.removeExtra(FimoWidgetStore.EXTRA_WIDGET_ACTION)
            return action
        }
        return null
    }

    private fun setupPrivacyShieldOverlay() {
        try {
            val shield = ImageView(this).apply {
                setBackgroundResource(R.drawable.recents_privacy_background)
                // Biarkan VISIBLE dengan alpha = 0f agar layout & bitmap sudah siap di GPU
                // sejak awal -> saat pindah aplikasi, flip alpha = 1f terjadi instan (<1ms)
                // tanpa delay measure/layout dan tanpa layar putih polos setRecentsScreenshotEnabled.
                visibility = View.VISIBLE
                alpha = 0f
                elevation = 10000f
                isClickable = false
                isFocusable = false
                importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
            }
            val decor = window?.decorView as? ViewGroup
            if (decor != null) {
                decor.addView(
                    shield,
                    ViewGroup.LayoutParams(
                        ViewGroup.LayoutParams.MATCH_PARENT,
                        ViewGroup.LayoutParams.MATCH_PARENT
                    )
                )
            } else {
                addContentView(
                    shield,
                    ViewGroup.LayoutParams(
                        ViewGroup.LayoutParams.MATCH_PARENT,
                        ViewGroup.LayoutParams.MATCH_PARENT
                    )
                )
            }
            privacyShieldView = shield
        } catch (_: Throwable) {
            // Aman diabaikan bila resource tidak termuat pada perangkat tertentu
        }
    }

    private fun cancelPendingFocusLossShield() {
        pendingFocusLossShield?.let { mainHandler.removeCallbacks(it) }
        pendingFocusLossShield = null
    }

    private fun showPrivacyShield() {
        cancelPendingFocusLossShield()
        try {
            privacyChannel?.invokeMethod("setShield", true)
        } catch (_: Throwable) {}
        privacyShieldView?.let { shield ->
            if (shield.visibility != View.VISIBLE) {
                shield.visibility = View.VISIBLE
            }
            if (shield.alpha < 1f) {
                shield.bringToFront()
                shield.alpha = 1f
                shield.invalidate()
            }
        }
    }

    private fun hidePrivacyShield() {
        cancelPendingFocusLossShield()
        try {
            privacyChannel?.invokeMethod("setShield", false)
        } catch (_: Throwable) {}
        privacyShieldView?.let { shield ->
            if (shield.alpha > 0f) {
                shield.alpha = 0f
            }
        }
    }

    private fun computeBottomSystemEdgeGuardPx(): Int {
        val density = resources.displayMetrics.density
        var navBarBottom = 0
        try {
            val insets = window?.decorView?.rootWindowInsets
            if (insets != null) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    navBarBottom = insets.getInsets(WindowInsets.Type.navigationBars()).bottom
                } else {
                    @Suppress("DEPRECATION")
                    navBarBottom = insets.systemWindowInsetBottom
                }
            }
        } catch (_: Throwable) {
            // Aman fallback ke guard bibir bawah 10dp
        }
        // Jika HP memakai bilah 3 tombol navigasi penuh (>= 42dp), jaga tepat area tombol 3.
        // Jika memakai gestur layar penuh (navBarBottom kecil), cukup jaga bibir bawah 10dp
        // agar menubar yang ditarik sampai mentok bawah (4dp) tetap 100% responsif disentuh,
        // sementara swipe-up dari bibir bawah layar tetap tidak men-scroll halaman di belakangnya.
        val isThreeButtonNav = navBarBottom >= (42f * density).toInt()
        return if (isThreeButtonNav) {
            navBarBottom + (4f * density).toInt()
        } else {
            (10f * density).toInt()
        }
    }

    override fun dispatchTouchEvent(ev: MotionEvent): Boolean {
        // Deteksi gesture screenshot 3 jari (Xiaomi/OPPO/Vivo/Realme) atau telapak tangan
        // agar onWindowFocusChanged(false) dari overlay screenshot TIDAK memunculkan layar hijau.
        if (ev.pointerCount >= 3) {
            lastScreenshotGestureUptimeMs = SystemClock.uptimeMillis()
            hidePrivacyShield()
        }
        val action = ev.actionMasked
        if (action == MotionEvent.ACTION_DOWN) {
            val decorHeight = window?.decorView?.height ?: 0
            val guardPx = computeBottomSystemEdgeGuardPx()
            if (decorHeight > 0 && ev.y >= (decorHeight - guardPx)) {
                // Sentuhan dimulai tepat di zona tepi navigasi sistem (gesture swipe-up Recent Apps
                // atau tombol 3 navigasi Android) -> cegah ListView / bottom bar ikut ter-scroll.
                ignoreBottomEdgeTouchSequence = true
                hasActiveFlutterTouch = false
                return false
            }
            ignoreBottomEdgeTouchSequence = false
            hasActiveFlutterTouch = true
        } else if (ignoreBottomEdgeTouchSequence) {
            if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL) {
                ignoreBottomEdgeTouchSequence = false
            }
            return false
        } else if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL) {
            hasActiveFlutterTouch = false
        }
        return super.dispatchTouchEvent(ev)
    }

    private fun cancelActiveFlutterTouchIfNeeded() {
        if (!hasActiveFlutterTouch) return
        hasActiveFlutterTouch = false
        ignoreBottomEdgeTouchSequence = false
        try {
            val now = SystemClock.uptimeMillis()
            val cancelEvent = MotionEvent.obtain(
                now,
                now,
                MotionEvent.ACTION_CANCEL,
                0f,
                0f,
                0
            )
            super.dispatchTouchEvent(cancelEvent)
            cancelEvent.recycle()
        } catch (_: Throwable) {
            // Aman diabaikan
        }
    }

    // Dipanggil Android 10+ (API 29+) TEPAT saat pengguna berpindah ke Recent Apps / aplikasi lain,
    // tetapi TIDAK pernah terpanggil saat mengambil screenshot (karena screenshot bukan Activity).
    override fun onTopResumedActivityChanged(isTopResumedActivity: Boolean) {
        super.onTopResumedActivityChanged(isTopResumedActivity)
        if (isTopResumedActivity) {
            hidePrivacyShield()
        } else {
            cancelActiveFlutterTouchIfNeeded()
            showPrivacyShield()
        }
    }

    // Dipanggil Android TEPAT saat user menekan tombol Home / Recent Apps (sebelum onPause),
    // agar sentuhan drag dibatalkan bersih & overlay hijau fimo by daysheet langsung digambar.
    override fun onUserLeaveHint() {
        cancelActiveFlutterTouchIfNeeded()
        showPrivacyShield()
        super.onUserLeaveHint()
    }

    override fun onPause() {
        cancelActiveFlutterTouchIfNeeded()
        showPrivacyShield()
        super.onPause()
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        // Deteksi tombol screenshot fisik (Power + Volume Bawah / SysRq)
        if (event.keyCode == KeyEvent.KEYCODE_VOLUME_DOWN ||
            event.keyCode == KeyEvent.KEYCODE_SYSRQ
        ) {
            lastScreenshotGestureUptimeMs = SystemClock.uptimeMillis()
            hidePrivacyShield()
        }
        return super.dispatchKeyEvent(event)
    }

    private fun isRecentScreenshotGesture(): Boolean {
        return (SystemClock.uptimeMillis() - lastScreenshotGestureUptimeMs) < 1800L
    }

    private fun isKeyboardVisible(): Boolean {
        return try {
            val insets = window?.decorView?.rootWindowInsets ?: return false
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                insets.isVisible(WindowInsets.Type.ime())
            } else {
                val decorHeight = window?.decorView?.height ?: 0
                @Suppress("DEPRECATION")
                val bottomInset = insets.systemWindowInsetBottom
                decorHeight > 0 && bottomInset > (decorHeight * 0.15f)
            }
        } catch (_: Throwable) {
            false
        }
    }

    override fun onStart() {
        super.onStart()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            try {
                val cb = android.app.Activity.ScreenCaptureCallback {
                    lastScreenshotGestureUptimeMs = SystemClock.uptimeMillis()
                    hidePrivacyShield()
                }
                registerScreenCaptureCallback(mainExecutor, cb)
                screenCaptureCallback = cb
            } catch (_: Throwable) {}
        }
    }

    override fun onStop() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            try {
                (screenCaptureCallback as? android.app.Activity.ScreenCaptureCallback)?.let {
                    unregisterScreenCaptureCallback(it)
                }
            } catch (_: Throwable) {}
            screenCaptureCallback = null
        }
        showPrivacyShield()
        super.onStop()
    }

    override fun onResume() {
        super.onResume()
        hidePrivacyShield()
        enableHighestRefreshRate()
    }

    // Tampilkan layar privasi hijau berlogo fimo by daysheet saat kehilangan fokus
    // (mis. klik tombol panah tiga / Recent Apps / pindah aplikasi), dengan debounce 140ms
    // khusus pada onWindowFocusChanged(false) agar tangkapan layar (termasuk SS pertama!)
    // selesai menangkap layar bersih & sempat membatalkan timer lewat ScreenCaptureCallback /
    // gesture 3 jari / fokus kembali. Sementara onTopResumedActivityChanged / onUserLeaveHint /
    // onPause tetap memunculkan layar hijau secara INSTAN (0ms) saat pindah aplikasi.
    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) {
            hidePrivacyShield()
        } else if (!isRecentScreenshotGesture() && !isKeyboardVisible()) {
            cancelPendingFocusLossShield()
            val task = Runnable {
                pendingFocusLossShield = null
                if (!hasWindowFocus() &&
                    !isRecentScreenshotGesture() &&
                    !isKeyboardVisible()
                ) {
                    cancelActiveFlutterTouchIfNeeded()
                    showPrivacyShield()
                }
            }
            pendingFocusLossShield = task
            mainHandler.postDelayed(task, 140L)
        }
    }

    override fun onDestroy() {
        cancelPendingFocusLossShield()
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        privacyChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            PRIVACY_CHANNEL
        )
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            INSTALLER_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "canInstallPackages" -> {
                    val allowed = Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
                        packageManager.canRequestPackageInstalls()
                    result.success(allowed)
                }

                "openInstallPermissionSettings" -> {
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            val intent = Intent(
                                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:$packageName")
                            ).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                        }
                        result.success(true)
                    } catch (t: Throwable) {
                        result.error("OPEN_SETTINGS_FAILED", t.message, null)
                    }
                }

                "installApk" -> {
                    val rawPath = call.argument<String>("filePath")
                    if (rawPath.isNullOrBlank()) {
                        result.error("INVALID_PATH", "Path file APK kosong.", null)
                        return@setMethodCallHandler
                    }
                    try {
                        val updatesDir = File(cacheDir, "apk_updates").canonicalFile
                        val apkFile = File(rawPath).canonicalFile
                        if (!apkFile.path.startsWith(updatesDir.path + File.separator) ||
                            !apkFile.exists() ||
                            !apkFile.name.endsWith(".apk", ignoreCase = true)
                        ) {
                            result.error("INVALID_APK", "File APK update tidak ditemukan atau tidak valid.", null)
                            return@setMethodCallHandler
                        }

                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                            !packageManager.canRequestPackageInstalls()
                        ) {
                            result.success("needs_permission")
                            return@setMethodCallHandler
                        }

                        val authority = "$packageName.apkupdate.provider"
                        val contentUri = FileProvider.getUriForFile(this, authority, apkFile)
                        val installIntent = Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(contentUri, "application/vnd.android.package-archive")
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(installIntent)
                        result.success("launched")
                    } catch (t: Throwable) {
                        result.error("INSTALL_FAILED", t.message ?: "Gagal membuka installer Android.", null)
                    }
                }

                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            STORAGE_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getStableDeviceId" -> {
                    result.success(getStableHashedDeviceId())
                }

                "requestNotificationPermission" -> {
                    requestNotificationPermissionIfNeeded()
                    result.success(true)
                }

                "saveToPublicDownloads" -> {
                    val rawName = call.argument<String>("fileName")?.trim().orEmpty()
                    val mimeType = call.argument<String>("mimeType")?.trim().orEmpty()
                        .ifEmpty { "application/octet-stream" }
                    val rawSubFolder = call.argument<String>("subFolder")?.trim().orEmpty()
                        .ifEmpty { "fimo by daysheet" }
                    val bytes = call.argument<ByteArray>("bytes")
                    val showNotification = call.argument<Boolean>("showNotification") ?: true
                    val notificationTitle = call.argument<String>("notificationTitle")?.trim()
                    val replaceExisting = call.argument<Boolean>("replaceExisting") ?: false

                    if (rawName.isEmpty() || bytes == null || bytes.isEmpty()) {
                        result.error("INVALID_ARGS", "Nama file atau isi data kosong.", null)
                        return@setMethodCallHandler
                    }

                    val safeName = rawName.replace(Regex("[\\\\/:*?\"<>|]"), "_")
                    val safeSubFolder = rawSubFolder
                        .split("/", "\\")
                        .map { it.trim() }
                        .filter { it.isNotEmpty() && it != "." && it != ".." }
                        .joinToString("/")
                        .ifEmpty { "fimo by daysheet" }

                    try {
                        val saved = saveBytesToAppDownloadsFolder(
                            fileName = safeName,
                            mimeType = mimeType,
                            subFolder = safeSubFolder,
                            bytes = bytes,
                            showNotification = showNotification,
                            notificationTitle = notificationTitle,
                            replaceExisting = replaceExisting
                        )
                        result.success(saved)
                    } catch (t: Throwable) {
                        result.error(
                            "SAVE_FAILED",
                            t.message ?: "Gagal menyimpan file ke folder Download.",
                            null
                        )
                    }
                }

                else -> result.notImplemented()
            }
        }

        homeWidgetChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            HOME_WIDGET_CHANNEL
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "updateWidgetData" -> {
                        try {
                            FimoWidgetStore.saveAndRefreshAll(
                                context = applicationContext,
                                totalBalanceText = call.argument<String>("totalBalanceText") ?: "Rp 0",
                                monthIncomeText = call.argument<String>("monthIncomeText") ?: "+Rp 0",
                                monthExpenseText = call.argument<String>("monthExpenseText") ?: "-Rp 0",
                                totalSavingsText = call.argument<String>("totalSavingsText") ?: "Rp 0",
                                periodLabel = call.argument<String>("periodLabel") ?: "",
                                periodShort = call.argument<String>("periodShort") ?: "",
                                hideBalances = call.argument<Boolean>("hideBalances") ?: false,
                                isEn = call.argument<Boolean>("isEn") ?: false,
                            )
                            result.success(true)
                        } catch (t: Throwable) {
                            result.error("WIDGET_UPDATE_FAILED", t.message, null)
                        }
                    }

                    "consumePendingWidgetAction" -> {
                        val action = pendingWidgetAction
                        pendingWidgetAction = null
                        result.success(action)
                    }

                    else -> result.notImplemented()
                }
            }
        }
    }

    /**
     * Menyimpan file (Backup .sqlite, Rekening Koran .pdf / .xlsx, Kode Lisensi .txt) langsung
     * ke folder publik `Download/fimo by daysheet/...` memakai MediaStore (Android 10+, 0 izin)
     * sekaligus menampilkan notifikasi "Unduhan Selesai" di bagian atas layar HP yang bisa diketuk
     * untuk langsung membuka file tersebut.
     */
    private fun saveBytesToAppDownloadsFolder(
        fileName: String,
        mimeType: String,
        subFolder: String,
        bytes: ByteArray,
        showNotification: Boolean = true,
        notificationTitle: String? = null,
        replaceExisting: Boolean = false
    ): Map<String, Any> {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val relPath = "${Environment.DIRECTORY_DOWNLOADS}/$subFolder"
            val resolver = applicationContext.contentResolver
            if (replaceExisting) {
                try {
                    resolver.delete(
                        MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                        "${MediaStore.Downloads.DISPLAY_NAME} = ? AND (${MediaStore.Downloads.RELATIVE_PATH} = ? OR ${MediaStore.Downloads.RELATIVE_PATH} = ?)",
                        arrayOf(fileName, "$relPath/", relPath)
                    )
                } catch (_: Throwable) {
                }
            }
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, fileName)
                put(MediaStore.Downloads.MIME_TYPE, mimeType)
                put(MediaStore.Downloads.RELATIVE_PATH, relPath)
                put(MediaStore.Downloads.IS_PENDING, 1)
            }
            val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: throw IllegalStateException("MediaStore gagal membuat file tujuan.")
            try {
                resolver.openOutputStream(uri)?.use { out ->
                    out.write(bytes)
                    out.flush()
                } ?: throw IllegalStateException("Tidak dapat membuka output stream.")

                val doneValues = ContentValues().apply {
                    put(MediaStore.Downloads.IS_PENDING, 0)
                }
                resolver.update(uri, doneValues, null, null)
            } catch (e: Throwable) {
                try {
                    resolver.delete(uri, null, null)
                } catch (_: Throwable) {
                }
                throw e
            }
            val displayPath = "Download/$subFolder/$fileName"
            if (showNotification) {
                showDownloadCompleteNotification(
                    title = notificationTitle?.takeIf { it.isNotBlank() } ?: "Unduhan Selesai",
                    fileName = fileName,
                    displayPath = displayPath,
                    contentUri = uri,
                    mimeType = mimeType
                )
            }
            return mapOf(
                "displayPath" to displayPath,
                "uri" to uri.toString(),
                "savedToPublicFolder" to true
            )
        } else {
            val baseDir = getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS) ?: filesDir
            val targetDir = File(baseDir, subFolder)
            if (!targetDir.exists()) {
                targetDir.mkdirs()
            }
            val targetFile = File(targetDir, fileName)
            targetFile.writeBytes(bytes)
            val displayPath = "Android/data/$packageName/files/Download/$subFolder/$fileName"
            if (showNotification) {
                val contentUri = try {
                    FileProvider.getUriForFile(this, "$packageName.apkupdate.provider", targetFile)
                } catch (_: Throwable) {
                    null
                }
                showDownloadCompleteNotification(
                    title = notificationTitle?.takeIf { it.isNotBlank() } ?: "Unduhan Selesai",
                    fileName = fileName,
                    displayPath = displayPath,
                    contentUri = contentUri,
                    mimeType = mimeType
                )
            }
            return mapOf(
                "displayPath" to displayPath,
                "uri" to targetFile.absolutePath,
                "savedToPublicFolder" to true
            )
        }
    }

    /**
     * Menghasilkan ID perangkat anonim deterministik (format UUID v4-like 36 karakter) dari
     * SHA-256(`ANDROID_ID`) yang tetap identik di 1 HP fisik walaupun aplikasi di-uninstall
     * lalu di-install ulang atau dihapus datanya, sehingga 1 HP selalu terhitung 1 perangkat.
     */
    private fun getStableHashedDeviceId(): String? {
        return try {
            val androidId = Settings.Secure.getString(
                applicationContext.contentResolver,
                Settings.Secure.ANDROID_ID
            )?.trim().orEmpty()
            if (androidId.isEmpty() || androidId.equals("9774d56d682e549c", ignoreCase = true)) {
                return null
            }
            val digest = MessageDigest.getInstance("SHA-256")
                .digest("fimo_by_daysheet_device_v1:$androidId".toByteArray(Charsets.UTF_8))
            val hex = digest.joinToString("") { "%02x".format(it) }
            "${hex.substring(0, 8)}-${hex.substring(8, 12)}-4${hex.substring(13, 16)}-a${hex.substring(17, 20)}-${hex.substring(20, 32)}"
        } catch (_: Throwable) {
            null
        }
    }

    private fun requestNotificationPermissionIfNeeded() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        val granted = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.POST_NOTIFICATIONS
        ) == PackageManager.PERMISSION_GRANTED
        if (!granted) {
            try {
                ActivityCompat.requestPermissions(
                    this,
                    arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                    REQ_POST_NOTIFICATIONS
                )
            } catch (_: Throwable) {
            }
        }
    }

    private fun ensureDownloadNotificationChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            ?: return
        val existing = manager.getNotificationChannel(DOWNLOAD_NOTIF_CHANNEL_ID)
        if (existing != null) return
        val channel = NotificationChannel(
            DOWNLOAD_NOTIF_CHANNEL_ID,
            "Unduhan & Laporan Keuangan",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "Notifikasi saat file PDF, Excel, cadangan data, atau kode lisensi selesai diunduh."
            enableVibration(true)
        }
        manager.createNotificationChannel(channel)
    }

    private fun showDownloadCompleteNotification(
        title: String,
        fileName: String,
        displayPath: String,
        contentUri: Uri?,
        mimeType: String
    ) {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                val granted = ContextCompat.checkSelfPermission(
                    this,
                    Manifest.permission.POST_NOTIFICATIONS
                ) == PackageManager.PERMISSION_GRANTED
                if (!granted) {
                    requestNotificationPermissionIfNeeded()
                    return
                }
            }

            ensureDownloadNotificationChannel()

            val pendingIntent: PendingIntent? = if (contentUri != null) {
                val viewIntent = Intent(Intent.ACTION_VIEW).apply {
                    setDataAndType(contentUri, mimeType)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
                PendingIntent.getActivity(
                    applicationContext,
                    (System.currentTimeMillis() and 0x7fffffff).toInt(),
                    viewIntent,
                    flags
                )
            } else {
                null
            }

            val builder = NotificationCompat.Builder(applicationContext, DOWNLOAD_NOTIF_CHANNEL_ID)
                .setSmallIcon(android.R.drawable.stat_sys_download_done)
                .setContentTitle(title)
                .setContentText("$fileName • Ketuk untuk membuka")
                .setStyle(
                    NotificationCompat.BigTextStyle()
                        .bigText("$fileName tersimpan di $displayPath.\nKetuk notifikasi ini untuk langsung membuka file.")
                )
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setCategory(NotificationCompat.CATEGORY_STATUS)
                .setAutoCancel(true)

            if (pendingIntent != null) {
                builder.setContentIntent(pendingIntent)
            }

            val notifId = ((System.currentTimeMillis() / 100) and 0x7fffffff).toInt()
            NotificationManagerCompat.from(applicationContext).notify(notifId, builder.build())
        } catch (_: Throwable) {
            // Jangan gagalkan proses simpan file hanya karena notifikasi diblokir OEM/user
        }
    }

    /**
     * Membuka kunci refresh rate tertinggi layar (90Hz / 120Hz / 144Hz) pada resolusi aktif
     * agar OEM Android (Xiaomi HyperOS, Samsung, OPPO, Vivo, Realme) tidak menahan Flutter di 60Hz.
     * Tetap 100% aman di HP 60Hz standar.
     */
    private fun enableHighestRefreshRate() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
        try {
            val currentDisplay = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                display
            } else {
                @Suppress("DEPRECATION")
                windowManager.defaultDisplay
            } ?: return

            val activeMode = currentDisplay.mode ?: return
            val bestMode = currentDisplay.supportedModes
                .filter {
                    it.physicalWidth == activeMode.physicalWidth &&
                        it.physicalHeight == activeMode.physicalHeight
                }
                .maxByOrNull { it.refreshRate } ?: return

            if (bestMode.modeId != activeMode.modeId) {
                val lp = window.attributes
                lp.preferredDisplayModeId = bestMode.modeId
                window.attributes = lp
            }
        } catch (_: Throwable) {
            // Abaikan secara aman jika perangkat/OEM tidak mengizinkan perubahan mode
        }
    }
}
