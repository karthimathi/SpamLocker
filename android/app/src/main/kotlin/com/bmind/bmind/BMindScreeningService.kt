
package com.bmind.bmind

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.ContactsContract
import android.telecom.Call
import android.telecom.CallScreeningService
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

object Screening {
    const val PREFS = "SpamLocker_native"
    const val ALERT_CHANNEL = "spamlocker_repeat_calls"

    fun normalize(n: String): String {
        val d = n.filter { it.isDigit() }
        return if (d.length > 10) d.takeLast(10) else d
    }

    fun readLog(p: android.content.SharedPreferences): List<String> {
        val s = p.getString("log", "") ?: ""
        return if (s.isEmpty()) emptyList() else s.split("\n")
    }

    fun addLog(p: android.content.SharedPreferences, line: String) {
        val l = readLog(p).toMutableList()
        l.add(0, line)
        p.edit().putString("log", l.take(30).joinToString("\n")).apply()
    }

    fun readAlertLog(p: android.content.SharedPreferences): List<String> {
        val s = p.getString("repeatAlertLog", "") ?: ""
        return if (s.isEmpty()) emptyList() else s.split("\n")
    }

    fun addAlertLog(p: android.content.SharedPreferences, line: String) {
        val l = readAlertLog(p).toMutableList()
        l.add(0, line)
        p.edit().putString(
            "repeatAlertLog",
            l.take(30).joinToString("\n")
        ).apply()
    }
}

class BMindScreeningService : CallScreeningService() {

    override fun onScreenCall(details: Call.Details) {
        val allow = CallResponse.Builder().build()

        if (Build.VERSION.SDK_INT >= 29 &&
            details.callDirection != Call.Details.DIRECTION_INCOMING
        ) {
            respondToCall(details, allow)
            return
        }

        val raw = details.handle?.schemeSpecificPart ?: ""
        val norm = Screening.normalize(raw)
        val p = getSharedPreferences(Screening.PREFS, Context.MODE_PRIVATE)

        val contactsOn = p.getBoolean("contacts", false)
        val blockUnknown = p.getBoolean("blockUnknown", false)
        val blockSpam = p.getBoolean("blockSpam", false)

        val until = p.getLong("premiumUntil", 0L)
        val premium = p.getBoolean("premium", false) &&
            (until == 0L || System.currentTimeMillis() < until)

        val canReadContacts =
            checkSelfPermission(Manifest.permission.READ_CONTACTS) ==
                PackageManager.PERMISSION_GRANTED

        val isSavedContact =
            norm.isNotEmpty() && canReadContacts && isContact(raw)

        // Existing saved-contact protection.
        if (contactsOn && isSavedContact) {
            respondToCall(details, allow)
            return
        }

        // Existing 24-hour call counter.
        val count = recordCall(p, norm)

        // New configurable repeated-call alert.
        if (norm.isNotEmpty()) {
            val alertsEnabled =
                p.getBoolean("repeatAlertsEnabled", true)

            val excludeContacts =
                p.getBoolean("excludeTrustedFromAlerts", true)

            val threshold = p.getInt("repeatCallThreshold", 5)
                .coerceIn(2, 20)

            val windowMinutes = p.getInt("repeatCallWindow", 10)
                .coerceIn(1, 60)

            val shouldExclude = excludeContacts && isSavedContact

            if (alertsEnabled && !shouldExclude) {
                val recentCount = recordRecentCall(
                    p,
                    norm,
                    windowMinutes
                )

                if (recentCount >= threshold) {
                    val now = System.currentTimeMillis()
                    val lastAlert = p.getLong("lastAlert_$norm", 0L)
                    val cooldown = windowMinutes * 60L * 1000L

                    if (now - lastAlert >= cooldown) {
                        val time = SimpleDateFormat(
                            "dd MMM HH:mm",
                            Locale.getDefault()
                        ).format(Date(now))

                        Screening.addAlertLog(
                            p,
                            listOf(
                                raw,
                                recentCount.toString(),
                                windowMinutes.toString(),
                                time
                            ).joinToString("\t")
                        )

                        p.edit()
                            .putLong("lastAlert_$norm", now)
                            .apply()

                        showRepeatedCallNotification(
                            raw,
                            recentCount,
                            windowMinutes
                        )
                    }
                }
            }
        }

        // Existing personal and community spam detection.
        val ownList = p.getStringSet("spam", emptySet()) ?: emptySet()
        val community = p.getStringSet("community", emptySet()) ?: emptySet()

        val ownHit = norm.isNotEmpty() && ownList.contains(norm)

        val commHit = if (norm.isEmpty()) {
            null
        } else {
            community.firstOrNull {
                it.substringBefore(":") == norm
            }
        }

        val commCount = commHit?.substringAfter(":")?.toIntOrNull() ?: 0

        var reason = ""
        var detail = ""

        if (blockSpam) {
            if (ownHit) {
                reason = "Reported by you"
                detail = "You added this number to your spam list"
            } else if (premium && commHit != null) {
                reason = "Automatic spam detection"
                detail = "Reported by $commCount users"
            }
        }

        // Existing unknown/private-number protection.
        if (reason.isEmpty() && premium && blockUnknown) {
            if (norm.isEmpty()) {
                reason = "Private number"
                detail = "Caller hid their number"
            } else if (contactsOn && canReadContacts) {
                reason = "Unknown number"
                detail = "Not in your contacts"
            }
        }

        // Preserve the existing Premium repeated-caller blocking rule.
        if (reason.isEmpty() && premium && blockSpam && count >= 3) {
            reason = "Repeated caller"
            detail = "$count calls in 24 hours"
        }

        // Every incoming call receives an explicit response.
        if (reason.isEmpty()) {
            respondToCall(details, allow)
            return
        }

        val time = SimpleDateFormat(
            "dd MMM HH:mm",
            Locale.getDefault()
        ).format(Date())

        val shown = if (raw.isEmpty()) "Private" else raw

        Screening.addLog(
            p,
            listOf(shown, reason, detail, time).joinToString("\t")
        )

        respondToCall(
            details,
            CallResponse.Builder()
                .setDisallowCall(true)
                .setRejectCall(true)
                .setSkipNotification(false)
                .build()
        )
    }

    private fun showRepeatedCallNotification(
        number: String,
        count: Int,
        windowMinutes: Int
    ) {
        // Android 13+ requires notification permission.
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
                PackageManager.PERMISSION_GRANTED
        ) {
            return
        }

        val manager =
            getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        if (Build.VERSION.SDK_INT >= 26) {
            val channel = NotificationChannel(
                Screening.ALERT_CHANNEL,
                "Repeated call alerts",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Alerts about repeated incoming calls"
            }

            manager.createNotificationChannel(channel)
        }

        val builder = if (Build.VERSION.SDK_INT >= 26) {
            Notification.Builder(this, Screening.ALERT_CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }

        val notification = builder
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentTitle("Repeated calls detected")
            .setContentText(
                "$number called $count times within $windowMinutes minutes"
            )
            .setAutoCancel(true)
            .setPriority(Notification.PRIORITY_HIGH)
            .build()

        manager.notify(number.hashCode(), notification)
    }

    private fun isContact(number: String): Boolean {
        val uri = Uri.withAppendedPath(
            ContactsContract.PhoneLookup.CONTENT_FILTER_URI,
            Uri.encode(number)
        )

        contentResolver.query(
            uri,
            arrayOf(ContactsContract.PhoneLookup._ID),
            null,
            null,
            null
        )?.use {
            return it.count > 0
        }

        return false
    }

    private fun recordCall(
        p: android.content.SharedPreferences,
        norm: String
    ): Int {
        if (norm.isEmpty()) return 1

        val now = System.currentTimeMillis()
        val key = "calls_$norm"
        val day = 24L * 60 * 60 * 1000

        val recent = (p.getString(key, "") ?: "")
            .split(",")
            .mapNotNull { it.toLongOrNull() }
            .filter { now - it in 0..day } + now

        p.edit()
            .putString(key, recent.joinToString(","))
            .apply()

        return recent.size
    }

    private fun recordRecentCall(
        p: android.content.SharedPreferences,
        norm: String,
        windowMinutes: Int
    ): Int {
        val now = System.currentTimeMillis()
        val window = windowMinutes * 60L * 1000L
        val key = "recent_calls_$norm"

        val recent = (p.getString(key, "") ?: "")
            .split(",")
            .mapNotNull { it.toLongOrNull() }
            .filter { now - it in 0..window } + now

        p.edit()
            .putString(key, recent.joinToString(","))
            .apply()

        return recent.size
    }
}
