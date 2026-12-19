package `in`.fnlsg.card

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import androidx.core.app.NotificationManagerCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL = "in.fnlsg.card/notification_listener"

    /** Set when opened from the "Bill found" notification; read once by Dart. */
    private var pendingLaunchAction: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        captureLaunchAction(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureLaunchAction(intent)
    }

    private fun captureLaunchAction(intent: Intent?) {
        val action = intent?.getStringExtra(CardNotificationListener.EXTRA_LAUNCH_ACTION) ?: return
        pendingLaunchAction = action
        intent.removeExtra(CardNotificationListener.EXTRA_LAUNCH_ACTION)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "isPermissionGranted" -> {
                    val enabledListeners = NotificationManagerCompat.getEnabledListenerPackages(this)
                    val isGranted = enabledListeners.contains(packageName)
                    result.success(isGranted)
                }
                "requestPermission" -> {
                    try {
                        val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("ERROR", e.message, null)
                    }
                }
                "peekBufferedNotifications" -> {
                    CardNotificationListener.requestReconnect(this)
                    result.success(CardNotificationListener.peekBuffer(this))
                }
                "ackBufferedNotifications" -> {
                    val ids = call.argument<List<String>>("ids") ?: emptyList()
                    CardNotificationListener.ackBuffer(this, ids.toSet())
                    result.success(true)
                }
                "clearBufferedNotifications" -> {
                    CardNotificationListener.clearBuffer(this)
                    CardNotificationListener.cancelBillFoundNotification(this)
                    pendingLaunchAction = null
                    result.success(true)
                }
                "consumeLaunchAction" -> {
                    val action = pendingLaunchAction
                    pendingLaunchAction = null
                    result.success(action)
                }
                "cancelBillNotification" -> {
                    CardNotificationListener.cancelBillFoundNotification(this)
                    result.success(true)
                }
                "isBatteryOptimizationIgnored" -> {
                    val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
                    val isIgnoring = pm?.isIgnoringBatteryOptimizations(packageName) ?: false
                    result.success(isIgnoring)
                }
                "requestIgnoreBatteryOptimization" -> {
                    try {
                        val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                            data = Uri.parse("package:$packageName")
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        try {
                            val fallbackIntent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                                data = Uri.parse("package:$packageName")
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(fallbackIntent)
                            result.success(true)
                        } catch (ex: Exception) {
                            result.error("BATTERY_ERROR", ex.message, null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}
