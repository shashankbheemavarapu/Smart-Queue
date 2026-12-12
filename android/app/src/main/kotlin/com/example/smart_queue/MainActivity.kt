package com.example.smart_queue

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL_NAME = "com.example.smart_queue/notifications"
        private const val NOTIFICATION_CHANNEL_ID = "smartqueue_high_importance"
        private const val NOTIFICATION_CHANNEL_NAME = "SmartQueue Queue & Booking Alerts"
        private const val EXTRA_KIND = "smartqueue_kind"
        private const val EXTRA_PLACE_ID = "smartqueue_place_id"
        private const val EXTRA_TOKEN_ID = "smartqueue_token_id"
    }

    private var methodChannel: MethodChannel? = null
    private var initialTapPayload: Map<String, String>? = null
    private var nextNotificationId = 1001

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createNotificationChannel()
        initialTapPayload = extractTapPayload(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        createNotificationChannel()

        methodChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL_NAME
        ).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "ensureChannel" -> {
                        createNotificationChannel()
                        val enabled = NotificationManagerCompat.from(this@MainActivity)
                            .areNotificationsEnabled()
                        result.success(
                            mapOf(
                                "channelId" to NOTIFICATION_CHANNEL_ID,
                                "notificationsEnabled" to enabled
                            )
                        )
                    }
                    "consumeInitialTap" -> {
                        val payload = initialTapPayload
                        initialTapPayload = null
                        result.success(payload)
                    }
                    "showLocalNotification" -> {
                        val title = call.argument<String>("title") ?: "SmartQueue Update"
                        val body = call.argument<String>("body") ?: ""
                        val kind = call.argument<String>("kind") ?: "local"
                        val placeId = call.argument<String>("placeId") ?: ""
                        val tokenId = call.argument<String>("tokenId") ?: ""
                        showSystemNotification(title, body, kind, placeId, tokenId)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val payload = extractTapPayload(intent)
        if (payload != null) {
            if (methodChannel != null) {
                methodChannel?.invokeMethod("onLocalNotificationTap", payload)
            } else {
                initialTapPayload = payload
            }
        }
    }

    private fun extractTapPayload(intent: Intent?): Map<String, String>? {
        if (intent == null) return null
        val kind = intent.getStringExtra(EXTRA_KIND) ?: return null
        val placeId = intent.getStringExtra(EXTRA_PLACE_ID) ?: ""
        val tokenId = intent.getStringExtra(EXTRA_TOKEN_ID) ?: ""
        return mapOf(
            "kind" to kind,
            "placeId" to placeId,
            "tokenId" to tokenId
        )
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                NOTIFICATION_CHANNEL_ID,
                NOTIFICATION_CHANNEL_NAME,
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "High-priority alerts when your queue turn approaches, a token is called, or a booking updates."
                enableVibration(true)
                enableLights(true)
            }
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.createNotificationChannel(channel)
        }
    }

    private fun showSystemNotification(
        title: String,
        body: String,
        kind: String,
        placeId: String,
        tokenId: String
    ) {
        createNotificationChannel()
        val tapIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(EXTRA_KIND, kind)
            putExtra(EXTRA_PLACE_ID, placeId)
            putExtra(EXTRA_TOKEN_ID, tokenId)
        }
        val pendingFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val pendingIntent = PendingIntent.getActivity(
            this,
            nextNotificationId,
            tapIntent,
            pendingFlags
        )

        val notification = NotificationCompat.Builder(this, NOTIFICATION_CHANNEL_ID)
            .setSmallIcon(applicationInfo.icon)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setDefaults(NotificationCompat.DEFAULT_ALL)
            .setAutoCancel(true)
            .setContentIntent(pendingIntent)
            .build()

        if (NotificationManagerCompat.from(this).areNotificationsEnabled()) {
            NotificationManagerCompat.from(this).notify(nextNotificationId++, notification)
        }
    }
}
