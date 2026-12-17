package com.simplefinancialplanner.simple_financial_planner

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.View
import android.view.ViewGroup
import android.widget.ImageView
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    companion object {
        private const val INSTALLER_CHANNEL = "com.simplefinancialplanner.app/apk_installer"
    }

    private var privacyShieldView: ImageView? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableHighestRefreshRate()
        setupPrivacyShieldOverlay()
    }

    private fun setupPrivacyShieldOverlay() {
        try {
            val shield = ImageView(this).apply {
                setBackgroundResource(R.drawable.recents_privacy_background)
                visibility = View.GONE
                elevation = 10000f
                isClickable = false
                isFocusable = false
            }
            addContentView(
                shield,
                ViewGroup.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    ViewGroup.LayoutParams.MATCH_PARENT
                )
            )
            privacyShieldView = shield
        } catch (_: Throwable) {
            // Aman diabaikan bila resource tidak termuat pada perangkat tertentu
        }
    }

    private fun showPrivacyShield() {
        privacyShieldView?.let { shield ->
            if (shield.visibility != View.VISIBLE) {
                shield.visibility = View.VISIBLE
                shield.bringToFront()
                shield.invalidate()
            }
        }
    }

    private fun hidePrivacyShield() {
        privacyShieldView?.let { shield ->
            if (shield.visibility != View.GONE) {
                shield.visibility = View.GONE
            }
        }
    }

    // Dipanggil Android 10+ (API 29+) TEPAT saat pengguna berpindah ke Recent Apps / aplikasi lain,
    // tetapi TIDAK pernah terpanggil saat mengambil screenshot (karena screenshot bukan Activity).
    override fun onTopResumedActivityChanged(isTopResumedActivity: Boolean) {
        super.onTopResumedActivityChanged(isTopResumedActivity)
        if (isTopResumedActivity) {
            hidePrivacyShield()
        } else {
            showPrivacyShield()
        }
    }

    // Dipanggil Android TEPAT saat user menekan tombol Home (sebelum onPause),
    // agar overlay hijau fimo by daysheet langsung digambar sebelum sistem mengambil thumbnail.
    override fun onUserLeaveHint() {
        showPrivacyShield()
        super.onUserLeaveHint()
    }

    override fun onPause() {
        showPrivacyShield()
        super.onPause()
    }

    override fun onResume() {
        super.onResume()
        hidePrivacyShield()
        enableHighestRefreshRate()
    }

    // Jangan tampilkan privacy shield pada onWindowFocusChanged(false) karena
    // tangkapan layar (screenshot), panel notifikasi, & dialog sistem memicu kehilangan
    // fokus sementara. Cukup pastikan overlay disembunyikan saat fokus kembali.
    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) {
            hidePrivacyShield()
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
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
