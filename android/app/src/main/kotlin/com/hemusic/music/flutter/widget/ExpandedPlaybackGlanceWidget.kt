package com.hemusic.music.flutter.widget

import android.content.Context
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
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.currentState
import androidx.glance.layout.Alignment
import androidx.glance.layout.Column
import androidx.glance.layout.ContentScale
import androidx.glance.layout.Row
import androidx.glance.layout.fillMaxHeight
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import com.hemusic.music.flutter.MainActivity
import com.hemusic.music.flutter.R
import es.antonborri.home_widget.HomeWidgetGlanceState
import es.antonborri.home_widget.HomeWidgetGlanceStateDefinition
import es.antonborri.home_widget.actionStartActivity

class ExpandedPlaybackGlanceWidget : GlanceAppWidget() {
    override val stateDefinition = HomeWidgetGlanceStateDefinition()

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            val data = currentState<HomeWidgetGlanceState>()
            val playback by PlaybackWidget.presentation.collectAsState()
            val track = playback.track ?: remember(data) { WidgetSnapshotStore(data.preferences).read() }
            ExpandedPlaybackCard(context, track, playback)
        }
    }
}

@Composable
private fun ExpandedPlaybackCard(context: Context, track: WidgetTrack?, playback: WidgetPresentation) {
    val surface = ColorProvider(Color(track?.backgroundColor ?: WIDGET_DEFAULT_BACKGROUND))
    Column(
        modifier = GlanceModifier.fillMaxSize()
            .background(ImageProvider(R.drawable.playback_widget_background), ContentScale.FillBounds, ColorFilter.tint(surface))
            .padding(start = 10.dp, top = 6.dp, end = 10.dp, bottom = 4.dp),
    ) {
        Row(
            modifier = GlanceModifier.fillMaxWidth().defaultWeight()
                .clickable(actionStartActivity<MainActivity>(context)),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Image(
                provider = track?.artwork?.let { ImageProvider(it) }
                    ?: ImageProvider(R.drawable.playback_widget_placeholder),
                contentDescription = null,
                modifier = GlanceModifier.size(56.dp).cornerRadius(8.dp),
                contentScale = ContentScale.Crop,
            )
            Column(modifier = GlanceModifier.defaultWeight().padding(start = 10.dp)) {
                Text(
                    track?.title ?: context.getString(R.string.playback_widget_empty),
                    style = TextStyle(color = ColorProvider(Color(0xFFF1F3F9)), fontSize = 16.sp, fontWeight = FontWeight.Bold),
                    maxLines = 1,
                )
                Text(
                    track?.artist.orEmpty(),
                    style = TextStyle(color = ColorProvider(Color(WIDGET_SECONDARY_TEXT)), fontSize = 13.sp),
                    maxLines = 1,
                )
            }
        }
        Row(modifier = GlanceModifier.fillMaxWidth().height(44.dp)) {
            val receiver = ExpandedPlaybackWidgetProvider::class.java
            val button = GlanceModifier.defaultWeight().fillMaxHeight()
            for (command in WidgetCommand.entries) {
                PlaybackButton(context, command, playback, button, receiver)
            }
            FavoriteButton(context, button)
            PlayModeButton(context, button)
        }
    }
}

@Composable
private fun FavoriteButton(context: Context, modifier: GlanceModifier) {
    val favorite by PlaybackWidgetControls.favoritePresentation.collectAsState()
    val liked = favorite.value?.liked == true
    WidgetIconButton(
        context = context,
        icon = if (liked) R.drawable.playback_widget_favorite_on else R.drawable.playback_widget_favorite_off,
        label = if (liked) R.string.playback_widget_unfavorite else R.string.playback_widget_favorite,
        modifier = modifier,
        receiver = ExpandedPlaybackWidgetProvider::class.java,
        broadcastAction = WIDGET_FAVORITE_ACTION,
        target = favorite.target,
    )
}

@Composable
private fun PlayModeButton(context: Context, modifier: GlanceModifier) {
    val presentation by PlaybackWidgetControls.modePresentation.collectAsState()
    val mode = presentation.value?.mode
    WidgetIconButton(
        context = context,
        icon = (mode ?: WidgetPlayMode.SEQUENCE).icon,
        label = mode?.label ?: R.string.playback_widget_mode_unavailable,
        modifier = modifier,
        receiver = ExpandedPlaybackWidgetProvider::class.java,
        broadcastAction = WIDGET_PLAY_MODE_ACTION,
        target = presentation.target,
    )
}
