import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ---- Plan limits: change these numbers to change the rules ----
// SpamLocker protection limits
const kMaxReports = 10;          // Standard personal spam reports
const kPremiumSyncLimit = 1000;  // Premium community spam database
const kCommunityThreshold = 3;   // Minimum community reports   // reports needed before a number counts as spam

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

  static Future<List<String>> log() async {
    try {
      final r = await _c.invokeMethod<List<dynamic>>('getLog');
      return (r ?? []).map((e) => e.toString()).toList();
    } catch (_) {
      return [];
    }
  }
}
