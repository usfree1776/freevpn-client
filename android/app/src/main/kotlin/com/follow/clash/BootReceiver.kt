package com.follow.clash

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.VpnService
import android.os.Build
import android.os.SystemClock
import androidx.core.app.NotificationCompat
import com.follow.clash.common.GlobalState
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull

/**
 * Boot auto-connect, opt-in from the 我的 page. Starts through the same
 * headless path as the quick-settings tile ([ServiceState.handleStartAction]
 * with no Flutter engine), so it reuses the last routing mode and the last
 * selected node from the persisted shared state; the TCP-ping fastest-node
 * pick only runs on a manual connect in the app.
 */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val attempt = when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED -> 0
            ACTION_RETRY -> intent.getIntExtra(EXTRA_ATTEMPT, 0)
            else -> return
        }
        val app = context.applicationContext
        val preferences = app.getSharedPreferences(FLUTTER_PREFERENCES, Context.MODE_PRIVATE)
        if (!preferences.getBoolean(TOGGLE_KEY, false)) {
            return
        }
        if (preferences.getString(TOKEN_KEY, null).isNullOrEmpty()) {
            return
        }
        if (ServiceState.runState.value == RunState.STARTED) {
            cancelRetry(app)
            return
        }
        val sharedState = GlobalState.application.sharedState
        if (sharedState.setupParams == null || sharedState.vpnOptions == null ||
            VpnService.prepare(app) != null
        ) {
            notifyTapToConnect(app)
            return
        }
        val pending = goAsync()
        GlobalState.launch {
            try {
                withTimeoutOrNull(START_TIMEOUT_MILLIS) {
                    ServiceState.handleStartAction()
                }
                when {
                    ServiceState.runState.value == RunState.STARTED -> {
                        cancelRetry(app)
                        app.getSystemService(NotificationManager::class.java)
                            ?.cancel(NOTIFICATION_ID)
                    }
                    attempt < RETRY_DELAYS_MILLIS.size ->
                        scheduleRetry(app, attempt)
                    else -> notifyTapToConnect(app)
                }
            } catch (error: Exception) {
                GlobalState.log("Boot auto-connect failed: $error")
                if (attempt < RETRY_DELAYS_MILLIS.size) {
                    scheduleRetry(app, attempt)
                } else {
                    notifyTapToConnect(app)
                }
            } finally {
                pending.finish()
            }
        }
    }

    private fun scheduleRetry(context: Context, attempt: Int) {
        val alarm = context.getSystemService(AlarmManager::class.java) ?: return
        alarm.setAndAllowWhileIdle(
            AlarmManager.ELAPSED_REALTIME_WAKEUP,
            SystemClock.elapsedRealtime() + RETRY_DELAYS_MILLIS[attempt],
            retryPendingIntent(context, attempt + 1),
        )
    }

    private fun cancelRetry(context: Context) {
        context.getSystemService(AlarmManager::class.java)
            ?.cancel(retryPendingIntent(context, 0))
    }

    private fun retryPendingIntent(context: Context, attempt: Int): PendingIntent {
        val intent = Intent(context, BootReceiver::class.java).apply {
            action = ACTION_RETRY
            putExtra(EXTRA_ATTEMPT, attempt)
        }
        return PendingIntent.getBroadcast(
            context,
            RETRY_REQUEST_CODE,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun notifyTapToConnect(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_ID,
                    "开机自动连接",
                    NotificationManager.IMPORTANCE_DEFAULT,
                ),
            )
        }
        val intent = Intent(context, MainActivity::class.java).apply {
            putExtra(EXTRA_AUTO_CONNECT, true)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_CLEAR_TOP or
                Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        val pendingIntent = PendingIntent.getActivity(
            context,
            NOTIFICATION_REQUEST_CODE,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("点此连接 FreeVPN")
            .setContentText("开机自动连接未完成，点此打开应用并连接")
            .setContentIntent(pendingIntent)
            .setAutoCancel(true)
            .build()
        manager.notify(NOTIFICATION_ID, notification)
    }

    companion object {
        const val EXTRA_AUTO_CONNECT = "freevpn_auto_connect"

        private const val FLUTTER_PREFERENCES = "FlutterSharedPreferences"

        // SharedPreferences keys as Flutter writes them: "flutter." + Dart key.
        private const val TOGGLE_KEY = "flutter.freevpn_boot_auto_connect"
        private const val TOKEN_KEY = "flutter.freevpn.token"

        private const val ACTION_RETRY = "com.follow.clash.action.BOOT_AUTO_CONNECT_RETRY"
        private const val EXTRA_ATTEMPT = "attempt"
        private const val CHANNEL_ID = "freevpn_boot"
        private const val NOTIFICATION_ID = 2
        private const val NOTIFICATION_REQUEST_CODE = 2001
        private const val RETRY_REQUEST_CODE = 2002
        private const val START_TIMEOUT_MILLIS = 15_000L

        // Attempts at boot, then after 10s / 30s / 60s while the network
        // and system services settle; bounded to about two minutes.
        private val RETRY_DELAYS_MILLIS = longArrayOf(10_000, 30_000, 60_000)
    }
}
