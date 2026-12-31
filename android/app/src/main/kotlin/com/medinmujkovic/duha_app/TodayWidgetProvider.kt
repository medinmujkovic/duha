package com.medinmujkovic.duha_app

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Color
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * Widget "Danas": do pet zadataka, kvačica koja završava zadatak bez
 * otvaranja aplikacije, dodir na red otvara zadatak, dugme za brzo dodavanje
 * i dugme za postavke widgeta. Podatke upisuje aplikacija
 * (lib/services/home_widget_sync.dart), sve kao tekst.
 *
 * Kvačica prvo ide ovdje ([ACTION_TOGGLE]): red se odmah sakrije, a tek onda
 * se u pozadini pokreće Dart dio koji zadatak upiše u bazu. Tako widget
 * reaguje odmah, bez čekanja na mrežu.
 */
class TodayWidgetProvider : HomeWidgetProvider() {

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == ACTION_TOGGLE) {
            val key = intent.data?.getQueryParameter("key") ?: ""
            if (key.isNotEmpty()) {
                val prefs = HomeWidgetPlugin.getData(context)
                val pending = (prefs.getString("w_pending", "") ?: "").split(",").filter { it.isNotEmpty() }.toMutableSet()
                pending.add(key)
                prefs.edit().putString("w_pending", pending.joinToString(",")).apply()
                refreshAll(context)
                try {
                    HomeWidgetBackgroundIntent.getBroadcast(
                        context,
                        Uri.parse("duha://toggle?key=" + Uri.encode(key)),
                    ).send()
                } catch (e: Exception) {
                    // Ako pozadinski dio ne krene, red se vrati kad aplikacija osvježi widget.
                }
            }
            return
        }
        super.onReceive(context, intent)
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        for (widgetId in appWidgetIds) {
            appWidgetManager.updateAppWidget(widgetId, build(context, widgetData))
        }
    }

    private fun build(context: Context, widgetData: SharedPreferences): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_today)
        val style = Style.of(widgetData.getString("w_style", "teal") ?: "teal")
        views.setInt(R.id.widget_root, "setBackgroundResource", style.background)
        views.setInt(R.id.widget_add, "setBackgroundResource", style.addBackground)
        views.setTextColor(R.id.widget_title, style.text)
        views.setTextColor(R.id.widget_count, style.count)
        views.setTextColor(R.id.widget_empty, style.meta)
        views.setInt(R.id.widget_settings, "setColorFilter", style.text)

        views.setTextViewText(
            R.id.widget_title,
            widgetData.getString("w_title", null) ?: context.getString(R.string.widget_title),
        )
        views.setTextViewText(R.id.widget_count, widgetData.getString("w_count", "") ?: "")
        views.setOnClickPendingIntent(R.id.widget_header, launch(context, "duha://today"))
        views.setOnClickPendingIntent(R.id.widget_add, launch(context, "duha://add"))
        views.setOnClickPendingIntent(R.id.widget_settings, launch(context, "duha://widget"))

        val pending = (widgetData.getString("w_pending", "") ?: "").split(",").filter { it.isNotEmpty() }.toSet()
        val count = (widgetData.getString("w_n", "0") ?: "0").toIntOrNull() ?: 0
        var shown = 0
        for (i in 0 until ROWS) {
            val row = ROWS_IDS[i]
            val key = widgetData.getString("w_${i}_key", "") ?: ""
            if (i >= count || key.isEmpty() || pending.contains(key)) {
                views.setViewVisibility(row[0], View.GONE)
                continue
            }
            shown++
            val meta = widgetData.getString("w_${i}_meta", "") ?: ""
            val late = widgetData.getString("w_${i}_late", "0") == "1"
            views.setViewVisibility(row[0], View.VISIBLE)
            views.setInt(row[0], "setBackgroundResource", style.row)
            views.setTextViewText(row[2], widgetData.getString("w_${i}_title", "") ?: "")
            views.setTextColor(row[2], style.text)
            views.setTextViewText(row[3], meta)
            views.setViewVisibility(row[3], if (meta.isEmpty()) View.GONE else View.VISIBLE)
            views.setTextColor(row[3], if (late) style.late else style.meta)
            views.setInt(row[1], "setColorFilter", style.check)
            val encoded = Uri.encode(key)
            views.setOnClickPendingIntent(row[1], toggle(context, key, i))
            // Cijeli red otvara zadatak (ne samo naslov).
            views.setOnClickPendingIntent(row[0], launch(context, "duha://task?key=$encoded"))
        }
        views.setViewVisibility(R.id.widget_empty, if (shown == 0) View.VISIBLE else View.GONE)
        views.setTextViewText(
            R.id.widget_empty,
            widgetData.getString("w_empty", null) ?: context.getString(R.string.widget_empty),
        )
        return views
    }

    private fun toggle(context: Context, key: String, index: Int): android.app.PendingIntent {
        val intent = Intent(context, TodayWidgetProvider::class.java).apply {
            action = ACTION_TOGGLE
            data = Uri.parse("duha://toggle?key=" + Uri.encode(key))
        }
        var flags = android.app.PendingIntent.FLAG_UPDATE_CURRENT
        if (android.os.Build.VERSION.SDK_INT >= 23) flags = flags or android.app.PendingIntent.FLAG_IMMUTABLE
        return android.app.PendingIntent.getBroadcast(context, 1000 + index, intent, flags)
    }

    private fun launch(context: Context, uri: String) =
        HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse(uri))

    private fun refreshAll(context: Context) {
        val manager = AppWidgetManager.getInstance(context)
        val ids = manager.getAppWidgetIds(ComponentName(context, TodayWidgetProvider::class.java))
        val prefs = HomeWidgetPlugin.getData(context)
        for (id in ids) {
            manager.updateAppWidget(id, build(context, prefs))
        }
    }

    /** Izgled widgeta: boja teme (teal), svijetli ili tamni. */
    private class Style(
        val background: Int,
        val addBackground: Int,
        val row: Int,
        val text: Int,
        val meta: Int,
        val count: Int,
        val late: Int,
        val check: Int,
    ) {
        companion object {
            fun of(name: String): Style = when (name) {
                "light" -> Style(
                    R.drawable.widget_bg_light,
                    R.drawable.widget_add_bg_light,
                    R.drawable.widget_row_bg_light,
                    Color.parseColor("#10201E"),
                    Color.parseColor("#5B6B69"),
                    Color.parseColor("#0E7C66"),
                    Color.parseColor("#D23C3C"),
                    Color.parseColor("#0E7C66"),
                )
                "dark" -> Style(
                    R.drawable.widget_bg_dark,
                    R.drawable.widget_add_bg,
                    R.drawable.widget_row_bg,
                    Color.parseColor("#EAF2F0"),
                    Color.parseColor("#9FB3AF"),
                    Color.parseColor("#FFD27A"),
                    Color.parseColor("#FF8A80"),
                    Color.parseColor("#EAF2F0"),
                )
                else -> Style(
                    R.drawable.widget_bg,
                    R.drawable.widget_add_bg,
                    R.drawable.widget_row_bg,
                    Color.WHITE,
                    Color.parseColor("#C8E6E0"),
                    Color.parseColor("#FFD27A"),
                    Color.parseColor("#FFB4A8"),
                    Color.WHITE,
                )
            }
        }
    }

    companion object {
        const val ACTION_TOGGLE = "com.medinmujkovic.duha_app.WIDGET_TOGGLE"
        private const val ROWS = 5

        /** Za svaki red: okvir, kvačica, naslov, opis. */
        private val ROWS_IDS = arrayOf(
            intArrayOf(R.id.row_0, R.id.check_0, R.id.title_0, R.id.meta_0),
            intArrayOf(R.id.row_1, R.id.check_1, R.id.title_1, R.id.meta_1),
            intArrayOf(R.id.row_2, R.id.check_2, R.id.title_2, R.id.meta_2),
            intArrayOf(R.id.row_3, R.id.check_3, R.id.title_3, R.id.meta_3),
            intArrayOf(R.id.row_4, R.id.check_4, R.id.title_4, R.id.meta_4),
        )
    }
}
