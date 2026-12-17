package com.simplefinancialplanner.simple_financial_planner

import android.app.Dialog
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.ViewGroup
import android.view.WindowManager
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

    private var privacyDialog: Dialog? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        // Android 13+ (API 33+): Larang sistem mengambil tangkapan layar live untuk kartu Recent Apps
        // sehingga sistem otomatis menampilkan NormalTheme windowBackground (layar hijau fimo by daysheet)
        // tanpa memblokir screenshot biasa di dalam aplikasi.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            setRecentsScreenshotEnabled(false)
        }

        enableHighestRefreshRate()
        ensurePrivacyDialog()
    }

    private fun ensurePrivacyDialog(): Dialog? {
        if (isFinishing || isDestroyed) return null
        privacyDialog?.let { return it }
        return try {
            val dialog = Dialog(this, android.R.style.Theme_NoTitleBar_Fullscreen).apply {
                setCancelable(false)
                setCanceledOnTouchOutside(false)
                val shieldView = ImageView(this@MainActivity).apply {
                    setBackgroundResource(R.drawable.recents_privacy_background)
                    layoutParams = ViewGroup.LayoutParams(
                        ViewGroup.LayoutParams.MATCH_PARENT,
                        ViewGroup.LayoutParams.MATCH_PARENT
                    )
                }
                setContentView(shieldView)
                window?.apply {
                    setLayout(
                        ViewGroup.LayoutParams.MATCH_PARENT,
                        ViewGroup.LayoutParams.MATCH_PARENT
                    )
                    // Jangan pernah mencuri fokus atau sentuhan agar tidak memicu loop onWindowFocusChanged
                    addFlags(
                        WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                            WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                            WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS
                    )
                    setWindowAnimations(0)
                }
            }
            privacyDialog = dialog
            dialog
        } catch (_: Throwable) {
            null
        }
    }

    private fun showPrivacyShield() {
        try {
            val dialog = ensurePrivacyDialog() ?: return
            if (!dialog.isShowing) {
                dialog.show()
            }
        } catch (_: Throwable) {
            // Abaikan secara aman jika activity sedang dihancurkan
        }
    }

    private fun hidePrivacyShield() {
        try {
            privacyDialog?.let {
                if (it.isShowing) {
                    it.dismiss()
                }
            }
        } catch (_: Throwable) {
            // Abaikan secara aman
        }
    }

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

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) {
            hidePrivacyShield()
        } else {
            showPrivacyShield()
        }
    }

    override fun onDestroy() {
        hidePrivacyShield()
        privacyDialog = null
        super.onDestroy()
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
