package `in`.fnlsg.card

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Telephony
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

/**
 * Captures bank / card messages for bill detection.
 *
 * Privacy: only notifications from SMS apps and known bank / payment apps
 * that contain finance words are kept. Everything else (chats, email, OTPs)
 * is dropped here and never stored.
 */
class CardNotificationListener : NotificationListenerService() {

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        super.onNotificationPosted(sbn)
        if (sbn == null || sbn.isOngoing) return
        val pkg = sbn.packageName ?: return
        if (pkg == packageName) return
        if (!isAllowedSource(applicationContext, pkg)) return

        val extras = sbn.notification?.extras ?: return
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""
        val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString() ?: ""
        val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString() ?: ""
        val body = if (bigText.length > text.length) bigText else text
        if (body.isBlank()) return

        val kind = quickClassify(body)
        if (kind == null) return // not a bill / payment message

        val item = JSONObject().apply {
            put("id", UUID.randomUUID().toString())
            put("packageName", pkg)
            put("title", title)
            put("body", body)
            put("timestamp", System.currentTimeMillis())
        }
        saveToBuffer(applicationContext, item)
        showBillFoundNotification(applicationContext, title, kind)
    }

    companion object {
        private const val PREFS_NAME = "card_nudge_notification_buffer"
        private const val KEY_BUFFER = "raw_notifications_json"
        private const val MAX_BUFFER_SIZE = 300

        const val CHANNEL_ID = "bill_detection"
        const val NOTIFICATION_ID = 7301
        const val EXTRA_LAUNCH_ACTION = "card_nudge_launch_action"
        const val ACTION_OPEN_DETECTED_BILLS = "open_detected_bills"

        /** SMS apps commonly preinstalled in India, plus bank and payment apps. */
        private val KNOWN_SOURCES = setOf(
            // SMS
            "com.google.android.apps.messaging",
            "com.samsung.android.messaging",
            "com.android.mms",
            "com.android.messaging",
            "com.oneplus.mms",
            "com.miui.mms",
            "com.coloros.mms",
            "com.vivo.message",
            "com.truecaller",
            // Payments
            "com.dreamplug.androidapp", // CRED
            "net.one97.paytm",
            "com.phonepe.app",
            "com.google.android.apps.nbu.paisa.user", // Google Pay
            "in.amazon.mShop.android.shopping",
            // Banks
            "com.snapwork.hdfc",
            "com.hdfcbank.payzapp",
            "com.csam.icici.bank.imobile",
            "com.icicibank.pockets",
            "com.sbi.lotusintouch", // YONO
            "com.sbicard.sbicardsprime", "com.sbi.SBICard",
            "com.axis.mobile",
            "com.msf.kbank.mobile", // Kotak
            "com.idfcfirstbank.optimus",
            "com.yesbank",
            "com.aubank.aubbank",
            "com.indusind.indie",
            "com.rblbank.mobank",
            "com.americanexpress.android.acctsvcs.in",
            "com.ftc.onecard",
        )

        private val FINANCE = Regex(
            "card|due|bill|statement|payment|rs\\.?|inr|₹|amount|a/c",
            RegexOption.IGNORE_CASE,
        )
        private val OTP = Regex(
            "\\botp\\b|one[- ]time password|verification code",
            RegexOption.IGNORE_CASE,
        )
        private val PAYMENT = Regex(
            "(payment|amount) of .{0,40}(received|credited)|received (your )?payment|" +
                "thank you for (your|the) payment|payment .{0,70}(successful|was received)",
            RegexOption.IGNORE_CASE,
        )
        private val NOISE = Regex(
            "(spent|debited|txn|transaction).{0,60}\\bat\\b|cashback|offer|pre-?approved|upgrade now",
            RegexOption.IGNORE_CASE,
        )
        private val BILL = Regex(
            "statement|bill (is )?generated|\\bdue\\b|\\btad\\b|\\bmad\\b|pay by|auto ?pay",
            RegexOption.IGNORE_CASE,
        )
        private val CARD = Regex("credit ?card|\\bcard\\b", RegexOption.IGNORE_CASE)

        fun isAllowedSource(context: Context, pkg: String): Boolean {
            if (pkg in KNOWN_SOURCES) return true
            return try {
                pkg == Telephony.Sms.getDefaultSmsPackage(context)
            } catch (e: Exception) {
                false
            }
        }

        /**
         * Light pre-filter mirroring the Dart BillReader intent rules. Returns
         * "bill", "payment" or null (drop). The full read happens in Dart.
         */
        fun quickClassify(body: String): String? {
            if (!FINANCE.containsMatchIn(body) || !CARD.containsMatchIn(body)) return null
            if (OTP.containsMatchIn(body)) return null
            if (PAYMENT.containsMatchIn(body)) return "payment"
            if (NOISE.containsMatchIn(body)) return null
            if (BILL.containsMatchIn(body)) return "bill"
            return null
        }

        @Synchronized
        fun saveToBuffer(context: Context, item: JSONObject) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val array = readArray(prefs.getString(KEY_BUFFER, "[]"))
            while (array.length() >= MAX_BUFFER_SIZE) array.remove(0)
            array.put(item)
            prefs.edit().putString(KEY_BUFFER, array.toString()).apply()
        }

        /** Returns buffered items without removing them (see [ackBuffer]). */
        @Synchronized
        fun peekBuffer(context: Context): List<Map<String, Any>> {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val array = readArray(prefs.getString(KEY_BUFFER, "[]"))
            val list = mutableListOf<Map<String, Any>>()
            for (i in 0 until array.length()) {
                val obj = array.optJSONObject(i) ?: continue
                list.add(
                    mapOf(
                        "id" to obj.optString("id"),
                        "packageName" to obj.optString("packageName"),
                        "title" to obj.optString("title"),
                        "body" to obj.optString("body"),
                        "timestamp" to obj.optLong("timestamp"),
                    )
                )
            }
            return list
        }

        /** Removes items that Dart has stored. */
        @Synchronized
        fun ackBuffer(context: Context, ids: Collection<String>) {
            if (ids.isEmpty()) return
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val array = readArray(prefs.getString(KEY_BUFFER, "[]"))
            val kept = JSONArray()
            for (i in 0 until array.length()) {
                val obj = array.optJSONObject(i) ?: continue
                if (obj.optString("id") !in ids) kept.put(obj)
            }
            prefs.edit().putString(KEY_BUFFER, kept.toString()).apply()
        }

        /** Drops every buffered item (used on sign-out). */
        @Synchronized
        fun clearBuffer(context: Context) {
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit().remove(KEY_BUFFER).apply()
        }

        private fun readArray(json: String?): JSONArray =
            try { JSONArray(json ?: "[]") } catch (e: Exception) { JSONArray() }

        private fun pendingCount(context: Context): Int =
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .getString(KEY_BUFFER, "[]")
                .let { readArray(it).length() }

        /**
         * Posts (or updates) a single "Bill found" notification. Tapping it
         * opens the Detected bills inbox, where the user confirms each item.
         */
        fun showBillFoundNotification(context: Context, sender: String, kind: String) {
            if (Build.VERSION.SDK_INT >= 33 &&
                ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS)
                != PackageManager.PERMISSION_GRANTED
            ) return

            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (Build.VERSION.SDK_INT >= 26 && nm.getNotificationChannel(CHANNEL_ID) == null) {
                nm.createNotificationChannel(
                    NotificationChannel(CHANNEL_ID, "Bill detection", NotificationManager.IMPORTANCE_DEFAULT)
                        .apply { description = "Bills and payments found in your bank messages" }
                )
            }

            val intent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra(EXTRA_LAUNCH_ACTION, ACTION_OPEN_DETECTED_BILLS)
            }
            val pending = PendingIntent.getActivity(
                context, NOTIFICATION_ID, intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )

            val count = pendingCount(context)
            val title = if (count > 1) "$count bank messages to review"
                else if (kind == "payment") "Payment found" else "Bill found"
            val from = sender.ifBlank { "your bank" }
            val text = if (count > 1) "Tap to confirm them in Card Nudge"
                else "From $from · tap to review and confirm"

            val notification = NotificationCompat.Builder(context, CHANNEL_ID)
                .setSmallIcon(R.drawable.ic_stat_bill)
                .setContentTitle(title)
                .setContentText(text)
                .setContentIntent(pending)
                .setAutoCancel(true)
                .setOnlyAlertOnce(true)
                .setCategory(NotificationCompat.CATEGORY_REMINDER)
                .build()
            try {
                NotificationManagerCompat.from(context).notify(NOTIFICATION_ID, notification)
            } catch (e: SecurityException) {
                // Notification permission revoked; the in-app banner still works.
            }
        }

        fun cancelBillFoundNotification(context: Context) {
            NotificationManagerCompat.from(context).cancel(NOTIFICATION_ID)
        }
    }
}
