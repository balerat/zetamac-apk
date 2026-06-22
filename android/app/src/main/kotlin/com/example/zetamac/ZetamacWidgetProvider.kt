package com.example.zetamac

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider

/// Renders the current daily streak, written from Flutter via `home_widget`.
class ZetamacWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {
        appWidgetIds.forEach { widgetId ->
            val views = RemoteViews(context.packageName, R.layout.zetamac_widget)
            val streak = widgetData.getInt("streak", 0)
            val label = if (streak == 1) "1-day streak" else "$streak-day streak"
            views.setTextViewText(R.id.streak_text, label)
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}
