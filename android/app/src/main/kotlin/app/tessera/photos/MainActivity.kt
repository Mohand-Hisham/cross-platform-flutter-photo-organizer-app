package app.tessera.photos

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createSharingChannel()
    }

    /** Pushes from functions/src/core/notify.ts are addressed to this channel id. */
    private fun createSharingChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            getString(R.string.sharing_channel_id),
            getString(R.string.sharing_channel_name),
            NotificationManager.IMPORTANCE_HIGH,
        ).apply { description = getString(R.string.sharing_channel_description) }
        getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
    }
}
