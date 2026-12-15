package com.simplefinancialplanner.simple_financial_planner

import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableHighestRefreshRate()
    }

    override fun onResume() {
        super.onResume()
        enableHighestRefreshRate()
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
                .maxByOrNull { it.refreshRate }
                ?: return

            if (bestMode.modeId != window.attributes.preferredDisplayModeId) {
                val params = window.attributes
                params.preferredDisplayModeId = bestMode.modeId
                window.attributes = params
            }
        } catch (_: Throwable) {
            // Aman untuk perangkat dengan implementasi DisplayManager kustom
        }
    }
}
