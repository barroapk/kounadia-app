import 'dart:async';
import 'dart:io' show Platform;
import 'package:startapp_sdk/startapp.dart';
import '../account.dart';

/// Publicités Start.io (App ID dans AndroidManifest.xml). Jamais pour les abonnés Premium.
class Ads {
  static final _sdk = StartAppSdk();
  static DateTime? _last;
  // Au plus une pub plein écran toutes les 2 minutes quand on ouvre des matchs.
  static const _gap = Duration(minutes: 2);

  static bool get enabled => Platform.isAndroid && !Account.premium;

  /// Pub vidéo pour débloquer un coupon gratuit (à chaque ouverture).
  /// true : la vidéo a été regardée jusqu'au bout, ou aucune pub n'était disponible (on ne bloque pas l'utilisateur).
  /// false : l'utilisateur a fermé la vidéo avant la fin.
  static Future<bool> rewarded() async {
    if (!enabled) return true;
    final done = Completer<bool>();
    var completed = false;
    void end(bool v) {
      if (!done.isCompleted) done.complete(v);
    }

    try {
      final ad = await _sdk
          .loadRewardedVideoAd(
            onVideoCompleted: () => completed = true,
            onAdHidden: () => end(completed),
            onAdNotDisplayed: () => end(true),
          )
          .timeout(Duration(seconds: 12));
      final shown = await ad.show();
      if (!shown) end(true);
    } catch (_) {
      // Pas de vidéo disponible : une pub plein écran à la place, puis accès au coupon.
      await _interstitial();
      end(true);
    }
    final ok = await done.future.timeout(Duration(minutes: 3), onTimeout: () => true);
    _last = DateTime.now();
    return ok;
  }

  /// Avant d'ouvrir les infos d'un match : une pub plein écran (au plus toutes les 2 minutes).
  static Future<void> gate() async {
    if (!enabled) return;
    final l = _last;
    if (l != null && DateTime.now().difference(l) < _gap) return;
    await _interstitial();
    _last = DateTime.now();
  }

  static Future<void> _interstitial() async {
    final done = Completer<void>();
    void end() {
      if (!done.isCompleted) done.complete();
    }

    try {
      final ad = await _sdk
          .loadInterstitialAd(onAdHidden: end, onAdNotDisplayed: end)
          .timeout(Duration(seconds: 8));
      final shown = await ad.show();
      if (!shown) end();
      await done.future.timeout(Duration(minutes: 2), onTimeout: () {});
    } catch (_) {
      // Pas de pub disponible : on continue sans attendre.
    }
  }
}
