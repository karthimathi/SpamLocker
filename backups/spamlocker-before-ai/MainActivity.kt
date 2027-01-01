package com.bmind.bmind

import android.app.Activity
import android.app.role.RoleManager
import android.content.Context
import android.content.Intent
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "bmind/native")
            .setMethodCallHandler { call, result ->
                val prefs = getSharedPreferences(Screening.PREFS, Context.MODE_PRIVATE)
                when (call.method) {
                    "sync" -> {
                        prefs.edit()
                            .putBoolean("contacts", call.argument<Boolean>("contacts") ?: false)
                            .putBoolean("blockUnknown", call.argument<Boolean>("blockUnknown") ?: false)
                            .putBoolean("blockSpam", call.argument<Boolean>("blockSpam") ?: false)
                            .putBoolean("premium", call.argument<Boolean>("premium") ?: false)
                            .putLong("premiumUntil", call.argument<Number>("premiumUntil")?.toLong() ?: 0L)
                            .apply()
                        result.success(true)
                    }
                    "setSpam" -> {
                        val list = call.argument<List<String>>("numbers") ?: emptyList()
                        val set = list.map { Screening.normalize(it) }
                            .filter { it.isNotEmpty() }.toSet()
                        prefs.edit().putStringSet("spam", set).apply()
                        result.success(true)
                    }
                    "setCommunity" -> {
    val premium = prefs.getBoolean("premium", false)  
    val until = prefs.getLong("premiumUntil", 0L)

    val premiumActive = premium &&
        (until == 0L || System.currentTimeMillis() < until)

    val list = if (premiumActive) {
        call.argument<List<String>>("items") ?: emptyList()
    } else {
        emptyList()
    }

    prefs.edit()
        .putStringSet("community", list.toSet())
        .apply()

    result.success(true)
}
                    "isRoleHeld" -> result.success(roleHeld())
                    "requestRole" -> requestRole(result)
                    "getLog" -> result.success(Screening.readLog(prefs))
                    else -> result.notImplemented()
                }
            }
    }

    private fun roleHeld(): Boolean {
        if (Build.VERSION.SDK_INT < 29) return false
        val rm = getSystemService(Context.ROLE_SERVICE) as RoleManager
        return rm.isRoleHeld(RoleManager.ROLE_CALL_SCREENING)
    }

    private fun requestRole(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 29) {
            result.success(false)
            return
        }
        val rm = getSystemService(Context.ROLE_SERVICE) as RoleManager
        if (rm.isRoleHeld(RoleManager.ROLE_CALL_SCREENING)) {
            result.success(true)
            return
        }
        pending = result
        startActivityForResult(rm.createRequestRoleIntent(RoleManager.ROLE_CALL_SCREENING), 1001)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == 1001) {
            pending?.success(resultCode == Activity.RESULT_OK)
            pending = null
        }
    }
}
