package com.hemusic.music.flutter

import com.ryanheise.audioservice.AudioServiceActivity
import android.content.Intent
import android.os.StatFs
import android.content.res.Configuration
import android.os.Bundle
import com.hemusic.music.flutter.widget.PlaybackWidget
import com.hemusic.music.flutter.widget.PlaybackWidgetControls
import com.hemusic.music.flutter.widget.withoutGlanceLaunchData
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : AudioServiceActivity() {
    private var playbackWidgetChannel: MethodChannel? = null
    private var restartChannel: MethodChannel? = null
    private var videoPip: VideoPictureInPictureHandler? = null
    private var localAudioQuery: LocalAudioQueryHandler? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        intent?.let { setIntent(it.withoutGlanceLaunchData()) }
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent.withoutGlanceLaunchData())
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        restartChannel = MethodChannel(messenger, "com.hemusic/app_restart").apply {
            setMethodCallHandler { call, result ->
                if (call.method != "restart") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                try {
                    RestartActivity.launch(this@MainActivity)
                    result.success(null)
                } catch (error: Exception) {
                    result.error("restart_failed", error.message, null)
                }
            }
        }
        PlaybackWidgetControls.bind(applicationContext, messenger)
        videoPip = VideoPictureInPictureHandler(this, messenger)
        localAudioQuery = LocalAudioQueryHandler(applicationContext, messenger)
        playbackWidgetChannel = MethodChannel(messenger, "com.hemusic/playback_widget").apply {
            setMethodCallHandler { call, result ->
                if (call.method == "audioServiceReady") {
                    attachPlaybackWidget()
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
        }
        MethodChannel(
            messenger,
            "com.hemusic/audio_cache_capacity",
            io.flutter.plugin.common.StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue()
        ).setMethodCallHandler { call, result ->
            if (call.method != "availableBytes") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val path = (call.arguments as? Map<*, *>)?.get("cachePath") as? String
            if (path.isNullOrBlank()) {
                result.error("invalid_path", "Cache directory is required", null)
                return@setMethodCallHandler
            }
            try {
                val directory = File(path).canonicalFile
                val cache = cacheDir.canonicalFile
                if (!directory.isDirectory ||
                    (directory != cache && !directory.path.startsWith(cache.path + File.separator))) {
                    result.error("invalid_path", "Not an application cache directory", null)
                } else {
                    result.success(StatFs(directory.path).availableBytes)
                }
            } catch (_: Exception) {
                result.error("capacity_unavailable", "Cache capacity is unavailable", null)
            }
        }
    }

    override fun onPictureInPictureModeChanged(active: Boolean, newConfig: Configuration) {
        super.onPictureInPictureModeChanged(active, newConfig)
        videoPip?.onModeChanged(active)
    }

    override fun onResume() {
        super.onResume()
        attachPlaybackWidget()
    }

    private fun attachPlaybackWidget() {
        // audio_service sets this controller from its explicit in-app MediaBrowser connection.
        mediaController?.sessionToken?.let { PlaybackWidget.attach(applicationContext, it) }
    }

    override fun onStop() {
        super.onStop()
        videoPip?.onStopped()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        restartChannel?.setMethodCallHandler(null)
        restartChannel = null
        playbackWidgetChannel?.setMethodCallHandler(null)
        playbackWidgetChannel = null
        localAudioQuery?.dispose()
        localAudioQuery = null
        videoPip?.dispose()
        videoPip = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
