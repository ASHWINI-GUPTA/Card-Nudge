package `in`.fnlsg.card

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ComponentName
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
import java.security.MessageDigest

/**
 * Captures bank / card messages for bill detection.
 *
 * Privacy: only notifications from SMS apps and known bank / payment apps
 * that mention a card (or a known bank) and a bill or money word are kept.
 * Everything else (chats, email, OTPs) is dropped here and never stored.
 *
 * This is a keyword gate only: what a message means is decided in Dart.
 */
class CardNotificationListener : NotificationListenerService() {

    override fun onListenerConnected() {
        super.onListenerConnected()
        connected = true
        // Pick up messages that arrived while the listener was not running.
        try {
            activeNotifications?.forEach { capture(it) }
        } catch (e: Exception) {
            // Some OEM builds throw right after connecting; new posts still work.
        }
    }

    override fun onListenerDisconnected() {
        super.onListenerDisconnected()
        connected = false
        requestReconnect(applicationContext)
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        super.onNotificationPosted(sbn)
        capture(sbn)
    }

    private fun capture(sbn: StatusBarNotification?) {
        if (sbn == null || sbn.isOngoing) return
        val pkg = sbn.packageName ?: return
        if (pkg == packageName) return
        if (!isAllowedSource(applicationContext, pkg)) return

        val notification = sbn.notification ?: return
        // A group summary only repeats its children ("3 new messages").
        if ((notification.flags and Notification.FLAG_GROUP_SUMMARY) != 0) return

        val extras = notification.extras ?: return
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""
        val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString() ?: ""
        val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString() ?: ""

        // SMS apps use MessagingStyle: several SMS from one sender are bundled
        // into one notification whose text shows only the latest. Read each.
        val messages = mutableListOf<Pair<String, Long>>()
        if (Build.VERSION.SDK_INT >= 24) {
            try {
                val arr = extras.getParcelableArray(Notification.EXTRA_MESSAGES)
                if (arr != null) {
                    for (m in Notification.MessagingStyle.Message.getMessagesFromBundleArray(arr)) {
                        val t = m.text?.toString()
                        if (!t.isNullOrBlank()) messages.add(t to m.timestamp)
                    }
                }
            } catch (e: Exception) {
                // Malformed extras from some OEM apps; fall back to the text.
            }
        }
        if (messages.isEmpty()) {
            val body = if (bigText.length > text.length) bigText else text
            if (body.isBlank()) return
            messages.add(body to sbn.postTime)
        }

        var lastKind: String? = null
        for ((body, timestamp) in messages) {
            if (!passesGate(title, body)) continue
            val kind = notifyKind(body)
            val item = JSONObject().apply {
                put("id", stableId(body))
                put("packageName", pkg)
                put("title", title)
                put("body", body)
                put("timestamp", if (timestamp > 0) timestamp else System.currentTimeMillis())
                put("notify", kind != null)
            }
            if (saveToBuffer(applicationContext, item) && kind != null) lastKind = kind
        }
        if (lastKind != null) showBillFoundNotification(applicationContext, title, lastKind)
    }

    companion object {
        private const val PREFS_NAME = "card_nudge_notification_buffer"
        private const val KEY_BUFFER = "raw_notifications_json"
        private const val MAX_BUFFER_SIZE = 300
        private const val KEY_SEEN = "seen_ids_json"
        private const val MAX_SEEN = 500

        const val CHANNEL_ID = "bill_detection"
        const val NOTIFICATION_ID = 7301
        const val EXTRA_LAUNCH_ACTION = "card_nudge_launch_action"
        const val ACTION_OPEN_DETECTED_BILLS = "open_detected_bills"

        /** True while Android has the listener bound. */
        @Volatile
        private var connected = false

        /** Asks Android to bind the listener again if it was dropped. */
        fun requestReconnect(context: Context) {
            if (connected || Build.VERSION.SDK_INT < 24) return
            if (context.packageName !in NotificationManagerCompat.getEnabledListenerPackages(context)) return
            try {
                requestRebind(ComponentName(context, CardNotificationListener::class.java))
            } catch (e: Exception) {
                // Not fatal: Android rebinds on its own eventually.
            }
        }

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

        private fun regex(pattern: String) = Regex(pattern, RegexOption.IGNORE_CASE)

        private val OTP = regex("\\botp\\b|one[- ]time password|verification code")
        private val OTP_WARNING = regex(
            "\\b(?:never|do not|don'?t)\\s+(?:share|disclose|reveal)\\b[^.!\n]*|" +
                "\\b(?:never|not)\\s+(?:asks?|calls?)\\b[^.!\n]*",
        )
        private val CARD = regex("card|\\bcc\\b")
        private val BILL = regex(
            "\\bdues?\\b|statement|\\bbill\\b|outstanding|payable|pay by|last date|" +
                "\\btad\\b|\\bmad\\b|auto ?pay|(?:min|minimum|total) (?:amt|amount)",
        )
        private val MONEY = regex(
            "payment|\\bpaid\\b|received|credited|spent|debited|\\btxn\\b|transaction|" +
                "purchase|refund|revers|cashback|offer|pre-?approved|\\bemi\\b|upgrade",
        )
        private val NOT_CARD_PRODUCT = regex("\\bloan\\b|savings|salary|fixed deposit")

        /** Fragments of DLT sender ids such as "VM-HDFCBK". */
        private val BANK_SENDER = regex(
            "idfc|hdfc|icici|axis|kotak|sbi|aubank|yesbnk|indus|rbl|hsbc|scbank|amex|" +
                "bobcrd|fedbnk|onecrd|onecard|pnb|canbnk|canara|unionb|idbi",
        )
        private val BANK_IN_TEXT = regex(
            "\\b(?:idfc|hdfc|icici|axis|kotak|sbi|state bank of india|au small finance|au bank|" +
                "yes bank|indusind|rbl|hsbc|standard chartered|american express|amex|" +
                "bank of baroda|bobcard|federal bank|onecard|pnb|punjab national|canara|" +
                "union bank|idbi)\\b",
        )

        /** Wording that is worth a "Bill found" alert (not just the inbox). */
        private val ALERT_BILL = regex(
            "statement|bill (?:is )?(?:generated|ready)|due date|due (?:on|by)|\\bis due\\b|" +
                "(?:total|min(?:imum)?)(?: amt\\.?| amount)? due|pay(?:able)? by|last date|" +
                "\\btad\\b|\\bmad\\b|outstanding (?:of|on)",
        )
        private val ALERT_PAYMENT = regex("\\bpayment\\b|\\bpaid\\b|credited")
        private val NO_ALERT = regex(
            "spent|\\btxn\\b|transaction|refund|offer|pre-?approved|failed|declined|unsuccessful",
        )

        fun isAllowedSource(context: Context, pkg: String): Boolean {
            if (pkg in KNOWN_SOURCES) return true
            return try {
                pkg == Telephony.Sms.getDefaultSmsPackage(context)
            } catch (e: Exception) {
                false
            }
        }

        /**
         * Keyword gate, mirroring BillReader in Dart: a card (or known bank)
         * plus a bill or money word, and not a one-time password.
         */
        fun passesGate(sender: String, body: String): Boolean {
            if (OTP.containsMatchIn(OTP_WARNING.replace(body, " "))) return false
            val hasBill = BILL.containsMatchIn(body)
            if (CARD.containsMatchIn(body) || CARD.containsMatchIn(sender)) {
                return hasBill || MONEY.containsMatchIn(body)
            }
            val hasBank = BANK_SENDER.containsMatchIn(sender) || BANK_IN_TEXT.containsMatchIn(body)
            return hasBank && hasBill && !NOT_CARD_PRODUCT.containsMatchIn(body)
        }

        /** "bill", "payment", or null to add to the inbox without an alert. */
        fun notifyKind(body: String): String? {
            if (ALERT_BILL.containsMatchIn(body)) return "bill"
            if (NO_ALERT.containsMatchIn(body)) return null
            return if (ALERT_PAYMENT.containsMatchIn(body)) "payment" else null
        }

        /**
         * Same text -> same id, so a re-posted notification (or the same SMS
         * shown by two SMS apps) is stored once. Dart also skips ids it has.
         */
        fun stableId(body: String): String {
            val normalized = body.lowercase().replace(Regex("\\s+"), " ").trim()
            val digest = MessageDigest.getInstance("SHA-256")
                .digest(normalized.toByteArray(Charsets.UTF_8))
            return digest.take(16).joinToString("") { "%02x".format(it) }
        }

        /**
         * Adds [item] unless its id was captured recently. SMS apps re-post a
         * whole bundled conversation with every new SMS, so the ids already
         * handed to Dart are remembered too (last [MAX_SEEN]).
         */
        @Synchronized
        fun saveToBuffer(context: Context, item: JSONObject): Boolean {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val id = item.optString("id")
            val seen = readArray(prefs.getString(KEY_SEEN, "[]"))
            for (i in 0 until seen.length()) {
                if (seen.optString(i) == id) return false
            }
            val array = readArray(prefs.getString(KEY_BUFFER, "[]"))
            while (array.length() >= MAX_BUFFER_SIZE) array.remove(0)
            array.put(item)
            while (seen.length() >= MAX_SEEN) seen.remove(0)
            seen.put(id)
            prefs.edit()
                .putString(KEY_BUFFER, array.toString())
                .putString(KEY_SEEN, seen.toString())
                .apply()
            return true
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
                .edit().remove(KEY_BUFFER).remove(KEY_SEEN).apply()
        }

        private fun readArray(json: String?): JSONArray =
            try { JSONArray(json ?: "[]") } catch (e: Exception) { JSONArray() }

        private fun pendingCount(context: Context): Int {
            val array = readArray(
                context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                    .getString(KEY_BUFFER, "[]"),
            )
            return (0 until array.length()).count {
                array.optJSONObject(it)?.optBoolean("notify", true) == true
            }
        }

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
