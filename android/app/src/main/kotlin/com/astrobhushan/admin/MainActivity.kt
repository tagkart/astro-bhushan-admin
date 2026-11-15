package com.astrobhushan.admin

import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    companion object {
        const val CALL_CHANNEL = "com.astrobhushan.admin/call"
    }

    private var methodChannel: MethodChannel? = null
    private var callActionReceiver: BroadcastReceiver? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        methodChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CALL_CHANNEL
        )

        methodChannel!!.setMethodCallHandler { call, result ->
            when (call.method) {

                // Flutter → start foreground service (called from fcm_service background handler)
                "startCallService" -> {
                    val data = call.arguments as? Map<*, *>
                    val serviceIntent = CallForegroundService.startIntent(
                        this,
                        mapOf(
                            "caller_name" to (data?.get("caller_name") as? String ?: ""),
                            "user_code"   to (data?.get("user_code")   as? String ?: ""),
                            "request_id"  to (data?.get("request_id")  as? String ?: ""),
                            "channel"     to (data?.get("channel")     as? String ?: ""),
                            "kind"        to (data?.get("kind")        as? String ?: "audio")
                        )
                    )
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        startForegroundService(serviceIntent)
                    } else {
                        startService(serviceIntent)
                    }
                    result.success(null)
                }

                // Flutter → stop foreground service (call accepted/declined in app)
                "stopCallService" -> {
                    val stopIntent = Intent(this, CallForegroundService::class.java).apply {
                        action = CallForegroundService.ACTION_STOP
                    }
                    startService(stopIntent)
                    result.success(null)
                }

                // Flutter → check if USE_FULL_SCREEN_INTENT is granted (Android 14+)
                "checkFullScreenIntentPermission" -> {
                    val granted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                        nm.canUseFullScreenIntent()
                    } else {
                        true
                    }
                    result.success(granted)
                }

                // Flutter → open settings for USE_FULL_SCREEN_INTENT (Android 14+)
                "requestFullScreenIntentPermission" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                        startActivity(
                            Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT).apply {
                                data = android.net.Uri.parse("package:$packageName")
                            }
                        )
                    }
                    result.success(null)
                }

                // Flutter → read pending notification-button action (accept/decline from shade)
                "getPendingCallAction" -> {
                    val prefs = getSharedPreferences("call_prefs", Context.MODE_PRIVATE)
                    val action = prefs.getString("pending_call_action", null)
                    if (action != null) {
                        val data = mapOf(
                            "action"      to action,
                            "request_id"  to (prefs.getString("pending_request_id",  "") ?: ""),
                            "caller_name" to (prefs.getString("pending_caller_name", "") ?: ""),
                            "user_code"   to (prefs.getString("pending_user_code",   "") ?: ""),
                            "channel"     to (prefs.getString("pending_channel",     "") ?: ""),
                            "kind"        to (prefs.getString("pending_kind",        "audio") ?: "audio")
                        )
                        // Clear after reading
                        prefs.edit().remove("pending_call_action").apply()
                        result.success(data)
                    } else {
                        result.success(null)
                    }
                }

                else -> result.notImplemented()
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleIncomingCallIntent(intent)
        registerCallActionReceiver()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIncomingCallIntent(intent)
    }

    override fun onResume() {
        super.onResume()
        // Check if Accept/Decline was tapped from notification shade while app was background
        deliverPendingCallAction()
    }

    override fun onDestroy() {
        unregisterCallActionReceiver()
        super.onDestroy()
    }

    // ── Lock screen flags ─────────────────────────────────────────────────────

    private fun handleIncomingCallIntent(intent: Intent?) {
        if (intent?.getBooleanExtra("show_incoming_call", false) == true) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
                setShowWhenLocked(true)
                setTurnScreenOn(true)
            } else {
                @Suppress("DEPRECATION")
                window.addFlags(
                    WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED        or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON          or
                    WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON          or
                    WindowManager.LayoutParams.FLAG_DISMISS_KEYGUARD
                )
            }
        }
    }

    // ── BroadcastReceiver for real-time action delivery ───────────────────────

    private fun registerCallActionReceiver() {
        callActionReceiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                val action    = intent.getStringExtra("action")     ?: return
                val requestId = intent.getStringExtra("request_id") ?: ""
                val callerName= intent.getStringExtra("caller_name")?: ""
                val userCode  = intent.getStringExtra("user_code")  ?: ""
                val channel   = intent.getStringExtra("channel")    ?: ""
                val kind      = intent.getStringExtra("kind")       ?: "audio"

                // Forward to Flutter via MethodChannel
                methodChannel?.invokeMethod("onCallAction", mapOf(
                    "action"      to action,
                    "request_id"  to requestId,
                    "caller_name" to callerName,
                    "user_code"   to userCode,
                    "channel"     to channel,
                    "kind"        to kind
                ))
            }
        }
        val filter = IntentFilter("com.astrobhushan.admin.CALL_ACTION")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(callActionReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            registerReceiver(callActionReceiver, filter)
        }
    }

    private fun unregisterCallActionReceiver() {
        callActionReceiver?.let {
            try { unregisterReceiver(it) } catch (_: Exception) {}
        }
    }

    private fun deliverPendingCallAction() {
        val prefs  = getSharedPreferences("call_prefs", Context.MODE_PRIVATE)
        val action = prefs.getString("pending_call_action", null) ?: return
        val data   = mapOf(
            "action"      to action,
            "request_id"  to (prefs.getString("pending_request_id",  "") ?: ""),
            "caller_name" to (prefs.getString("pending_caller_name", "") ?: ""),
            "user_code"   to (prefs.getString("pending_user_code",   "") ?: ""),
            "channel"     to (prefs.getString("pending_channel",     "") ?: ""),
            "kind"        to (prefs.getString("pending_kind",        "audio") ?: "audio")
        )
        prefs.edit().remove("pending_call_action").apply()
        methodChannel?.invokeMethod("onCallAction", data)
    }
}
