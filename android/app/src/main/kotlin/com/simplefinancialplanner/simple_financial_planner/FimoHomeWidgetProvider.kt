package com.simplefinancialplanner.simple_financial_planner

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.widget.RemoteViews

/**
 * Penyimpanan lokal snapshot keuangan ringan untuk Android Home Screen Widgets
 * (`2×2 Saldo & Catat Cepat` dan `4×2 Ringkasan Keuangan`).
 * 100% offline & sinkron instan setiap kali data berubah di Flutter.
 */
object FimoWidgetStore {
    private const val PREFS_NAME = "fimo_home_widget_prefs"
    const val EXTRA_WIDGET_ACTION = "fimo_widget_action"

    const val ACTION_OPEN_HOME = "open_home"
    const val ACTION_ADD_INCOME = "add_income"
    const val ACTION_ADD_EXPENSE = "add_expense"
    const val ACTION_OPEN_SAVINGS = "open_savings"

    private const val KEY_TOTAL_BALANCE = "total_balance"
    private const val KEY_MONTH_INCOME = "month_income"
    private const val KEY_MONTH_EXPENSE = "month_expense"
    private const val KEY_TOTAL_SAVINGS = "total_savings"
    private const val KEY_PERIOD_LABEL = "period_label"
    private const val KEY_PERIOD_SHORT = "period_short"
    private const val KEY_HIDE_BALANCES = "hide_balances"
    private const val KEY_IS_EN = "is_en"

    data class Snapshot(
        val totalBalanceText: String,
        val monthIncomeText: String,
        val monthExpenseText: String,
        val totalSavingsText: String,
        val periodLabel: String,
        val periodShort: String,
        val hideBalances: Boolean,
        val isEn: Boolean,
    )

    fun saveAndRefreshAll(
        context: Context,
        totalBalanceText: String,
        monthIncomeText: String,
        monthExpenseText: String,
        totalSavingsText: String,
        periodLabel: String,
        periodShort: String,
        hideBalances: Boolean,
        isEn: Boolean,
    ) {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_TOTAL_BALANCE, totalBalanceText)
            .putString(KEY_MONTH_INCOME, monthIncomeText)
            .putString(KEY_MONTH_EXPENSE, monthExpenseText)
            .putString(KEY_TOTAL_SAVINGS, totalSavingsText)
            .putString(KEY_PERIOD_LABEL, periodLabel)
            .putString(KEY_PERIOD_SHORT, periodShort)
            .putBoolean(KEY_HIDE_BALANCES, hideBalances)
            .putBoolean(KEY_IS_EN, isEn)
            .apply()

        refreshAllWidgets(context)
    }

    fun load(context: Context): Snapshot {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val isEn = prefs.getBoolean(KEY_IS_EN, false)
        return Snapshot(
            totalBalanceText = prefs.getString(KEY_TOTAL_BALANCE, "Rp 0") ?: "Rp 0",
            monthIncomeText = prefs.getString(KEY_MONTH_INCOME, "+Rp 0") ?: "+Rp 0",
            monthExpenseText = prefs.getString(KEY_MONTH_EXPENSE, "-Rp 0") ?: "-Rp 0",
            totalSavingsText = prefs.getString(KEY_TOTAL_SAVINGS, "Rp 0") ?: "Rp 0",
            periodLabel = prefs.getString(KEY_PERIOD_LABEL, if (isEn) "This Month" else "Bulan Ini")
                ?: if (isEn) "This Month" else "Bulan Ini",
            periodShort = prefs.getString(KEY_PERIOD_SHORT, if (isEn) "Now" else "Bulan Ini")
                ?: if (isEn) "Now" else "Bulan Ini",
            hideBalances = prefs.getBoolean(KEY_HIDE_BALANCES, false),
            isEn = isEn,
        )
    }

    fun refreshAllWidgets(context: Context) {
        val manager = AppWidgetManager.getInstance(context)

        val compactComponent = ComponentName(context, FimoCompactWidgetProvider::class.java)
        val compactIds = manager.getAppWidgetIds(compactComponent)
        for (id in compactIds) {
            FimoCompactWidgetProvider.updateWidget(context, manager, id)
        }

        val wideComponent = ComponentName(context, FimoWideWidgetProvider::class.java)
        val wideIds = manager.getAppWidgetIds(wideComponent)
        for (id in wideIds) {
            FimoWideWidgetProvider.updateWidget(context, manager, id)
        }
    }

    fun buildActionPendingIntent(
        context: Context,
        action: String,
        requestCode: Int,
    ): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(EXTRA_WIDGET_ACTION, action)
            this.action = "com.simplefinancialplanner.app.WIDGET_ACTION.$action"
        }
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        return PendingIntent.getActivity(context, requestCode, intent, flags)
    }
}

/**
 * Widget Layar Utama 2×2: Total Saldo Dompet + 2 Tombol Catat Cepat (+ Masuk / - Keluar).
 */
class FimoCompactWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        for (widgetId in appWidgetIds) {
            updateWidget(context, appWidgetManager, widgetId)
        }
    }

    companion object {
        fun updateWidget(
            context: Context,
            manager: AppWidgetManager,
            appWidgetId: Int,
        ) {
            val data = FimoWidgetStore.load(context)
            val views = RemoteViews(context.packageName, R.layout.widget_fimo_compact)

            views.setTextViewText(R.id.widget_compact_period, data.periodShort)
            views.setTextViewText(
                R.id.widget_compact_balance_label,
                if (data.isEn) "Total Balance" else "Total Saldo",
            )
            views.setTextViewText(
                R.id.widget_compact_balance_value,
                if (data.hideBalances) "Rp •••••••" else data.totalBalanceText,
            )
            views.setTextViewText(
                R.id.widget_compact_month_hint,
                if (data.hideBalances) {
                    if (data.isEn) "Privacy mode on" else "Mode privasi aktif"
                } else {
                    if (data.isEn) "Tap to open fimo" else "Ketuk untuk buka fimo"
                },
            )
            views.setTextViewText(
                R.id.widget_compact_btn_income,
                if (data.isEn) "+ In" else "+ Masuk",
            )
            views.setTextViewText(
                R.id.widget_compact_btn_expense,
                if (data.isEn) "- Out" else "- Keluar",
            )

            views.setOnClickPendingIntent(
                R.id.widget_compact_root,
                FimoWidgetStore.buildActionPendingIntent(
                    context,
                    FimoWidgetStore.ACTION_OPEN_HOME,
                    100 + appWidgetId,
                ),
            )
            views.setOnClickPendingIntent(
                R.id.widget_compact_btn_income,
                FimoWidgetStore.buildActionPendingIntent(
                    context,
                    FimoWidgetStore.ACTION_ADD_INCOME,
                    200 + appWidgetId,
                ),
            )
            views.setOnClickPendingIntent(
                R.id.widget_compact_btn_expense,
                FimoWidgetStore.buildActionPendingIntent(
                    context,
                    FimoWidgetStore.ACTION_ADD_EXPENSE,
                    300 + appWidgetId,
                ),
            )

            manager.updateAppWidget(appWidgetId, views)
        }
    }
}

/**
 * Widget Layar Utama 4×2: Ringkasan Keuangan Lengkap (Saldo, Masuk, Keluar, Tabungan + 3 Aksi Cepat).
 */
class FimoWideWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        for (widgetId in appWidgetIds) {
            updateWidget(context, appWidgetManager, widgetId)
        }
    }

    companion object {
        fun updateWidget(
            context: Context,
            manager: AppWidgetManager,
            appWidgetId: Int,
        ) {
            val data = FimoWidgetStore.load(context)
            val views = RemoteViews(context.packageName, R.layout.widget_fimo_wide)

            views.setTextViewText(R.id.widget_wide_period, data.periodLabel)
            views.setTextViewText(
                R.id.widget_wide_balance_label,
                if (data.isEn) "Total Wallet Balance" else "Total Saldo Dompet",
            )
            views.setTextViewText(
                R.id.widget_wide_balance_value,
                if (data.hideBalances) "Rp •••••••" else data.totalBalanceText,
            )

            views.setTextViewText(
                R.id.widget_wide_income_label,
                if (data.isEn) "Income" else "Masuk",
            )
            views.setTextViewText(
                R.id.widget_wide_income_value,
                if (data.hideBalances) "Rp ••••" else data.monthIncomeText,
            )

            views.setTextViewText(
                R.id.widget_wide_expense_label,
                if (data.isEn) "Expenses" else "Keluar",
            )
            views.setTextViewText(
                R.id.widget_wide_expense_value,
                if (data.hideBalances) "Rp ••••" else data.monthExpenseText,
            )

            views.setTextViewText(
                R.id.widget_wide_saving_label,
                if (data.isEn) "Savings" else "Tabungan",
            )
            views.setTextViewText(
                R.id.widget_wide_saving_value,
                if (data.hideBalances) "Rp ••••" else data.totalSavingsText,
            )

            views.setTextViewText(
                R.id.widget_wide_btn_income,
                if (data.isEn) "+ Income" else "+ Masuk",
            )
            views.setTextViewText(
                R.id.widget_wide_btn_expense,
                if (data.isEn) "- Expense" else "- Keluar",
            )
            views.setTextViewText(
                R.id.widget_wide_btn_saving,
                if (data.isEn) "Savings" else "Tabungan",
            )

            views.setOnClickPendingIntent(
                R.id.widget_wide_root,
                FimoWidgetStore.buildActionPendingIntent(
                    context,
                    FimoWidgetStore.ACTION_OPEN_HOME,
                    400 + appWidgetId,
                ),
            )
            views.setOnClickPendingIntent(
                R.id.widget_wide_btn_income,
                FimoWidgetStore.buildActionPendingIntent(
                    context,
                    FimoWidgetStore.ACTION_ADD_INCOME,
                    500 + appWidgetId,
                ),
            )
            views.setOnClickPendingIntent(
                R.id.widget_wide_btn_expense,
                FimoWidgetStore.buildActionPendingIntent(
                    context,
                    FimoWidgetStore.ACTION_ADD_EXPENSE,
                    600 + appWidgetId,
                ),
            )
            views.setOnClickPendingIntent(
                R.id.widget_wide_btn_saving,
                FimoWidgetStore.buildActionPendingIntent(
                    context,
                    FimoWidgetStore.ACTION_OPEN_SAVINGS,
                    700 + appWidgetId,
                ),
            )

            manager.updateAppWidget(appWidgetId, views)
        }
    }
}
