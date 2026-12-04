package com.hemusic.music.flutter.widget

import android.app.Activity
import android.app.Instrumentation
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Color
import android.media.MediaMetadata
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.TextView
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.core.graphics.ColorUtils
import androidx.glance.appwidget.compose
import com.hemusic.music.flutter.R
import es.antonborri.home_widget.HomeWidgetGlanceState
import es.antonborri.home_widget.HomeWidgetLaunchIntent.HOME_WIDGET_LAUNCH_ACTION
import es.antonborri.home_widget.HomeWidgetPlugin
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout

class PlaybackWidgetInstrumentation : Instrumentation() {
    override fun onCreate(arguments: Bundle?) {
        super.onCreate(arguments)
        start()
    }

    override fun onStart() {
        val tests = listOf(
            ::glanceLaunchDataIsNotAFlutterRoute,
            ::coldGlanceViewsNeverEnablePlayback,
            ::expandedColdViewsDisableLiveControls,
            ::widgetSessionUsesLiveStateAndRejectsThePreviousSessionTarget,
            ::favoriteRequiresMatchingMediaIdAndPlatform,
            ::modeTargetChangesWithModeAndSession,
            ::widgetPlaybackIgnoresPositionAndUnrelatedActions,
            ::widgetColorsFollowCoverAndKeepTextReadable,
            ::widgetSnapshotUsesHomeWidgetDataAndStoresMetadataOnly,
        )
        val failures = tests.mapNotNull { test ->
            runCatching(test).exceptionOrNull()?.let { "${test.name}: ${it.stackTraceToString()}" }
        }
        val result = if (failures.isEmpty()) {
            "OK (${tests.size} tests)"
        } else {
            "FAILURES!!!\n${failures.joinToString("\n")}"
        }
        finish(if (failures.isEmpty()) Activity.RESULT_OK else Activity.RESULT_CANCELED, Bundle().apply {
            putString(REPORT_KEY_STREAMRESULT, "\n$result\n")
        })
    }

    private fun glanceLaunchDataIsNotAFlutterRoute() {
        val glanceData = Uri.parse("glance-action:/CALLBACK?appWidgetId=9713&viewId=2131230933")
        val launch = Intent(HOME_WIDGET_LAUNCH_ACTION).setData(glanceData).putExtra("source", "widget")
        val sanitized = launch.withoutGlanceLaunchData()
        check(sanitized.data == null && sanitized.action == HOME_WIDGET_LAUNCH_ACTION)
        check(sanitized.getStringExtra("source") == "widget" && launch.data == glanceData)

        val widgetDeepLink = Intent(HOME_WIDGET_LAUNCH_ACTION).setData(Uri.parse("https://example.com/song/42"))
        val otherIntent = Intent(Intent.ACTION_VIEW).setData(glanceData)
        check(widgetDeepLink.withoutGlanceLaunchData() === widgetDeepLink)
        check(otherIntent.withoutGlanceLaunchData() === otherIntent)
    }

    private fun coldGlanceViewsNeverEnablePlayback() {
        val preferences = HomeWidgetPlugin.getData(context)
        preferences.edit().clear().commit()
        try {
            val widget = PlaybackGlanceWidget()
            val state = HomeWidgetGlanceState(preferences)
            fun render() = runBlocking {
                withTimeout(10_000) { widget.compose(targetContext, size = DpSize(250.dp, 52.dp), state = state) }
            }
            val empty = render()
            WidgetSnapshotStore(preferences).write(WidgetTrack("Last title", "Last artist", null))
            val snapshot = render()
            onMain {
                val host = FrameLayout(targetContext)
                val emptyViews = empty.apply(targetContext, host).descendants()
                check(emptyViews.filterIsInstance<TextView>().any {
                    it.text.toString() == targetContext.getString(R.string.playback_widget_empty)
                })
                val views = snapshot.apply(targetContext, host).descendants()
                val texts = views.filterIsInstance<TextView>()
                val title = texts.single { it.text.toString() == "Last title" }
                check(texts.any { it.text.toString() == "Last artist" })
                check(title.hasClickInHierarchy())
                for (label in listOf(R.string.playback_widget_previous, R.string.playback_widget_play, R.string.playback_widget_next)) {
                    val button = views.first { it.contentDescription == targetContext.getString(label) }
                    check(!button.hasClickInHierarchy())
                }
            }
        } finally {
            preferences.edit().clear().commit()
        }
    }

    private fun widgetSessionUsesLiveStateAndRejectsThePreviousSessionTarget() = onMain {
        val first = MediaSession(targetContext, "first widget test session")
        val second = MediaSession(targetContext, "second widget test session")
        try {
            val original = WidgetSession(first.controller)
            val replacement = WidgetSession(second.controller)
            val track = WidgetTrack("Track", "Artist", null)
            first.setPlaybackState(state(PlaybackState.STATE_PLAYING))
            check(original.actionFor(WidgetCommand.PLAY_PAUSE, original.commandTarget) == 0L)
            original.track = track
            check(original.actionFor(WidgetCommand.PLAY_PAUSE, original.commandTarget) == PlaybackState.ACTION_PAUSE)
            check(original.actionFor(WidgetCommand.PREVIOUS, original.commandTarget) == PlaybackState.ACTION_SKIP_TO_PREVIOUS)
            check(original.actionFor(WidgetCommand.NEXT, original.commandTarget) == PlaybackState.ACTION_SKIP_TO_NEXT)

            first.setPlaybackState(state(PlaybackState.STATE_NONE))
            check(original.actionFor(WidgetCommand.PLAY_PAUSE, original.commandTarget) == 0L)
            replacement.track = track
            second.setPlaybackState(state(PlaybackState.STATE_PAUSED))
            check(replacement.actionFor(WidgetCommand.PLAY_PAUSE, original.commandTarget) == 0L)
            check(replacement.actionFor(WidgetCommand.PLAY_PAUSE, replacement.commandTarget) == PlaybackState.ACTION_PLAY)

            val live = WidgetPresentation(
                track, WidgetPlayback.from(second.controller.playbackState, true), replacement.commandTarget,
            )
            check(live.targetFor(WidgetCommand.PLAY_PAUSE) == replacement.commandTarget)
            check(live.copy(playback = WidgetPlayback()).targetFor(WidgetCommand.PLAY_PAUSE) == null)
            check(live.copy(commandTarget = null).targetFor(WidgetCommand.PLAY_PAUSE) == null)
        } finally {
            first.release()
            second.release()
        }
    }

    private fun expandedColdViewsDisableLiveControls() {
        val preferences = HomeWidgetPlugin.getData(context)
        preferences.edit().clear().commit()
        try {
            WidgetSnapshotStore(preferences).write(WidgetTrack("Last title", "Last artist", null))
            val views = runBlocking {
                withTimeout(10_000) {
                    ExpandedPlaybackGlanceWidget().compose(
                        targetContext, size = DpSize(250.dp, 110.dp), state = HomeWidgetGlanceState(preferences),
                    )
                }
            }
            onMain {
                val children = views.apply(targetContext, FrameLayout(targetContext)).descendants()
                val texts = children.filterIsInstance<TextView>()
                check(texts.single { it.text.toString() == "Last title" }.hasClickInHierarchy())
                check(texts.any { it.text.toString() == "Last artist" })
                for (label in listOf(
                    R.string.playback_widget_previous, R.string.playback_widget_play, R.string.playback_widget_next,
                    R.string.playback_widget_favorite, R.string.playback_widget_mode_unavailable,
                )) {
                    val control = children.single { it.contentDescription == targetContext.getString(label) }
                    check(!control.hasClickInHierarchy())
                }
            }
        } finally {
            preferences.edit().clear().commit()
        }
    }

    private fun favoriteRequiresMatchingMediaIdAndPlatform() {
        val favorite = WidgetSongFavorite("42", "qq", true, authRevision = 1)
        fun metadata(id: String, platform: String) = MediaMetadata.Builder()
            .putString(MediaMetadata.METADATA_KEY_MEDIA_ID, id)
            .putString("he_music.platform", platform)
            .build()
        check(favorite.matches(metadata("42", "qq")))
        check(!favorite.matches(metadata("42", "kuwo")))
        check(!favorite.matches(metadata("other", "qq")))
        check(!favorite.matches(null))
        check(WidgetSongFavorite.from(favorite.arguments()) == favorite)
        check(WidgetSongFavorite.from(favorite.arguments() + ("platform" to "local")) == null)
    }

    private fun modeTargetChangesWithModeAndSession() {
        val control = WidgetLiveControl<WidgetPlayModeState>()
        val session = Uri.parse("he-music-widget://session/first")
        val sequence = WidgetPlayModeState.from(mapOf("mode" to "sequence", "canCycle" to true))!!
        val shuffle = WidgetPlayModeState.from(mapOf("mode" to "shuffle", "canCycle" to true))!!
        check(WidgetPlayModeState.from(mapOf("mode" to "unsupported", "canCycle" to true)) == null)
        check(control.refresh(session, sequence))
        val oldTarget = checkNotNull(control.presentation.value.target)
        check(control.valueFor(oldTarget) == sequence)
        check(!control.refresh(session, sequence))
        check(control.refresh(session, shuffle))
        check(control.valueFor(oldTarget) == null)
        val currentTarget = checkNotNull(control.presentation.value.target)
        check(control.valueFor(currentTarget) == shuffle)
        control.busy = true
        check(control.refresh(session, shuffle))
        check(control.valueFor(currentTarget) == null)
        control.busy = false
        val radio = shuffle.copy(canCycle = false)
        control.refresh(session, radio, enabled = radio.canCycle)
        check(control.presentation.value == WidgetControlPresentation(radio))
        control.refresh(Uri.parse("he-music-widget://session/second"), shuffle)
        check(control.valueFor(currentTarget) == null)
        control.refresh(null, shuffle)
        check(control.presentation.value == WidgetControlPresentation<WidgetPlayModeState>())
    }

    private fun onMain(test: () -> Unit) {
        var result: Result<Unit>? = null
        runOnMainSync { result = runCatching(test) }
        checkNotNull(result).getOrThrow()
    }

    private fun View.descendants(): List<View> = buildList {
        add(this@descendants)
        if (this@descendants is ViewGroup) {
            for (i in 0 until childCount) addAll(getChildAt(i).descendants())
        }
    }

    private fun View.hasClickInHierarchy(): Boolean =
        generateSequence(this) { it.parent as? View }.any { it.hasOnClickListeners() }

    private fun widgetPlaybackIgnoresPositionAndUnrelatedActions() {
        val original = WidgetPlayback.from(state(PlaybackState.STATE_PLAYING), true)
        val progressed = WidgetPlayback.from(state(PlaybackState.STATE_PLAYING, 20_000, PlaybackState.ACTION_SEEK_TO), true)
        check(original == progressed)
        check(WidgetPlayback.from(null, true) == WidgetPlayback())
        check(WidgetPlayback.from(state(PlaybackState.STATE_PLAYING), false) == WidgetPlayback())
        check(WidgetPlayback.from(state(PlaybackState.STATE_BUFFERING), true).actionFor(WidgetCommand.PLAY_PAUSE) == 0L)
    }

    private fun widgetColorsFollowCoverAndKeepTextReadable() {
        check(WidgetTrack("No cover", "Artist", null).backgroundColor == WIDGET_DEFAULT_BACKGROUND)
        val blue = WidgetTrack("Blue", "Artist", cover(Color.rgb(56, 111, 212))).backgroundColor
        val yellow = WidgetTrack("Yellow", "Artist", cover(Color.rgb(255, 218, 62))).backgroundColor
        check(Color.blue(blue) > Color.red(blue))
        check(Color.red(yellow) > Color.blue(yellow) && Color.green(yellow) > Color.blue(yellow))
        for (surface in listOf(blue, yellow, WIDGET_DEFAULT_BACKGROUND)) {
            check(ColorUtils.calculateContrast(WIDGET_SECONDARY_TEXT, surface) >= 4.5)
        }
    }

    private fun cover(color: Int, width: Int = 24, height: Int = 24): Bitmap =
        Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888).apply { eraseColor(color) }

    private fun widgetSnapshotUsesHomeWidgetDataAndStoresMetadataOnly() {
        // Use the instrumentation package's store, not the installed app's snapshot.
        val preferences = HomeWidgetPlugin.getData(context)
        preferences.edit().clear().commit()
        try {
            val store = WidgetSnapshotStore(preferences)
            check(store.read() == null)
            val input = MediaMetadata.Builder()
                .putString(MediaMetadata.METADATA_KEY_TITLE, "Track")
                .putString(MediaMetadata.METADATA_KEY_ARTIST, "Artist")
                .putBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART, cover(Color.rgb(56, 111, 212), 480, 240))
                .build()
            val track = checkNotNull(WidgetTrack.from(input))
            store.write(track)
            val sharedData = HomeWidgetPlugin.getData(context)
            val saved = checkNotNull(WidgetSnapshotStore(sharedData).read())
            check(saved.sameAs(track) && saved.backgroundColor == track.backgroundColor)
            check(track.artwork?.width == 144 && track.artwork.height == 72)
            check(sharedData.all.keys == setOf(
                "playback_widget.title", "playback_widget.artist", "playback_widget.artwork",
            ))
            store.write(WidgetTrack("Another track", "", null))
            check(store.read()?.artwork == null)
        } finally {
            preferences.edit().clear().commit()
        }
    }

    private fun state(value: Int, position: Long = 0, extraActions: Long = 0): PlaybackState =
        PlaybackState.Builder().setState(value, position, 1f).setActions(
            PlaybackState.ACTION_PLAY or PlaybackState.ACTION_PAUSE or PlaybackState.ACTION_SKIP_TO_PREVIOUS or
                PlaybackState.ACTION_SKIP_TO_NEXT or extraActions,
        ).build()
}
