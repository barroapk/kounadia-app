import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/coupon.dart' show Coupon, Leg;
import '../../widgets/coupon_receipt.dart' show shareCoupon;
import '../../l10n/tr.dart';
import '../../models/v2.dart';
import '../../widgets/ads_consent.dart';
import '../../services/analytics.dart';
import '../../services/codes.dart';
import '../../services/logo_cache.dart';
import '../../widgets/forecast_card.dart' show K, hm, two;
import '../../widgets/jersey.dart';
import '../account_screen.dart';

/// Coupon du jour → coupon partageable en image (même reçu que « Créer coupon »).
Coupon v2ToCoupon(V2Coupon c) => Coupon(DateTime.now(), [
      for (final l in c.legs)
        Leg(
          matchId: l.ptId ?? 0,
          home: l.home,
          away: l.away,
          league: l.leagueLabel,
          flag: l.flag ?? '',
          pick: l.mk,
          odd: l.odd,
          prob: l.p.round(),
          date: l.date,
          txt: l.label,
          est: l.est,
          result: l.r ?? 'pending',
          score: l.score,
        ),
    ]);

/// Prochains coupons : compte à rebours jusqu'à 05:00 (heure de calcul du moteur).
class V2NextCountdown extends StatefulWidget {
  V2NextCountdown({super.key});
  @override
  State<V2NextCountdown> createState() => _V2NextCountdownState();
}

class _V2NextCountdownState extends State<V2NextCountdown> {
  Timer? _t;
  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now().toUtc();
    var next = DateTime.utc(now.year, now.month, now.day, 5, 10);
    if (!now.isBefore(next)) next = next.add(Duration(days: 1));
    final left = next.difference(now);
    String two(int n) => n.toString().padLeft(2, '0');
    final txt = '${two(left.inHours)}:${two(left.inMinutes % 60)}:${two(left.inSeconds % 60)}';
    final p = 1 - left.inSeconds / 86400;
    return Container(
      margin: EdgeInsets.only(bottom: 14),
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [Color(0xFF4F46E5), Color(0xFF7C3AED)], begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(children: [
        SizedBox(
          width: 58,
          height: 58,
          child: Stack(alignment: Alignment.center, children: [
            CircularProgressIndicator(value: p.clamp(0.0, 1.0), strokeWidth: 5, color: Colors.white, backgroundColor: Color(0x33FFFFFF)),
            Icon(Icons.confirmation_number_rounded, color: Colors.white, size: 24),
          ]),
        ),
        SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            T('Nouveaux coupons dans', style: TextStyle(color: Color(0xDDFFFFFF), fontSize: 13, fontWeight: FontWeight.w700)),
            SizedBox(height: 2),
            Text(txt, style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900, fontFeatures: [FontFeature.tabularFigures()])),
          ]),
        ),
      ]),
    );
  }
}

String v2Num(double v, [int dec = 2]) => v.toStringAsFixed(dec).replaceAll('.', ',');
String v2Pct(double v) => '${v.round()} %';

Color v2Color(String? r) => r == 'won'
    ? K.green
    : r == 'lost'
        ? K.red
        : r == 'live'
            ? K.amber
            : r == 'void'
                ? K.muted
                : K.pending;

Widget v2ResultBadge(String? r, {double size = 12, bool solid = false}) {
  if (r == null) return SizedBox.shrink();
  final (txt, icon) = switch (r) {
    'won' => ('Gagné', Icons.check_circle_rounded),
    'lost' => ('Perdu', Icons.cancel_rounded),
    'live' => ('En cours', Icons.play_circle_fill_rounded),
    _ => ('Annulé', Icons.remove_circle_rounded),
  };
  final c = v2Color(r);
  // solid : pastille pleine (texte blanc), lisible sur un en-tête coloré.
  final fg = solid ? Colors.white : c;
  return Container(
    padding: EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: solid ? c : c.withAlpha(36),
      borderRadius: BorderRadius.circular(20),
      border: solid ? Border.all(color: Colors.white.withAlpha(150), width: 1.2) : null,
    ),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, color: fg, size: size + 2),
      SizedBox(width: 4),
      T(txt, style: TextStyle(color: fg, fontSize: size, fontWeight: FontWeight.w900)),
    ]),
  );
}

/// Ligne « Résultats d'hier · Historique › » (sans statistiques de la semaine).
Widget v2WeekLine((int, int) week, {VoidCallback? onHistory}) {
  return InkWell(
    onTap: onHistory,
    child: Padding(
      padding: EdgeInsets.fromLTRB(12, 10, 8, 10),
      child: Row(children: [
        Icon(Icons.calendar_month_rounded, color: K.indigoText, size: 16),
        SizedBox(width: 7),
        T("Résultats d'hier", style: TextStyle(color: K.muted, fontSize: 12.5, fontWeight: FontWeight.w600)),
        Spacer(),
        if (onHistory != null) ...[
          T('Historique', style: TextStyle(color: K.indigoText, fontSize: 12.5, fontWeight: FontWeight.w800)),
          Icon(Icons.chevron_right_rounded, color: K.indigoText, size: 18),
        ],
      ]),
    ),
  );
}

/// Drapeau du championnat.
Widget v2Flag(String? url) => url == null || url.isEmpty
    ? Icon(Icons.emoji_events_outlined, color: K.amber, size: 15)
    : ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: CachedNetworkImage(
            imageUrl: url, width: 18, height: 13, fit: BoxFit.cover, errorWidget: (_, __, ___) => SizedBox(width: 18)),
      );

/// En-tête de championnat (comme l'onglet Matchs).
Widget v2LeagueHead(V2Leg l, {bool live = false}) => Padding(
      padding: EdgeInsets.fromLTRB(14, 12, 12, 6),
      child: Row(children: [
        v2Flag(l.flag),
        SizedBox(width: 10),
        Expanded(
          child: T(l.leagueLabel.isEmpty ? 'Football' : l.leagueLabel,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: K.text, fontSize: 13.5, fontWeight: FontWeight.w800)),
        ),
        if (live)
          Container(
            padding: EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(color: K.red.withAlpha(36), borderRadius: BorderRadius.circular(8)),
            child: T('LIVE', style: TextStyle(color: K.red, fontSize: 10.5, fontWeight: FontWeight.w900, letterSpacing: 0.6)),
          ),
      ]),
    );

/// Groupe de cartes d'un même championnat.
class V2Group extends StatelessWidget {
  final List<V2Leg> legs;
  final Set<String>? favs;
  final void Function(V2Leg)? onStar;
  V2Group(this.legs, {super.key, this.favs, this.onStar});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: EdgeInsets.only(bottom: 14),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: K.card,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: Colors.black.withAlpha(K.dark ? 40 : 14), blurRadius: 14, offset: Offset(0, 4))],
      ),
      child: Column(children: [
        v2LeagueHead(legs.first, live: legs.any((l) => l.r == 'live' && !l.stale)),
        for (var i = 0; i < legs.length; i++) ...[
          if (i > 0) Container(height: 1, margin: EdgeInsets.only(left: 58), color: K.border.withAlpha(140)),
          V2MatchRow(legs[i], fav: favs?.contains(legs[i].key), onStar: onStar),
        ],
      ]),
    );
  }
}

/// Regroupe des événements par championnat (dans l'ordre des heures).
List<Widget> v2Groups(List<V2Leg> legs, {Set<String>? favs, void Function(V2Leg)? onStar}) {
  final sorted = [...legs]..sort((a, b) => (a.date ?? DateTime(2100)).compareTo(b.date ?? DateTime(2100)));
  final groups = <String, List<V2Leg>>{};
  for (final l in sorted) {
    groups.putIfAbsent(l.leagueLabel, () => []).add(l);
  }
  return [for (final g in groups.values) V2Group(g, favs: favs, onStar: onStar)];
}

/// Carte d'un match avec son pari : logos, heure ou minute, score (ou statistique), code du pari, confiance, cote.
class V2MatchRow extends StatelessWidget {
  final V2Leg leg;
  final bool showLeague;
  final bool? fav;
  final void Function(V2Leg)? onStar;
  V2MatchRow(this.leg, {super.key, this.showLeague = false, this.fav, this.onStar});

  (int?, int?) _nums() {
    final pair = leg.statPair;
    if (pair != null) return (pair[0], pair[1]);
    final m = RegExp(r'(\d+)\s*-\s*(\d+)').firstMatch(leg.score ?? '');
    return m == null ? (null, null) : (int.parse(m[1]!), int.parse(m[2]!));
  }

  Widget _team(String name, String? logo, int? n, bool win) => Row(children: [
        TeamCrest(name: name, logo: logo ?? LogoCache.get(name), size: 20),
        SizedBox(width: 9),
        Expanded(
          child: Text(name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: K.text, fontSize: 14, fontWeight: win ? FontWeight.w900 : FontWeight.w600)),
        ),
        if (n != null) ...[
          SizedBox(width: 6),
          Text('$n', style: TextStyle(color: K.text, fontSize: 15, fontWeight: FontWeight.w900)),
        ],
      ]);

  @override
  Widget build(BuildContext context) {
    final l = leg;
    final c = v2Color(l.r);
    final (h, a) = _nums();
    final done = l.r == 'won' || l.r == 'lost' || l.r == 'void';
    Widget time;
    if (done) {
      time = Icon(l.r == 'won' ? Icons.check_circle_rounded : l.r == 'lost' ? Icons.cancel_rounded : Icons.remove_circle_rounded,
          color: c, size: 20);
    } else if (l.stale) {
      time = Text(tr('Rep.'), textAlign: TextAlign.center, style: TextStyle(color: K.amber, fontSize: 12, fontWeight: FontWeight.w900));
    } else if (l.r == 'live') {
      time = Container(
        padding: EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(color: K.red.withAlpha(34), borderRadius: BorderRadius.circular(8)),
        child: Text(l.minute ?? 'Live', textAlign: TextAlign.center, style: TextStyle(color: K.red, fontSize: 12, fontWeight: FontWeight.w900)),
      );
    } else {
      // Match d'un autre jour (Grands matchs : demain) : le jour au-dessus de l'heure.
      final d = l.date;
      final now = DateTime.now();
      final other = d != null && (d.year != now.year || d.month != now.month || d.day != now.day);
      final t = Text(d == null ? '--:--' : hm(d), style: TextStyle(color: K.text, fontSize: 12.5, fontWeight: FontWeight.w800));
      time = !other
          ? t
          : Column(mainAxisSize: MainAxisSize.min, children: [
              Text(d.difference(DateTime(now.year, now.month, now.day)).inDays == 1 ? tr('Demain') : '${two(d.day)}/${two(d.month)}',
                  style: TextStyle(color: K.amber, fontSize: 10.5, fontWeight: FontWeight.w800)),
              t,
            ]);
    }
    final pair = l.statPair;
    final String? statLine = pair != null && pair[0] != null && pair[1] != null
        ? '${tr(l.statName!)} : ${pair[0]! + pair[1]!}'
        : (l.fam == 'mt' && l.h1 != null ? '${tr('Mi-temps')} : ${l.h1![0]}-${l.h1![1]}' : null);
    return InkWell(
      onTap: () => showV2Why(context, l),
      child: Container(
        color: l.r == 'live' && !l.stale ? Color(0x0FEF4444) : null,
        padding: EdgeInsets.fromLTRB(8, 10, 12, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (showLeague)
            Padding(
              padding: EdgeInsets.only(left: 42, bottom: 4),
              child: Row(children: [
                v2Flag(l.flag),
                SizedBox(width: 6),
                Expanded(
                  child: T(l.leagueLabel,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: K.muted, fontSize: 12, fontWeight: FontWeight.w700)),
                ),
              ]),
            ),
          Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            SizedBox(width: 46, child: Center(child: time)),
            SizedBox(width: 4),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _team(l.home, l.hl, h, h != null && a != null && h > a && pair == null),
                SizedBox(height: 7),
                _team(l.away, l.al, a, h != null && a != null && a > h && pair == null),
                if (statLine != null) ...[
                  SizedBox(height: 5),
                  Text(statLine, style: TextStyle(color: K.muted, fontSize: 12, fontWeight: FontWeight.w700)),
                ],
              ]),
            ),
            SizedBox(width: 10),
            SizedBox(
              width: 104,
              child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  if (l.code.isNotEmpty)
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(color: c.withAlpha(40), borderRadius: BorderRadius.circular(6)),
                      child: Text(l.code, style: TextStyle(color: c, fontSize: 13, fontWeight: FontWeight.w900)),
                    ),
                  if (onStar != null) ...[
                    SizedBox(width: 4),
                    // Étoile bien visible : touche pour suivre ce pari dans « Mes favoris ».
                    InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => onStar!(l),
                      child: Padding(
                        padding: EdgeInsets.all(2),
                        child: Icon(fav == true ? Icons.star_rounded : Icons.star_border_rounded, color: K.amber, size: 23),
                      ),
                    ),
                  ],
                ]),
                SizedBox(height: 4),
                T(l.label,
                    textAlign: TextAlign.right,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c, fontSize: 11.5, fontWeight: FontWeight.w800, height: 1.15)),
                SizedBox(height: 2),
                Text('${v2Pct(l.p)} · ${l.est ? '≈' : '@'}${v2Num(l.odd)}',
                    style: TextStyle(color: K.muted, fontSize: 11, fontWeight: FontWeight.w700)),
                if (l.ex) ...[
                  SizedBox(height: 4),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(color: K.green.withAlpha(36), borderRadius: BorderRadius.circular(6)),
                    child: T('✓ Expert', style: TextStyle(color: K.green, fontSize: 11, fontWeight: FontWeight.w900)),
                  ),
                ],
              ]),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// Aucune source nommée dans les explications (anciennes journées comprises).
String v2CleanWhy(String w) => w
    .replaceAll("PrimaTips est d'accord", "Une 2e analyse indépendante est d'accord")
    .replaceAll('Nos analystes Expert', 'Nos analystes');

/// « Pourquoi ce choix » : en bref, en français facile, avec les données visibles.
Future<void> showV2Why(BuildContext context, V2Leg l) async {
  if (await adGate(context) && context.mounted) _showV2Why(context, l);
}

void _showV2Why(BuildContext context, V2Leg l) {
  final c = v2Color(l.r);
  final rows = <(String, String)>[
    if (l.score != null) ('Score', l.score!.replaceAll('-', ' - ')),
    if (l.h1 != null) ('Mi-temps', '${l.h1![0]} - ${l.h1![1]}'),
    for (final e in const [('c', 'Corners'), ('f', 'Fautes'), ('s', 'Tirs'), ('t', 'Tirs cadrés')])
      if (l.st[e.$1] != null && l.st[e.$1]![0] != null && l.st[e.$1]![1] != null)
        (e.$2, '${l.st[e.$1]![0]} - ${l.st[e.$1]![1]}'),
  ];
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: K.card,
    showDragHandle: true,
    isScrollControlled: true,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(18, 0, 18, 18),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            v2Flag(l.flag),
            SizedBox(width: 8),
            Expanded(child: T(l.leagueLabel, style: TextStyle(color: K.muted, fontSize: 12.5, fontWeight: FontWeight.w700))),
            if (l.date != null) Text(hm(l.date!), style: TextStyle(color: K.muted, fontSize: 12.5)),
          ]),
          SizedBox(height: 10),
          Text('${l.home} - ${l.away}', style: TextStyle(color: K.text, fontSize: 17, fontWeight: FontWeight.w900)),
          SizedBox(height: 12),
          Container(
            padding: EdgeInsets.all(12),
            decoration: BoxDecoration(color: c.withAlpha(30), borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              if (l.code.isNotEmpty) ...[
                Text(l.code, style: TextStyle(color: c, fontSize: 20, fontWeight: FontWeight.w900)),
                SizedBox(width: 10),
              ],
              Expanded(child: T(l.label, style: TextStyle(color: K.text, fontSize: 14.5, fontWeight: FontWeight.w800))),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(v2Pct(l.p), style: TextStyle(color: c, fontSize: 18, fontWeight: FontWeight.w900)),
                Text('${l.est ? '≈' : '@'} ${v2Num(l.odd)}', style: TextStyle(color: K.muted, fontSize: 12.5, fontWeight: FontWeight.w700)),
              ]),
            ]),
          ),
          if (l.r != null) ...[SizedBox(height: 10), v2ResultBadge(l.r)],
          if (rows.isNotEmpty) ...[
            SizedBox(height: 14),
            for (final (k, v) in rows)
              Padding(
                padding: EdgeInsets.symmetric(vertical: 3),
                child: Row(children: [
                  Expanded(child: T(k, style: TextStyle(color: K.muted, fontSize: 13.5))),
                  Text(v, style: TextStyle(color: K.text, fontSize: 14, fontWeight: FontWeight.w800)),
                ]),
              ),
          ],
          if (l.kpi.isNotEmpty) ...[
            SizedBox(height: 18),
            _V2Proofs(l),
          ] else if (l.why.isNotEmpty) ...[
            SizedBox(height: 14),
            T('Pourquoi ce choix', style: TextStyle(color: K.text, fontSize: 14.5, fontWeight: FontWeight.w900)),
            SizedBox(height: 6),
            for (final w in l.why)
              Padding(
                padding: EdgeInsets.only(top: 5),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(padding: EdgeInsets.only(top: 6), child: Icon(Icons.circle, size: 6, color: K.indigoText)),
                  SizedBox(width: 8),
                  Expanded(child: Text(v2CleanWhy(w), style: TextStyle(color: K.text, fontSize: 13.5, height: 1.4))),
                ]),
              ),
          ],
          SizedBox(height: 14),
          Center(child: T('18+ · Aucun gain garanti', style: TextStyle(color: K.muted, fontSize: 11))),
        ]),
      ),
    ),
  );
}

/// « Pourquoi ce choix » : les preuves chiffrées en tuiles (valeur en grand, titre, précision).
class _V2Proofs extends StatelessWidget {
  final V2Leg l;
  const _V2Proofs(this.l);

  static IconData _icon(String k) => switch (k) {
        'study' => Icons.insights_rounded,
        'pin' => Icons.account_balance_rounded,
        'mkt' => Icons.show_chart_rounded,
        'kd' => Icons.verified_rounded,
        'abs' => Icons.healing_rounded,
        'xg' => Icons.sports_soccer_rounded,
        'teams' => Icons.groups_rounded,
        'form' => Icons.trending_up_rounded,
        'pos' => Icons.leaderboard_rounded,
        'pp' => Icons.fact_check_rounded,
        'h2h' => Icons.compare_arrows_rounded,
        'fact' => Icons.bolt_rounded,
        'draw' => Icons.balance_rounded,
        _ => Icons.bar_chart_rounded,
      };

  Widget _form(String f) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (final c in f.split(''))
          Container(
            width: 17,
            height: 17,
            margin: EdgeInsets.only(right: 3),
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color: c == 'V' ? K.green : c == 'D' ? K.red : K.muted.withAlpha(150), borderRadius: BorderRadius.circular(5)),
            child: Text(c, style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900)),
          ),
      ]);

  Widget _tile(V2Kpi x, double w) {
    final c = x.ok ? K.indigoText : K.amber;
    return Container(
      width: w,
      padding: EdgeInsets.fromLTRB(12, 11, 12, 11),
      decoration: BoxDecoration(
        color: K.bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: x.ok ? K.border : K.amber.withAlpha(110)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(color: c.withAlpha(34), shape: BoxShape.circle),
            child: Icon(_icon(x.k), size: 15, color: c),
          ),
          SizedBox(width: 7),
          Expanded(
            child: Text(x.t, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(color: K.muted, fontSize: 11.5, fontWeight: FontWeight.w800)),
          ),
        ]),
        SizedBox(height: 8),
        if (x.k == 'form') ...[
          _form(x.h),
          SizedBox(height: 4),
          _form(x.a),
        ] else
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(x.v, style: TextStyle(color: K.text, fontSize: 21, fontWeight: FontWeight.w900, height: 1.05)),
          ),
        if (x.s.isNotEmpty) ...[
          SizedBox(height: 4),
          Text(x.s, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: K.muted, fontSize: 11)),
        ],
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ok = l.kpi.where((x) => x.ok).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: T('Pourquoi ce choix', style: TextStyle(color: K.text, fontSize: 16, fontWeight: FontWeight.w900))),
        Container(
          padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(color: K.green.withAlpha(30), borderRadius: BorderRadius.circular(20)),
          child: Text('$ok/${l.kpi.length} ${tr('preuves favorables')}',
              style: TextStyle(color: K.green, fontSize: 12, fontWeight: FontWeight.w800)),
        ),
      ]),
      SizedBox(height: 12),
      LayoutBuilder(builder: (_, box) {
        final w = (box.maxWidth - 10) / 2;
        return Wrap(spacing: 10, runSpacing: 10, children: [
          for (var i = 0; i < l.kpi.length; i++)
            _tile(l.kpi[i], i == l.kpi.length - 1 && l.kpi.length.isOdd ? box.maxWidth : w),
        ]);
      }),
      if (l.ex) ...[
        SizedBox(height: 10),
        Row(children: [
          Icon(Icons.check_circle_rounded, color: K.green, size: 16),
          SizedBox(width: 6),
          T('Choisi aussi par nos analystes', style: TextStyle(color: K.green, fontSize: 12.5, fontWeight: FontWeight.w800)),
        ]),
      ],
    ]);
  }
}

/// Carte d'un coupon : titre, cote totale, résultat, matchs (chacun avec son championnat), bilan de la semaine.
class V2CouponCard extends StatelessWidget {
  final String title;
  final V2Coupon? coupon;
  final (int, int)? week;
  final VoidCallback? onHistory;
  final Color accent;
  // Code 1xBet du coupon (saisi dans KOUNADIA Admin) : clé du coupon et jour.
  final String? codeKey;
  final String? codeDay;
  V2CouponCard(
      {super.key,
      required this.title,
      required this.coupon,
      this.week,
      this.onHistory,
      this.accent = const Color(0xFF4F46E5),
      this.codeKey,
      this.codeDay});

  @override
  Widget build(BuildContext context) {
    final c = coupon;
    final n = c == null ? 0 : (c.locked ? c.n : c.legs.length);
    return Container(
      margin: EdgeInsets.only(bottom: 18),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: K.card,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [BoxShadow(color: accent.withAlpha(K.dark ? 50 : 40), blurRadius: 18, offset: Offset(0, 6))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // En-tête coloré : titre, grande cote, nombre de matchs, résultat et partage.
        Container(
          padding: EdgeInsets.fromLTRB(18, 16, 6, 16),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [accent, Color.lerp(accent, Colors.black, 0.28)!], begin: Alignment.topLeft, end: Alignment.bottomRight),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                T(title.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Colors.white.withAlpha(220), fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 1.1)),
                if (c != null) ...[
                  SizedBox(height: 6),
                  Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                    Text('@${v2Num(c.odd)}', style: TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900, height: 1)),
                    SizedBox(width: 10),
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(color: Colors.white.withAlpha(46), borderRadius: BorderRadius.circular(10)),
                      child: Text('$n ${tr(n > 1 ? 'matchs' : 'match')}',
                          style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                    ),
                    // Coupon VIP verrouillé (non-abonné) : jamais de résultat gagné/perdu.
                    if (c.r != null && !c.locked) ...[SizedBox(width: 8), v2ResultBadge(c.r, solid: true)],
                  ]),
                ],
              ]),
            ),
            if (c != null && c.locked)
              Padding(padding: EdgeInsets.only(right: 8), child: Icon(Icons.lock_rounded, color: Colors.white, size: 26))
            else if (c != null && c.legs.isNotEmpty)
              IconButton(
                tooltip: tr('Partager'),
                icon: Icon(Icons.ios_share_rounded, color: Colors.white, size: 23),
                onPressed: () => shareCoupon(context, v2ToCoupon(c)),
              ),
          ]),
        ),
        if (c == null)
          Padding(
            padding: EdgeInsets.all(18),
            child: T("Pas de coupon pour cette cote aujourd'hui.", style: TextStyle(color: K.muted, fontSize: 13.5)),
          )
        else if (c.locked)
          _locked(context, c)
        else ...[
          SizedBox(height: 4),
          for (var i = 0; i < c.legs.length; i++) ...[
            if (i > 0) Container(height: 1, margin: EdgeInsets.symmetric(horizontal: 14), color: K.border.withAlpha(150)),
            V2MatchRow(c.legs[i], showLeague: true),
          ],
          SizedBox(height: 4),
        ],
        // Code 1xBet : affiché sur le coupon du jour (avant, pendant et après les matchs).
        if (c != null && !c.locked && codeKey != null)
          ValueListenableBuilder<Map<String, String>>(
            valueListenable: Codes.data,
            builder: (_, __, ___) {
              final code = Codes.of(codeKey!, codeDay);
              if (code == null) return SizedBox.shrink();
              return V2CodeRow(code: code, kind: codeKey!);
            },
          ),
        if (week != null) ...[
          Container(height: 1, color: K.border.withAlpha(150)),
          v2WeekLine(week!, onHistory: onHistory),
        ],
      ]),
    );
  }

  // Coupon VIP pour un non-abonné : lignes floutées (aperçu) puis bouton or.
  Widget _locked(BuildContext context, V2Coupon c) => Padding(
        padding: EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < (c.n < 3 ? c.n : 3); i++)
            Container(
              height: 40,
              margin: EdgeInsets.only(bottom: 8),
              padding: EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(color: K.bg, borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                Container(width: 22, height: 22, decoration: BoxDecoration(color: K.border, shape: BoxShape.circle)),
                SizedBox(width: 10),
                Expanded(child: Container(height: 9, decoration: BoxDecoration(color: K.border, borderRadius: BorderRadius.circular(5)))),
                SizedBox(width: 30),
                Container(width: 34, height: 18, decoration: BoxDecoration(color: K.border, borderRadius: BorderRadius.circular(6))),
              ]),
            ),
          SizedBox(height: 6),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [Color(0xFFF5C542), Color(0xFFD4A017)]),
              borderRadius: BorderRadius.circular(14),
              boxShadow: [BoxShadow(color: Color(0x55D4A017), blurRadius: 12, offset: Offset(0, 4))],
            ),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                foregroundColor: Colors.black,
                minimumSize: Size.fromHeight(50),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AccountScreen())),
              icon: Icon(Icons.workspace_premium_rounded),
              label: T('Débloquer avec Premium', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
            ),
          ),
        ]),
      );
}

/// Code 1xBet d'un coupon : l'utilisateur le copie puis le charge dans 1xBet (Coupon › Charger).
class V2CodeRow extends StatelessWidget {
  final String code;
  final String kind;
  V2CodeRow({super.key, required this.code, required this.kind});

  static const _blue = Color(0xFF1A73E8);

  void _copy(BuildContext context) {
    Clipboard.setData(ClipboardData(text: code));
    Analytics.log('code_copy', {'k': kind});
    Analytics.log('code_copy_$kind');
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      duration: Duration(seconds: 5),
      content: T('Code $code copié. Dans 1xBet : Coupon › Charger un coupon, puis colle le code.'),
    ));
  }

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => _copy(context),
        child: Container(
          margin: EdgeInsets.fromLTRB(14, 4, 14, 14),
          decoration: BoxDecoration(color: _blue.withAlpha(24), borderRadius: BorderRadius.circular(16), border: Border.all(color: _blue.withAlpha(70))),
          padding: EdgeInsets.fromLTRB(14, 10, 10, 10),
          child: Row(children: [
            Icon(Icons.confirmation_number_rounded, color: _blue, size: 24),
            SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                T('Code coupon 1xBet', style: TextStyle(color: K.muted, fontSize: 11.5, fontWeight: FontWeight.w800)),
                SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(code,
                      style: TextStyle(color: K.text, fontSize: 19, fontWeight: FontWeight.w900, letterSpacing: 1.6, fontFamily: 'monospace')),
                ),
              ]),
            ),
            SizedBox(width: 8),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: _blue,
                foregroundColor: Colors.white,
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.symmetric(horizontal: 14),
              ),
              onPressed: () => _copy(context),
              icon: Icon(Icons.copy_rounded, size: 17),
              label: T('Copier', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
          ]),
        ),
      );
}

/// Message sans détail technique (connexion, données absentes…).
const kV2Unavailable = 'Les données ne sont pas disponibles pour le moment. Tire vers le bas pour réessayer.';


/// Coupon gratuit pour un non-abonné : cote et nombre de matchs visibles, matchs cachés jusqu'à la pub vidéo.
class V2AdLockedCard extends StatelessWidget {
  final String title;
  final V2Coupon coupon;
  final Color accent;
  final VoidCallback onOpen;
  V2AdLockedCard({super.key, required this.title, required this.coupon, required this.accent, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final n = coupon.legs.length;
    return Container(
      margin: EdgeInsets.only(bottom: 18),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: K.card,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [BoxShadow(color: accent.withAlpha(K.dark ? 50 : 40), blurRadius: 18, offset: Offset(0, 6))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: EdgeInsets.fromLTRB(18, 16, 16, 16),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [accent, Color.lerp(accent, Colors.black, 0.28)!], begin: Alignment.topLeft, end: Alignment.bottomRight),
          ),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                T(title.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Colors.white.withAlpha(220), fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 1.1)),
                SizedBox(height: 6),
                Row(children: [
                  Text('@${v2Num(coupon.odd)}', style: TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900, height: 1)),
                  SizedBox(width: 10),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(color: Colors.white.withAlpha(46), borderRadius: BorderRadius.circular(10)),
                    child: Text('$n ${tr(n > 1 ? 'matchs' : 'match')}', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                  ),
                  if (coupon.r != null) ...[SizedBox(width: 8), v2ResultBadge(coupon.r, solid: true)],
                ]),
              ]),
            ),
            Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 30),
          ]),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: Colors.white,
                minimumSize: Size.fromHeight(50),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: onOpen,
              icon: Icon(Icons.smart_display_rounded),
              label: T('Voir le coupon · 1 courte pub', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
            ),
            SizedBox(height: 6),
            TextButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AccountScreen())),
              icon: Icon(Icons.workspace_premium_rounded, color: Color(0xFFD4A017), size: 19),
              label: T('Sans publicité avec Premium', style: TextStyle(color: K.text, fontWeight: FontWeight.w800)),
            ),
          ]),
        ),
      ]),
    );
  }
}
