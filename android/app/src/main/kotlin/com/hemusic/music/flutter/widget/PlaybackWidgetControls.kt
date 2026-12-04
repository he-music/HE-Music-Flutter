package com.hemusic.music.flutter.widget

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.media.MediaMetadata
import android.net.Uri
import android.widget.Toast
import com.hemusic.music.flutter.R
import com.ryanheise.audioservice.AudioServicePlugin
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.lang.ref.WeakReference
import java.util.UUID
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow

internal const val WIDGET_FAVORITE_ACTION = "com.hemusic.music.flutter.widget.TOGGLE_FAVORITE"
internal const val WIDGET_PLAY_MODE_ACTION = "com.hemusic.music.flutter.widget.CYCLE_PLAY_MODE"

internal data class WidgetSongFavorite(val id: String, val platform: String, val liked: Boolean, val authRevision: Int) {
    fun matches(metadata: MediaMetadata?): Boolean = metadata != null &&
        id == metadata.getString(MediaMetadata.METADATA_KEY_MEDIA_ID)?.trim() &&
        platform == metadata.getString("he_music.platform")

    fun arguments() = mapOf("id" to id, "platform" to platform, "liked" to liked, "authRevision" to authRevision)

    companion object {
        fun from(arguments: Any?): WidgetSongFavorite? {
            val values = arguments as? Map<*, *> ?: return null
            val id = (values["id"] as? String)?.takeIf { it.isNotBlank() } ?: return null
            val platform = (values["platform"] as? String)?.takeIf { it.isNotBlank() && it != "local" } ?: return null
            val liked = values["liked"] as? Boolean ?: return null
            val authRevision = values["authRevision"] as? Int ?: return null
            return WidgetSongFavorite(id, platform, liked, authRevision)
        }
    }
}

internal enum class WidgetPlayMode(val key: String, val icon: Int, val label: Int) {
    SEQUENCE("sequence", R.drawable.playback_widget_mode_sequence, R.string.playback_widget_mode_sequence),
    SHUFFLE("shuffle", R.drawable.playback_widget_mode_shuffle, R.string.playback_widget_mode_shuffle),
    SINGLE("single", R.drawable.playback_widget_mode_single, R.string.playback_widget_mode_single),
}

internal data class WidgetPlayModeState(val mode: WidgetPlayMode, val canCycle: Boolean) {
    companion object {
        fun from(arguments: Any?): WidgetPlayModeState? {
            val values = arguments as? Map<*, *> ?: return null
            val mode = WidgetPlayMode.entries.firstOrNull { it.key == values["mode"] } ?: return null
            val canCycle = values["canCycle"] as? Boolean ?: return null
            return WidgetPlayModeState(mode, canCycle)
        }
    }
}

internal data class WidgetControlPresentation<T>(
    val value: T? = null,
    val target: Uri? = null,
)

internal class WidgetLiveControl<T> {
    var latest: T? = null
    var busy = false
    private var active: Pair<Uri, T>? = null
    private val mutablePresentation = MutableStateFlow(WidgetControlPresentation<T>())
    val presentation = mutablePresentation.asStateFlow()

    fun refresh(session: Uri?, value: T?, enabled: Boolean = true): Boolean {
        val next = if (session != null && value != null) session to value else null
        val previous = presentation.value
        val target = when {
            next == null || busy || !enabled -> null
            next == active && previous.target != null -> previous.target
            else -> next.first.buildUpon().appendPath(UUID.randomUUID().toString()).build()
        }
        active = next
        val state = WidgetControlPresentation(next?.second, target)
        mutablePresentation.value = state
        return state != previous
    }

    fun valueFor(target: Uri?): T? =
        presentation.value.takeIf { !busy && target != null && target == it.target }?.value
}

/** Expanded controls are live-only and are never kept in the home_widget snapshot. */
internal object PlaybackWidgetControls {
    private const val CHANNEL = "com.hemusic/playback_widget_controls"
    private var installed = false
    private val favorite = WidgetLiveControl<WidgetSongFavorite>()
    private val playMode = WidgetLiveControl<WidgetPlayModeState>()
    private var binding: WeakReference<BinaryMessenger>? = null
    val favoritePresentation = favorite.presentation
    val modePresentation = playMode.presentation

    fun bind(context: Context, messenger: BinaryMessenger) {
        val app = context.applicationContext
        if (binding?.get() !== messenger) {
            binding = WeakReference(messenger)
            favorite.latest = null
            playMode.latest = null
            favorite.busy = false
            playMode.busy = false
            refresh(app)
        }
        val currentBinding = binding
        val channel = MethodChannel(messenger, CHANNEL)
        // Engine-scoped: the same audio engine can outlive MainActivity during playback.
        channel.setMethodCallHandler { call, result ->
            if (binding !== currentBinding) {
                result.notImplemented()
                return@setMethodCallHandler
            }
            when (call.method) {
                "controlsBridgeReady" -> {
                    syncInstallation(app, channel)
                    result.success(null)
                }
                "favoriteChanged" -> {
                    favorite.latest = if (installed) WidgetSongFavorite.from(call.arguments) else null
                    refresh(app)
                    result.success(null)
                }
                "playModeChanged" -> {
                    playMode.latest = if (installed) WidgetPlayModeState.from(call.arguments) else null
                    refresh(app)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        syncInstallation(app, channel)
    }

    fun hasExpandedWidget(context: Context): Boolean = AppWidgetManager.getInstance(context)
        .getAppWidgetIds(ComponentName(context, ExpandedPlaybackWidgetProvider::class.java)).isNotEmpty()

    fun syncInstallation(context: Context, resync: MethodChannel? = null) {
        val next = hasExpandedWidget(context)
        if (installed == next && resync == null) return
        installed = next
        if (!installed) {
            favorite.latest = null
            playMode.latest = null
        }
        (resync ?: existingChannel())?.invokeMethod("watchControls", installed)
    }

    fun refresh(context: Context) {
        val mode = playMode.latest
        val song = favorite.latest
        val session = if (mode != null || song != null) PlaybackWidget.activeSession() else null
        val favoriteChanged = favorite.refresh(
            session?.commandTarget,
            song?.takeIf { it.matches(session?.controller?.metadata) },
        )
        val modeChanged = playMode.refresh(session?.commandTarget, mode, enabled = mode?.canCycle == true)
        if (favoriteChanged || modeChanged) {
            PlaybackWidget.requestExpandedUpdate(context)
        }
    }

    fun toggleFavorite(context: Context, target: Uri?) = dispatch(
        context, target, favorite, "toggleFavorite", WidgetSongFavorite::arguments, R.string.playback_widget_favorite_failed,
    )

    fun cyclePlayMode(context: Context, target: Uri?) = dispatch(
        context, target, playMode, "cyclePlayMode", { it.mode.key }, R.string.playback_widget_mode_failed,
    )

    private fun <T> dispatch(
        context: Context,
        target: Uri?,
        control: WidgetLiveControl<T>,
        method: String,
        arguments: (T) -> Any,
        failureMessage: Int,
    ) {
        val app = context.applicationContext
        syncInstallation(app)
        refresh(app)
        val value = control.valueFor(target) ?: return
        val channel = existingChannel() ?: return
        val currentBinding = binding
        control.busy = true
        refresh(app)
        channel.invokeMethod(method, arguments(value), object : MethodChannel.Result {
            private fun complete(): Boolean {
                if (binding !== currentBinding) return false
                control.busy = false
                refresh(app)
                return true
            }

            override fun success(result: Any?) {
                complete()
            }

            override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                if (complete()) {
                    Toast.makeText(app, failureMessage, Toast.LENGTH_SHORT).show()
                }
            }

            override fun notImplemented() {
                if (binding === currentBinding) control.latest = null
                complete()
            }
        })
    }

    private fun existingChannel(): MethodChannel? = FlutterEngineCache.getInstance()
        .get(AudioServicePlugin.getFlutterEngineId())?.dartExecutor?.binaryMessenger?.let { MethodChannel(it, CHANNEL) }
}
