import 'dart:async';
import 'dart:io' show Platform;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:startapp_sdk/startapp.dart';
import '../account.dart';
import '../analytics.dart';

/// Publicités Start.io (App ID dans AndroidManifest.xml). Jamais pour les abonnés Premium.
/// Mode gratuit = publicités acceptées ; refus = Premium. Premium expiré : retour au mode gratuit.
class Ads {
  static final _sdk = StartAppSdk();
  static DateTime? _last;
  static int _noAd = 0;
  // Au plus une pub plein écran toutes les 2 minutes quand on ouvre des matchs.
  static const _gap = Duration(minutes: 2);

  /// Choix de l'utilisateur : null = pas encore demandé, true = mode gratuit avec pubs, false = refusé.
  static bool? consent;

  static bool get enabled => Platform.isAndroid && !Account.premium;

  static bool _test = false;

  // Compte de test (nom d'utilisateur commençant par « test ») : pubs de test Start.io, pour vérifier l'affichage.
  static Future<void> _checkTest() async {
    final u = Account.user.value?.username.toLowerCase() ?? '';
    if (_test || !u.startsWith('test')) return;
    _test = true;
    try {
      await _sdk.setTestAdsEnabled(true);
    } catch (_) {}
  }

  static Future<void> init() async {
    await _checkTest();
    try {
      final p = await SharedPreferences.getInstance();
      consent = p.getBool('ads_ok');
    } catch (_) {}
  }

  static Future<void> setConsent(bool v) async {
    consent = v;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool('ads_ok', v);
    } catch (_) {}
  }

  /// Pub vidéo pour ouvrir un coupon gratuit (à chaque ouverture).
  /// 1 : vidéo regardée jusqu'au bout ; 0 : fermée avant la fin ; -1 : aucune pub disponible.
  /// Après 3 essais de suite sans aucune pub disponible, le coupon s'ouvre (panne de la régie).
  static Future<int> rewarded() async {
    if (!enabled) return 1;
    await _checkTest();
    final done = Completer<int>();
    var completed = false;
    void end(int v) {
      if (!done.isCompleted) done.complete(v);
    }

    try {
      final ad = await _sdk
          .loadRewardedVideoAd(
            onVideoCompleted: () => completed = true,
            onAdHidden: () => end(completed ? 1 : 0),
            onAdNotDisplayed: () => end(-1),
          )
          .timeout(Duration(seconds: 12));
      final shown = await ad.show();
      if (!shown) end(-1);
    } catch (e) {
      // Pas de vidéo : une pub plein écran à la place.
      Analytics.log('ad_err', {'k': 'video', 'e': e.toString()});
      end(await _interstitial() ? 1 : -1);
    }
    var r = await done.future.timeout(Duration(minutes: 3), onTimeout: () => 1);
    if (r == -1) {
      _noAd++;
      if (_noAd >= 3) r = 1;
    }
    if (r == 1) _noAd = 0;
    _last = DateTime.now();
    Analytics.log('ad', {'k': 'video', 'r': r, 't': _test});
    return r;
  }

  /// Avant d'ouvrir les infos d'un match : une pub plein écran (au plus toutes les 2 minutes).
  static Future<void> gate() async {
    if (!enabled || consent != true) return;
    final l = _last;
    if (l != null && DateTime.now().difference(l) < _gap) return;
    final ok = await _interstitial();
    if (ok) _last = DateTime.now();
    Analytics.log('ad', {'k': 'plein', 'r': ok ? 1 : -1, 't': _test});
  }

  /// true si une pub a été affichée.
  static Future<bool> _interstitial() async {
    await _checkTest();
    final done = Completer<void>();
    void end() {
      if (!done.isCompleted) done.complete();
    }

    try {
      var shownOk = false;
      final ad = await _sdk
          .loadInterstitialAd(onAdDisplayed: () => shownOk = true, onAdHidden: end, onAdNotDisplayed: end)
          .timeout(Duration(seconds: 8));
      final shown = await ad.show();
      if (!shown) return false;
      await done.future.timeout(Duration(minutes: 2), onTimeout: () {});
      return shown || shownOk;
    } catch (e) {
      Analytics.log('ad_err', {'k': 'plein', 'e': e.toString()});
      return false;
    }
  }
}
