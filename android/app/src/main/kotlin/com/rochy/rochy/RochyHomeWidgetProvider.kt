package com.rochy.rochy

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

class RochyHomeWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (appWidgetId in appWidgetIds) {
            updateSingleWidget(context, appWidgetManager, appWidgetId)
        }
    }

    companion object {
        const val PREFS_NAME = "rochy_home_widget_prefs"
        const val KEY_EYEBROW = "eyebrow"
        const val KEY_TITLE = "title"
        const val KEY_BODY = "body"
        const val KEY_BADGE = "badge"

        fun updateAllWidgets(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val component = ComponentName(context, RochyHomeWidgetProvider::class.java)
            val ids = manager.getAppWidgetIds(component)
            if (ids.isEmpty()) return
            for (id in ids) {
                updateSingleWidget(context, manager, id)
            }
        }

        private fun updateSingleWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int
        ) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val eyebrow = prefs.getString(KEY_EYEBROW, "Sam & Rochy") ?: "Sam & Rochy"
            val title = prefs.getString(KEY_TITLE, "Nuestro cuaderno") ?: "Nuestro cuaderno"
            val body = prefs.getString(KEY_BODY, "Toca para abrir tus recuerdos en US")
                ?: "Toca para abrir tus recuerdos en US"
            val badge = prefs.getString(KEY_BADGE, "US") ?: "US"

            val views = RemoteViews(context.packageName, R.layout.rochy_home_widget)
            views.setTextViewText(R.id.rochy_widget_eyebrow, eyebrow)
            views.setTextViewText(R.id.rochy_widget_title, title)
            views.setTextViewText(R.id.rochy_widget_body, body)
            views.setTextViewText(R.id.rochy_widget_badge, badge)

            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val pendingIntent = PendingIntent.getActivity(
                context,
                0,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.rochy_widget_root, pendingIntent)

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}
