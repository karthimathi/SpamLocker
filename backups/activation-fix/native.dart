import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ---- Plan limits ----
const kMaxReports = 10;
const kPremiumSyncLimit = 1000;
const kCommunityThreshold = 3;

class Native {
  static const _c = MethodChannel('bmind/native');

  static Future<void> syncFrom(SharedPreferences p) async {
    try {
      await _c.invokeMethod('sync', {
        'contacts': p.getBool('contacts') ?? false,
        'blockUnknown': p.getBool('blockUnknown') ?? false,
        'blockSpam': p.getBool('blockSpam') ?? false,
        'premium': p.getBool('premium') ?? false,
        'premiumUntil': p.getInt('premiumUntil') ?? 0,
      });
    } catch (_) {}
  }

  static Future<void> setSpam(List<String> numbers) async {
    try {
      await _c.invokeMethod('setSpam', {'numbers': numbers});
    } catch (_) {}
  }

  static Future<void> setCommunity(List<String> items) async {
    try {
      await _c.invokeMethod('setCommunity', {'items': items});
    } catch (_) {}
  }

  static Future<bool> isRoleHeld() async {
    try {
      return await _c.invokeMethod<bool>('isRoleHeld') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> requestRole() async {
    try {
      return await _c.invokeMethod<bool>('requestRole') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> areNotificationsEnabled() async {
    try {
      return await _c.invokeMethod<bool>(
            'areNotificationsEnabled',
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> requestNotificationPermission() async {
    try {
      return await _c.invokeMethod<bool>(
            'requestNotificationPermission',
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<Map<String, dynamic>> getRepeatAlertSettings() async {
    try {
      final result = await _c.invokeMapMethod<String, dynamic>(
        'getRepeatAlertSettings',
      );
      return {
        'enabled': result?['enabled'] ?? true,
        'excludeTrusted': result?['excludeTrusted'] ?? true,
        'threshold': result?['threshold'] ?? 5,
        'window': result?['window'] ?? 10,
      };
    } catch (_) {
      return {
        'enabled': true,
        'excludeTrusted': true,
        'threshold': 5,
        'window': 10,
      };
    }
  }

  static Future<bool> setRepeatAlertSettings({
    required bool enabled,
    required bool excludeTrusted,
    required int threshold,
    required int window,
  }) async {
    try {
      return await _c.invokeMethod<bool>(
        'setRepeatAlertSettings',
        {
          'enabled': enabled,
          'excludeTrusted': excludeTrusted,
          'threshold': threshold.clamp(2, 20),
          'window': window.clamp(1, 60),
        },
      ) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<List<String>> getRepeatAlertLog() async {
    try {
      final result =
          await _c.invokeMethod<List<dynamic>>('getRepeatAlertLog');

      return (result ?? []).map((e) => e.toString()).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<List<String>> log() async {
    try {
      final result = await _c.invokeMethod<List<dynamic>>('getLog');

      return (result ?? []).map((e) => e.toString()).toList();
    } catch (_) {
      return [];
    }
  }
}
