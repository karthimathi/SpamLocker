package com.bmind.bmind

import android.Manifest
import android.content.Context
import android.content.SharedPreferences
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

    fun normalize(n: String): String {
        val d = n.filter { it.isDigit() }
        return if (d.length > 10) d.takeLast(10) else d
    }

    fun readLog(p: SharedPreferences): List<String> {
        val s = p.getString("log", "") ?: ""
        return if (s.isEmpty()) emptyList() else s.split("\n")
    }

    fun addLog(p: SharedPreferences, line: String) {
        val l = readLog(p).toMutableList()
        l.add(0, line)
        p.edit().putString("log", l.take(30).joinToString("\n")).apply()
    }
}

class BMindScreeningService : CallScreeningService() {

    override fun onScreenCall(details: Call.Details) {
        val allow = CallResponse.Builder().build()

        if (Build.VERSION.SDK_INT >= 29 &&
            details.callDirection != Call.Details.DIRECTION_INCOMING) {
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
        val canReadContacts = checkSelfPermission(Manifest.permission.READ_CONTACTS) ==
                PackageManager.PERMISSION_GRANTED

        // Saved contacts always ring
        if (contactsOn && canReadContacts && norm.isNotEmpty() && isContact(raw)) {
            respondToCall(details, allow)
            return
        }

        val count = recordCall(p, norm)
        val ownList = p.getStringSet("spam", emptySet()) ?: emptySet()
        val community = p.getStringSet("community", emptySet()) ?: emptySet()
        val ownHit = norm.isNotEmpty() && ownList.contains(norm)
        val commHit = if (norm.isEmpty()) null
                      else community.firstOrNull { it.substringBefore(":") == norm }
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
      
        if (reason.isEmpty() && premium && blockUnknown) {
            if (norm.isEmpty()) {
                reason = "Private number"
                detail = "Caller hid their number"
            } else if (contactsOn && canReadContacts) {
                reason = "Unknown number"
                detail = "Not in your contacts"
            }
        }
        if (reason.isEmpty() && premium && blockSpam && count >= 3) {
            reason = "Repeated caller"
            detail = "$count calls in 24 hours"
        }

        if (reason.isEmpty()) {
            respondToCall(details, allow)
            return
        }

        val time = SimpleDateFormat("dd MMM HH:mm", Locale.getDefault()).format(Date())
        val shown = if (raw.isEmpty()) "Private" else raw
        Screening.addLog(p, listOf(shown, reason, detail, time).joinToString("\t"))

        respondToCall(
            details,
            CallResponse.Builder()
                .setDisallowCall(true)
                .setRejectCall(true)
                .setSkipNotification(false)
                .build()
        )
    }

    private fun isContact(number: String): Boolean {
        val uri = Uri.withAppendedPath(
            ContactsContract.PhoneLookup.CONTENT_FILTER_URI, Uri.encode(number))
        contentResolver.query(uri, arrayOf(ContactsContract.PhoneLookup._ID),
            null, null, null)?.use { return it.count > 0 }
        return false
    }

    private fun recordCall(p: SharedPreferences, norm: String): Int {
        if (norm.isEmpty()) return 1
        val now = System.currentTimeMillis()
        val key = "calls_$norm"
        val recent = (p.getString(key, "") ?: "").split(",")
            .mapNotNull { it.toLongOrNull() }
            .filter { now - it < 24L * 60 * 60 * 1000 } + now
        p.edit().putString(key, recent.joinToString(",")).apply()
        return recent.size
    }
}
