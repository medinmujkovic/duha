package com.medinmujkovic.duha_app

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.graphics.Color
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * Widget "Danas": do pet zadataka za danas, kvačica koja završava zadatak bez
 * otvaranja aplikacije i dugme za brzo dodavanje. Podatke upisuje aplikacija
 * (lib/services/home_widget_sync.dart), sve kao tekst.
 */
class TodayWidgetProvider : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        for (widgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_today)
            views.setTextViewText(R.id.widget_title, widgetData.getString("w_title", null) ?: context.getString(R.string.widget_title))
            views.setTextViewText(R.id.widget_count, widgetData.getString("w_count", "") ?: "")
            views.setOnClickPendingIntent(R.id.widget_header, launch(context, "duha://today"))
            views.setOnClickPendingIntent(R.id.widget_add, launch(context, "duha://add"))

            val count = (widgetData.getString("w_n", "0") ?: "0").toIntOrNull() ?: 0
            for (i in 0 until ROWS) {
                val row = ROWS_IDS[i]
                if (i >= count) {
                    views.setViewVisibility(row[0], View.GONE)
                    continue
                }
                val key = widgetData.getString("w_${i}_key", "") ?: ""
                val meta = widgetData.getString("w_${i}_meta", "") ?: ""
                val late = widgetData.getString("w_${i}_late", "0") == "1"
                views.setViewVisibility(row[0], View.VISIBLE)
                views.setTextViewText(row[2], widgetData.getString("w_${i}_title", "") ?: "")
                views.setTextViewText(row[3], meta)
                views.setViewVisibility(row[3], if (meta.isEmpty()) View.GONE else View.VISIBLE)
                views.setTextColor(row[3], if (late) LATE_COLOR else META_COLOR)
                val encoded = Uri.encode(key)
                views.setOnClickPendingIntent(
                    row[1],
                    HomeWidgetBackgroundIntent.getBroadcast(context, Uri.parse("duha://toggle?key=$encoded")),
                )
                views.setOnClickPendingIntent(row[2], launch(context, "duha://task?key=$encoded"))
            }
            views.setViewVisibility(R.id.widget_empty, if (count == 0) View.VISIBLE else View.GONE)
            views.setTextViewText(R.id.widget_empty, widgetData.getString("w_empty", null) ?: context.getString(R.string.widget_empty))
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }

    private fun launch(context: Context, uri: String) =
        HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse(uri))

    companion object {
        private const val ROWS = 5
        private val META_COLOR = Color.parseColor("#C8E6E0")
        private val LATE_COLOR = Color.parseColor("#FFB4A8")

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
