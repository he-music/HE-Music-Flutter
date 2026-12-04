package com.hemusic.music.flutter.widget

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import androidx.glance.appwidget.GlanceAppWidget
import es.antonborri.home_widget.HomeWidgetGlanceWidgetReceiver

class PlaybackWidgetProvider : BasePlaybackWidgetProvider<PlaybackGlanceWidget>() {
    override val glanceAppWidget = PlaybackGlanceWidget()
}

class ExpandedPlaybackWidgetProvider : BasePlaybackWidgetProvider<ExpandedPlaybackGlanceWidget>() {
    override val glanceAppWidget = ExpandedPlaybackGlanceWidget()

    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            WIDGET_FAVORITE_ACTION -> PlaybackWidgetControls.toggleFavorite(context, intent.data)
            WIDGET_PLAY_MODE_ACTION -> PlaybackWidgetControls.cyclePlayMode(context, intent.data)
            else -> super.onReceive(context, intent)
        }
    }
}

abstract class BasePlaybackWidgetProvider<T : GlanceAppWidget> : HomeWidgetGlanceWidgetReceiver<T>() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        PlaybackWidget.refresh(context, requestUpdate = false)
        super.onUpdate(context, appWidgetManager, appWidgetIds)
    }

    override fun onDisabled(context: Context) {
        PlaybackWidget.refresh(context)
        super.onDisabled(context)
    }

    override fun onReceive(context: Context, intent: Intent) {
        val command = WidgetCommand.entries.firstOrNull { it.action == intent.action }
        if (command == null) {
            super.onReceive(context, intent)
        } else {
            PlaybackWidget.dispatch(context, command, intent.data)
        }
    }
}
