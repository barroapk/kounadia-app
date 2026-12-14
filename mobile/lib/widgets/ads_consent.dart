import 'package:flutter/material.dart';
import '../l10n/tr.dart';
import '../screens/account_screen.dart';
import '../services/ads.dart';
import 'forecast_card.dart' show K;

/// Choix du mode : gratuit avec publicités, ou Premium sans publicité.
/// true = mode gratuit accepté. Refus : ouvre l'abonnement Premium.
Future<bool> askAdsConsent(BuildContext context) async {
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isDismissible: false,
    enableDrag: false,
    isScrollControlled: true,
    backgroundColor: K.card,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(22, 22, 22, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Icon(Icons.card_giftcard_rounded, size: 44, color: Color(0xFF4F46E5)),
          SizedBox(height: 10),
          T('KOUNADIA est gratuit grâce à la publicité',
              textAlign: TextAlign.center, style: TextStyle(color: K.text, fontSize: 19, fontWeight: FontWeight.w900)),
          SizedBox(height: 10),
          T("En mode gratuit, une courte publicité s'affiche pour ouvrir les coupons gratuits et les infos des matchs. "
              "Notre partenaire publicitaire peut utiliser des informations techniques de ton téléphone pour choisir les publicités "
              "(détails dans Confidentialité).",
              textAlign: TextAlign.center, style: TextStyle(color: K.muted, fontSize: 13.5, height: 1.35)),
          SizedBox(height: 18),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Color(0xFF4F46E5),
              minimumSize: Size.fromHeight(52),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: T('Accepter · mode gratuit', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5)),
          ),
          SizedBox(height: 8),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: Size.fromHeight(50),
              side: BorderSide(color: Color(0xFFD4A017)),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: () => Navigator.pop(ctx, false),
            icon: Icon(Icons.workspace_premium_rounded, color: Color(0xFFD4A017)),
            label: T('Refuser · passer Premium sans pub', style: TextStyle(color: K.text, fontWeight: FontWeight.w800)),
          ),
        ]),
      ),
    ),
  );
  await Ads.setConsent(ok == true);
  if (ok != true && context.mounted) {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => AccountScreen()));
  }
  return ok == true;
}

/// Avant d'ouvrir les infos d'un match : mode gratuit accepté puis pub (au plus toutes les 2 minutes).
/// false : l'utilisateur a refusé le mode gratuit (il est envoyé vers Premium).
Future<bool> adGate(BuildContext context) async {
  if (Ads.enabled && Ads.consent != true) {
    if (!await askAdsConsent(context)) return false;
  }
  await Ads.gate();
  return context.mounted;
}
