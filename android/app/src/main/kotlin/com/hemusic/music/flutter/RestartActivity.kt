package com.hemusic.music.flutter

import android.app.Activity
import android.content.ComponentName
import android.content.Intent
import android.os.Binder
import android.os.Bundle
import android.os.Process
import android.os.RemoteException

// Runs outside the playback process so a restart also discards audio_service's
// cached Flutter engine and all native players.
class RestartActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val appPid = intent.getIntExtra(EXTRA_APP_PID, 0)
        val appProcess = intent.extras?.getBinder(EXTRA_APP_PROCESS)
        if (appPid <= 0 || appPid == Process.myPid() || appProcess == null) {
            finish()
            return
        }

        try {
            // Wait for the old process to die before requesting a new launcher.
            appProcess.linkToDeath({ runOnUiThread { relaunch() } }, 0)
            Process.killProcess(appPid)
        } catch (_: RemoteException) {
            relaunch()
        }
    }

    private fun relaunch() {
        startActivity(Intent.makeRestartActivityTask(ComponentName(this, MainActivity::class.java)))
        finish()
    }

    companion object {
        private const val EXTRA_APP_PID = "app_pid"
        private const val EXTRA_APP_PROCESS = "app_process"

        fun launch(from: Activity) {
            val extras = Bundle().apply {
                putInt(EXTRA_APP_PID, Process.myPid())
                putBinder(EXTRA_APP_PROCESS, Binder())
            }
            from.startActivity(
                Intent(from, RestartActivity::class.java).putExtras(extras)
            )
        }
    }
}
