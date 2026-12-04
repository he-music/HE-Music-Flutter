package com.hemusic.music.flutter.widget

import android.content.Context
import android.content.Intent
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.ColorFilter
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.action.actionSendBroadcast
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.currentState
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.ContentScale
import androidx.glance.layout.Row
import androidx.glance.layout.fillMaxHeight
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import com.hemusic.music.flutter.MainActivity
import com.hemusic.music.flutter.R
import es.antonborri.home_widget.HomeWidgetGlanceState
import es.antonborri.home_widget.HomeWidgetGlanceStateDefinition
import es.antonborri.home_widget.HomeWidgetLaunchIntent.HOME_WIDGET_LAUNCH_ACTION
import es.antonborri.home_widget.actionStartActivity

// Glance supplies a URI to distinguish pending intents even for a plain app launch.
// Remove that internal URI before Flutter's Android embedding treats it as a deep link.
internal fun Intent.withoutGlanceLaunchData(): Intent =
    if (action == HOME_WIDGET_LAUNCH_ACTION && data?.scheme == "glance-action") {
        Intent(this).setDataAndType(null, type)
    } else {
        this
    }

class PlaybackGlanceWidget : GlanceAppWidget() {
    override val stateDefinition = HomeWidgetGlanceStateDefinition()

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            val data = currentState<HomeWidgetGlanceState>()
            val presentation by PlaybackWidget.presentation.collectAsState()
            val track = presentation.track ?: remember(data) { WidgetSnapshotStore(data.preferences).read() }
            PlaybackCard(context, track, presentation)
        }
    }
}

@Composable
private fun PlaybackCard(context: Context, track: WidgetTrack?, presentation: WidgetPresentation) {
    val background = ColorProvider(Color(track?.backgroundColor ?: WIDGET_DEFAULT_BACKGROUND))
    Row(
        modifier = GlanceModifier.fillMaxSize()
            .background(
                ImageProvider(R.drawable.playback_widget_background),
                ContentScale.FillBounds,
                ColorFilter.tint(background),
            )
            .padding(start = 8.dp, end = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Row(
            modifier = GlanceModifier.defaultWeight().fillMaxHeight()
                .clickable(actionStartActivity<MainActivity>(context)),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Image(
                provider = track?.artwork?.let { ImageProvider(it) }
                    ?: ImageProvider(R.drawable.playback_widget_placeholder),
                contentDescription = null,
                modifier = GlanceModifier.size(48.dp).cornerRadius(8.dp),
                contentScale = ContentScale.Crop,
            )
            Column(modifier = GlanceModifier.defaultWeight().padding(start = 8.dp)) {
                Text(
                    track?.title ?: context.getString(R.string.playback_widget_empty),
                    style = TextStyle(color = ColorProvider(Color(0xFFF1F3F9)), fontSize = 14.sp, fontWeight = FontWeight.Bold),
                    maxLines = 1,
                )
                Text(
                    track?.artist.orEmpty(),
                    style = TextStyle(color = ColorProvider(Color(WIDGET_SECONDARY_TEXT)), fontSize = 12.sp),
                    maxLines = 1,
                )
            }
        }
        for (command in WidgetCommand.entries) {
            PlaybackButton(context, command, presentation)
        }
    }
}

@Composable
internal fun PlaybackButton(
    context: Context,
    command: WidgetCommand,
    presentation: WidgetPresentation,
    modifier: GlanceModifier = GlanceModifier.width(44.dp).fillMaxHeight(),
    receiver: Class<out BasePlaybackWidgetProvider<*>> = PlaybackWidgetProvider::class.java,
) {
    val (icon, label) = when (command) {
        WidgetCommand.PREVIOUS -> R.drawable.playback_widget_previous to R.string.playback_widget_previous
        WidgetCommand.PLAY_PAUSE -> if (presentation.playback.playing) {
            R.drawable.playback_widget_pause to R.string.playback_widget_pause
        } else {
            R.drawable.playback_widget_play to R.string.playback_widget_play
        }
        WidgetCommand.NEXT -> R.drawable.playback_widget_next to R.string.playback_widget_next
    }
    WidgetIconButton(context, icon, label, modifier, receiver, command.action, presentation.targetFor(command))
}

@Composable
internal fun WidgetIconButton(
    context: Context,
    icon: Int,
    label: Int,
    modifier: GlanceModifier,
    receiver: Class<out BasePlaybackWidgetProvider<*>>,
    broadcastAction: String,
    target: android.net.Uri?,
) {
    val action = if (target == null) GlanceModifier else GlanceModifier.clickable(
        actionSendBroadcast(Intent(context, receiver).setAction(broadcastAction).setData(target)),
    )
    Box(
        modifier = modifier.then(action),
        contentAlignment = Alignment.Center,
    ) {
        Image(
            provider = ImageProvider(icon),
            contentDescription = context.getString(label),
            modifier = GlanceModifier.size(24.dp),
            colorFilter = if (target == null) ColorFilter.tint(ColorProvider(Color(0x64F1F3F9))) else null,
        )
    }
}
