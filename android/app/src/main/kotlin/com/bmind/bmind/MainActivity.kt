
package com.bmind.bmind

import android.Manifest
import android.app.Activity
import android.app.NotificationManager
import android.app.role.RoleManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private var pendingRoleResult: MethodChannel.Result? = null
    private var pendingNotificationResult: MethodChannel.Result? = null

    companion object {
        private const val ROLE_REQUEST_CODE = 1001
        private const val NOTIFICATION_REQUEST_CODE = 1002
        private const val NOTIFICATION_PERMISSION =
            "android.permission.POST_NOTIFICATIONS"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "bmind/native"
        ).setMethodCallHandler { call, result ->

            val prefs = getSharedPreferences(
                Screening.PREFS,
                Context.MODE_PRIVATE
            )

            when (call.method) {

                "sync" -> {
                    prefs.edit()
                        .putBoolean(
                            "contacts",
                            call.argument<Boolean>("contacts") ?: false
                        )
                        .putBoolean(
                            "blockUnknown",
                            call.argument<Boolean>("blockUnknown") ?: false
                        )
                        .putBoolean(
                            "blockSpam",
                            call.argument<Boolean>("blockSpam") ?: false
                        )
                        .putBoolean(
                            "premium",
                            call.argument<Boolean>("premium") ?: false
                        )
                        .putLong(
                            "premiumUntil",
                            call.argument<Number>("premiumUntil")?.toLong() ?: 0L
                        )
                        .apply()

                    result.success(true)
                }

                "setSpam" -> {
                    val list =
                        call.argument<List<String>>("numbers") ?: emptyList()

                    val set = list.map { Screening.normalize(it) }
                        .filter { it.isNotEmpty() }
                        .toSet()

                    prefs.edit()
                        .putStringSet("spam", set)
                        .apply()

                    result.success(true)
                }

                "setCommunity" -> {
                    val premium = prefs.getBoolean("premium", false)
                    val until = prefs.getLong("premiumUntil", 0L)

                    val premiumActive = premium &&
                        (until == 0L ||
                            System.currentTimeMillis() < until)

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

                "isRoleHeld" -> {
                    result.success(roleHeld())
                }

                "requestRole" -> {
                    requestRole(result)
                }

                "getLog" -> {
                    result.success(Screening.readLog(prefs))
                }

                "requestNotificationPermission" -> {
                    requestNotificationPermission(result)
                }

                "areNotificationsEnabled" -> {
                    result.success(areNotificationsEnabled())
                }

                "getRepeatAlertLog" -> {
                    result.success(Screening.readAlertLog(prefs))
                }

                "getRepeatAlertSettings" -> {
                    result.success(
                        mapOf(
                            "enabled" to prefs.getBoolean("repeatAlertsEnabled", true),
                            "excludeTrusted" to prefs.getBoolean("excludeTrustedFromAlerts", true),
                            "threshold" to prefs.getInt("repeatCallThreshold", 5),
                            "window" to prefs.getInt("repeatCallWindow", 10)
                        )
                    )
                }

                "setRepeatAlertSettings" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: true
                    val excludeTrusted =
                        call.argument<Boolean>("excludeTrusted") ?: true
                    val threshold =
                        (call.argument<Int>("threshold") ?: 5).coerceIn(2, 20)
                    val window =
                        (call.argument<Int>("window") ?: 10).coerceIn(1, 60)

                    prefs.edit()
                        .putBoolean("repeatAlertsEnabled", enabled)
                        .putBoolean("excludeTrustedFromAlerts", excludeTrusted)
                        .putInt("repeatCallThreshold", threshold)
                        .putInt("repeatCallWindow", window)
                        .apply()

                    result.success(true)
                }

                else -> {
                    result.notImplemented()
                }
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

        if (pendingRoleResult != null) {
            result.error(
                "REQUEST_IN_PROGRESS",
                "A call-screening role request is already running.",
                null
            )
            return
        }

        pendingRoleResult = result

        startActivityForResult(
            rm.createRequestRoleIntent(RoleManager.ROLE_CALL_SCREENING),
            ROLE_REQUEST_CODE
        )
    }

    private fun areNotificationsEnabled(): Boolean {
        if (Build.VERSION.SDK_INT < 24) return true

        val manager =
            getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        if (!manager.areNotificationsEnabled()) return false

        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(NOTIFICATION_PERMISSION) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return false
        }

        return true
    }

    private fun requestNotificationPermission(
        result: MethodChannel.Result
    ) {
        if (Build.VERSION.SDK_INT < 33) {
            result.success(areNotificationsEnabled())
            return
        }

        if (areNotificationsEnabled()) {
            result.success(true)
            return
        }

        if (pendingNotificationResult != null) {
            result.error(
                "REQUEST_IN_PROGRESS",
                "A notification permission request is already running.",
                null
            )
            return
        }

        pendingNotificationResult = result

        requestPermissions(
            arrayOf(NOTIFICATION_PERMISSION),
            NOTIFICATION_REQUEST_CODE
        )
    }

    @Deprecated("Deprecated in Java")
    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(
            requestCode,
            permissions,
            grantResults
        )

        if (requestCode == NOTIFICATION_REQUEST_CODE) {
            val granted = areNotificationsEnabled()

            pendingNotificationResult?.success(granted)
            pendingNotificationResult = null
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(
        requestCode: Int,
        resultCode: Int,
        data: Intent?
    ) {
        super.onActivityResult(requestCode, resultCode, data)

        if (requestCode == ROLE_REQUEST_CODE) {
            pendingRoleResult?.success(roleHeld())
            pendingRoleResult = null
        }
    }
}
