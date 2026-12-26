import 'package:google_mobile_ads/google_mobile_ads.dart';

// TEST ad unit from Google. Replace with your own AdMob ad unit before public release.
const kInterstitialId = 'ca-app-pub-1352074404987768/4728844696';

class AdService {
  static InterstitialAd? _ad;
  static bool _loading = false;
  static DateTime? _lastShown;
  // Minimum time between ads.
  static const _gap = Duration(minutes: 3);

  static Future<void> init() async {
    try {
      await MobileAds.instance.initialize();
      _load();
    } catch (_) {}
  }

  static void _load() {
    if (_ad != null || _loading) return;
    _loading = true;
    InterstitialAd.load(
      adUnitId: kInterstitialId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _ad = ad;
          _loading = false;
        },
        onAdFailedToLoad: (e) {
          _ad = null;
          _loading = false;
        },
      ),
    );
  }

  static void showForStandard({required bool premium}) {
    if (premium) return;
    final now = DateTime.now();
    if (_lastShown != null && now.difference(_lastShown!) < _gap) return;
    final ad = _ad;
    if (ad == null) {
      _load();
      return;
    }
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        _ad = null;
        _load();
      },
      onAdFailedToShowFullScreenContent: (a, e) {
        a.dispose();
        _ad = null;
        _load();
      },
    );
    _lastShown = now;
    _ad = null;
    ad.show();
  }
}
