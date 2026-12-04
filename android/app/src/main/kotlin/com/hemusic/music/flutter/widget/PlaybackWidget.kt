package com.hemusic.music.flutter.widget

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.SharedPreferences
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.media.MediaMetadata
import android.media.session.MediaController
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.net.Uri
import android.os.Build
import android.util.Base64
import android.util.Log
import androidx.core.graphics.ColorUtils
import androidx.glance.appwidget.updateAll
import androidx.palette.graphics.Palette
import es.antonborri.home_widget.HomeWidgetPlugin
import java.io.ByteArrayOutputStream
import java.util.UUID
import kotlinx.coroutines.CoroutineExceptionHandler
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

internal enum class WidgetCommand {
    PREVIOUS,
    PLAY_PAUSE,
    NEXT;

    val action: String get() = "com.hemusic.music.flutter.widget.$name"
}

internal data class WidgetPlayback(val actions: Long = 0, val playing: Boolean = false) {
    fun actionFor(command: WidgetCommand): Long = when (command) {
        WidgetCommand.PREVIOUS -> PlaybackState.ACTION_SKIP_TO_PREVIOUS
        WidgetCommand.PLAY_PAUSE -> if (playing) PlaybackState.ACTION_PAUSE else PlaybackState.ACTION_PLAY
        WidgetCommand.NEXT -> PlaybackState.ACTION_SKIP_TO_NEXT
    }.takeIf { actions and it != 0L } ?: 0L

    companion object {
        private const val SKIP_ACTIONS = PlaybackState.ACTION_SKIP_TO_PREVIOUS or PlaybackState.ACTION_SKIP_TO_NEXT

        fun from(state: PlaybackState?, hasTrack: Boolean): WidgetPlayback {
            if (!hasTrack || state == null) return WidgetPlayback()
            val skip = state.actions and SKIP_ACTIONS
            return when (state.state) {
                PlaybackState.STATE_PLAYING -> WidgetPlayback(skip or (state.actions and PlaybackState.ACTION_PAUSE), true)
                PlaybackState.STATE_PAUSED -> WidgetPlayback(skip or (state.actions and PlaybackState.ACTION_PLAY))
                // audio_service maps loading/buffering regardless of play intent. Do not guess.
                PlaybackState.STATE_CONNECTING, PlaybackState.STATE_BUFFERING -> WidgetPlayback(skip)
                else -> WidgetPlayback()
            }
        }
    }
}

internal data class WidgetPresentation(
    val track: WidgetTrack? = null,
    val playback: WidgetPlayback = WidgetPlayback(),
    val commandTarget: Uri? = null,
) {
    fun targetFor(command: WidgetCommand): Uri? =
        commandTarget?.takeIf { playback.actionFor(command) != 0L }
}

internal class WidgetSession(val controller: MediaController) {
    // A launcher may still hold an old RemoteViews after death or session replacement.
    val commandTarget: Uri = Uri.Builder().scheme("he-music-widget").authority("session")
        .appendPath(UUID.randomUUID().toString()).build()
    var track: WidgetTrack? = null
    var observer: MediaController.Callback? = null

    fun actionFor(command: WidgetCommand, target: Uri?): Long =
        if (target == commandTarget) {
            WidgetPlayback.from(controller.playbackState, track != null).actionFor(command)
        } else {
            0L
        }
}

/** Main-thread observer only. It never connects a MediaBrowser or starts a service. */
internal object PlaybackWidget {
    private var session: WidgetSession? = null
    private val mutablePresentation = MutableStateFlow(WidgetPresentation())
    val presentation = mutablePresentation.asStateFlow()
    private val updateScope = CoroutineScope(
        SupervisorJob() + Dispatchers.Main.immediate + CoroutineExceptionHandler { _, error ->
            Log.e("PlaybackWidget", "Unable to update the Glance widget", error)
        },
    )

    fun attach(context: Context, token: MediaSession.Token) {
        if (session?.controller?.sessionToken == token) return
        val app = context.applicationContext
        val controller = MediaController(app, token)
        if (controller.packageName != app.packageName || controller.playbackState == null) return
        session?.let(::stopObserving)
        session = WidgetSession(controller)
        refresh(app)
    }

    fun refresh(context: Context, requestUpdate: Boolean = true) {
        val app = context.applicationContext
        PlaybackWidgetControls.syncInstallation(app)
        if (!hasWidgets(app)) {
            session?.let(::stopObserving)
            mutablePresentation.value = WidgetPresentation()
            PlaybackWidgetControls.refresh(app)
            return
        }
        val store = WidgetSnapshotStore(HomeWidgetPlugin.getData(app))
        val current = session
        if (current == null || current.controller.playbackState == null) {
            current?.let(::stopObserving)
            session = null
            mutablePresentation.value = WidgetPresentation()
            PlaybackWidgetControls.refresh(app)
            // A cold process may still have stale views on the launcher.
            if (requestUpdate) requestWidgetUpdate(app)
            return
        }
        if (current.observer == null) {
            val callback = object : MediaController.Callback() {
                override fun onMetadataChanged(metadata: MediaMetadata?) {
                    if (current.observer !== this || session !== current) return
                    val track = updateTrack(current, WidgetTrack.from(metadata), store, presentation.value.track)
                    publish(app, livePresentation(current, current.controller.playbackState, track))
                }

                override fun onPlaybackStateChanged(state: PlaybackState?) {
                    if (current.observer !== this || session !== current) return
                    publish(app, livePresentation(current, state, presentation.value.track))
                }

                override fun onSessionDestroyed() {
                    if (current.observer !== this || session !== current) return
                    stopObserving(current)
                    session = null
                    publish(app, WidgetPresentation(track = presentation.value.track))
                }
            }
            current.observer = callback
            current.controller.registerCallback(callback)
        }
        val track = updateTrack(current, WidgetTrack.from(current.controller.metadata), store, store.read())
        publish(app, livePresentation(current, current.controller.playbackState, track), requestUpdate)
    }

    fun dispatch(context: Context, command: WidgetCommand, target: Uri?) {
        val current = session
        val action = if (current?.observer != null) current.actionFor(command, target) else 0L
        if (current == null || action == 0L) {
            if (current == null || current.controller.playbackState == null) refresh(context)
            return
        }
        val transport = current.controller.transportControls
        when (action) {
            PlaybackState.ACTION_SKIP_TO_PREVIOUS -> transport.skipToPrevious()
            PlaybackState.ACTION_SKIP_TO_NEXT -> transport.skipToNext()
            PlaybackState.ACTION_PLAY -> transport.play()
            PlaybackState.ACTION_PAUSE -> transport.pause()
        }
    }

    private fun stopObserving(current: WidgetSession) {
        current.observer?.let(current.controller::unregisterCallback)
        current.observer = null
        current.track = null
    }

    private fun livePresentation(current: WidgetSession, state: PlaybackState?, track: WidgetTrack?) =
        WidgetPresentation(track, WidgetPlayback.from(state, current.track != null), current.commandTarget)

    private fun updateTrack(
        current: WidgetSession,
        track: WidgetTrack?,
        store: WidgetSnapshotStore,
        snapshot: WidgetTrack?,
    ): WidgetTrack? {
        current.track = track
        if (track == null || track.sameAs(snapshot)) return snapshot
        store.write(track)
        return track
    }

    fun activeSession(): WidgetSession? = session?.takeIf { current ->
        current.observer != null && current.track != null && when (current.controller.playbackState?.state) {
            PlaybackState.STATE_PLAYING, PlaybackState.STATE_PAUSED,
            PlaybackState.STATE_BUFFERING, PlaybackState.STATE_CONNECTING -> true
            else -> false
        }
    }

    private fun hasWidgets(context: Context) =
        AppWidgetManager.getInstance(context)
            .getAppWidgetIds(ComponentName(context, PlaybackWidgetProvider::class.java)).isNotEmpty() ||
            PlaybackWidgetControls.hasExpandedWidget(context)

    private fun publish(context: Context, next: WidgetPresentation, requestUpdate: Boolean = true) {
        PlaybackWidgetControls.refresh(context)
        if (next == presentation.value) return
        mutablePresentation.value = next
        // The flow recomposes an active Glance session; updateAll also wakes inactive instances.
        if (requestUpdate) requestWidgetUpdate(context)
    }

    private fun requestWidgetUpdate(context: Context) {
        updateScope.launch { PlaybackGlanceWidget().updateAll(context) }
        requestExpandedUpdate(context)
    }

    fun requestExpandedUpdate(context: Context) {
        if (PlaybackWidgetControls.hasExpandedWidget(context)) {
            updateScope.launch { ExpandedPlaybackGlanceWidget().updateAll(context) }
        }
    }
}

internal data class WidgetTrack(val title: String, val artist: String, val artwork: Bitmap?) {
    val backgroundColor: Int by lazy { artwork?.let(::coverBackgroundColor) ?: WIDGET_DEFAULT_BACKGROUND }

    fun sameAs(other: WidgetTrack?): Boolean = other != null && title == other.title && artist == other.artist &&
        (artwork === other.artwork || artwork?.sameAs(other.artwork) == true)

    companion object {
        private const val ARTWORK_MAX_SIDE = 144

        fun from(metadata: MediaMetadata?): WidgetTrack? {
            val title = metadata?.getString(MediaMetadata.METADATA_KEY_TITLE)?.takeIf { it.isNotBlank() }
                ?: return null
            val artist = metadata.getString(MediaMetadata.METADATA_KEY_ARTIST).orEmpty()
            val cover = metadata.getBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART)
                ?: metadata.getBitmap(MediaMetadata.METADATA_KEY_DISPLAY_ICON)
            val artwork = cover?.let {
                val maxSide = maxOf(it.width, it.height)
                val scaled = if (maxSide <= ARTWORK_MAX_SIDE) it else Bitmap.createScaledBitmap(
                    it,
                    (it.width * ARTWORK_MAX_SIDE / maxSide).coerceAtLeast(1),
                    (it.height * ARTWORK_MAX_SIDE / maxSide).coerceAtLeast(1),
                    true,
                )
                if (Build.VERSION.SDK_INT >= 26 && scaled.config == Bitmap.Config.HARDWARE) {
                    scaled.copy(Bitmap.Config.ARGB_8888, false)
                } else scaled
            }
            return WidgetTrack(title.take(256), artist.take(256), artwork)
        }
    }
}

internal const val WIDGET_DEFAULT_BACKGROUND = 0xFF202733.toInt()
internal const val WIDGET_SECONDARY_TEXT = 0xFFBFC7D4.toInt()

private fun coverBackgroundColor(artwork: Bitmap): Int {
    val dominant = Palette.from(artwork).maximumColorCount(8).generate().dominantSwatch?.rgb
        ?: return WIDGET_DEFAULT_BACKGROUND
    val hsl = FloatArray(3)
    ColorUtils.colorToHSL(dominant, hsl)
    hsl[1] = hsl[1].coerceAtMost(0.60f)
    hsl[2] = hsl[2].coerceIn(0.22f, 0.30f)
    var surface = ColorUtils.HSLToColor(hsl)
    // Keep the cover's hue while guaranteeing readability for the dimmer artist line.
    while (ColorUtils.calculateContrast(WIDGET_SECONDARY_TEXT, surface) < 4.5) {
        surface = ColorUtils.blendARGB(surface, Color.BLACK, 0.10f)
    }
    return surface
}

internal class WidgetSnapshotStore(private val prefs: SharedPreferences) {
    fun read(): WidgetTrack? {
        val title = prefs.getString(TITLE, null) ?: return null
        val artwork = prefs.getString(ARTWORK, null)?.let { encoded ->
            runCatching {
                val bytes = Base64.decode(encoded, Base64.NO_WRAP)
                BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
            }.getOrNull()
        }
        return WidgetTrack(title, prefs.getString(ARTIST, "").orEmpty(), artwork)
    }

    fun write(track: WidgetTrack) {
        val encoded = track.artwork?.let { bitmap ->
            val output = ByteArrayOutputStream()
            if (bitmap.compress(Bitmap.CompressFormat.PNG, 100, output)) {
                Base64.encodeToString(output.toByteArray(), Base64.NO_WRAP)
            } else null
        }
        prefs.edit().putString(TITLE, track.title).putString(ARTIST, track.artist)
            .putString(ARTWORK, encoded).apply()
    }

    companion object {
        private const val TITLE = "playback_widget.title"
        private const val ARTIST = "playback_widget.artist"
        private const val ARTWORK = "playback_widget.artwork"
    }
}
