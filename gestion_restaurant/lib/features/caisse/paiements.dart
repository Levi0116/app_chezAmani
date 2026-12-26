import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/paiements.dart';
import '../../models/modeles.dart';
import '../../state/providers.dart';
import '../../theme/animated_widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/identite.dart';
import '../../widgets/commun.dart';

/// Icône d'un moyen de paiement.
IconData iconeMode(ModePaiement m) => switch (m) {
  ModePaiement.especes => Icons.payments_rounded,
  ModePaiement.carte => Icons.credit_card_rounded,
  _ => Icons.phone_iphone_rounded,
};

/// Couleur d'un moyen de paiement (repère visuel, identique partout).
Color couleurMode(ModePaiement m) => switch (m) {
  ModePaiement.especes => const Color(0xFF2E7D32),
  ModePaiement.wave => const Color(0xFF0288D1),
  ModePaiement.orangeMoney => const Color(0xFFE65100),
  ModePaiement.moovMoney => const Color(0xFF3949AB),
  ModePaiement.carte => const Color(0xFF546E7A),
};

enum _Periode {
  aujourdhui('Aujourd’hui'),
  hier('Hier'),
  semaine('7 derniers jours'),
  mois('Ce mois');

  final String libelle;
  const _Periode(this.libelle);

  (DateTime, DateTime?) bornes(DateTime maintenant) {
    final jour = debutJour(maintenant);
    return switch (this) {
      _Periode.aujourdhui => (jour, null),
      _Periode.hier => (jour.subtract(const Duration(days: 1)), jour),
      _Periode.semaine => (jour.subtract(const Duration(days: 6)), null),
      _Periode.mois => (DateTime(jour.year, jour.month), null),
    };
  }
}

/// Historique des paiements (factures et remboursements d'ardoises), avec le
/// total de chaque moyen de paiement et un filtre par moyen.
class VuePaiements extends ConsumerStatefulWidget {
  const VuePaiements({super.key});
  @override
  ConsumerState<VuePaiements> createState() => _VuePaiementsState();
}

class _VuePaiementsState extends ConsumerState<VuePaiements> {
  _Periode _periode = _Periode.aujourdhui;
  ModePaiement? _mode;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final (debut, fin) = _periode.bornes(DateTime.now());
    final async = ref.watch(encaissementsDepuisProvider(debut));
    // Les anciens paiements ne notaient pas la table : on la lit sur la facture.
    final tables = {
      for (final f
          in ref.watch(facturesDepuisProvider(debut.subtract(const Duration(days: 1)))).value ?? const <Facture>[])
        f.id: f.numeroTable,
    };
    return async.when(
      loading: () => const Chargement(),
      error: (e, _) => Chargement(erreur: e),
      data: (tous) {
        final periode = fin == null ? tous : tous.where((e) => e.date.isBefore(fin)).toList();
        final totaux = totauxParMode(periode);
        final visibles = _mode == null ? periode : periode.where((e) => e.mode == _mode).toList();
        final plusieursJours = _periode == _Periode.semaine || _periode == _Periode.mois;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final per in _Periode.values)
                  ChoiceChip(
                    label: Text(per.libelle),
                    selected: _periode == per,
                    onSelected: (_) => setState(() => _periode = per),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            _Synthese(totaux: totaux),
            const SizedBox(height: 16),
            Text('Filtrer par moyen de paiement', style: AppTypo.etiquette(p.texteSecondaire, taille: 13)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _FiltreMode(
                  texte: 'Tous · ${totaux.nombre}',
                  actif: _mode == null,
                  couleur: identite.secondaire,
                  onTap: () => setState(() => _mode = null),
                ),
                for (final t in totaux.modes)
                  if (t.nombre > 0 || _mode == t.mode)
                    _FiltreMode(
                      texte: '${t.mode.libelle} · ${t.nombre}',
                      icone: iconeMode(t.mode),
                      actif: _mode == t.mode,
                      couleur: couleurMode(t.mode),
                      onTap: () => setState(() => _mode = t.mode),
                    ),
              ],
            ),
            const SizedBox(height: 12),
            if (_mode != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  '${_mode!.libelle} : ${fcfa(totaux.de(_mode!).montant)} en ${totaux.de(_mode!).nombre} paiement(s)',
                  style: AppTypo.chiffres(AppTypo.etiquette(p.texte, taille: 15, poids: FontWeight.w700)),
                ),
              ),
            if (visibles.isEmpty)
              Padding(
                padding: const EdgeInsets.all(40),
                child: Center(
                  child: Text(
                    'Aucun paiement sur cette période',
                    style: AppTypo.etiquette(p.texteSecondaire, taille: 15),
                  ),
                ),
              )
            else
              for (final (i, e) in visibles.indexed)
                StaggeredEntrance(
                  key: ValueKey('enc-${e.id}'),
                  index: i,
                  child: _LignePaiement(
                    encaissement: e,
                    table: e.numeroTable.isNotEmpty ? e.numeroTable : (tables[e.idFacture] ?? ''),
                    avecDate: plusieursJours,
                  ),
                ),
          ],
        );
      },
    );
  }
}

/// Total général puis une carte par moyen de paiement utilisé.
class _Synthese extends StatelessWidget {
  final TotauxModes totaux;
  const _Synthese({required this.totaux});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final utilises = totaux.utilises;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(identite.arrondi),
        border: Border.all(color: p.bordure),
        boxShadow: AppOmbres.douce(p, force: 0.6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('Total encaissé', style: AppTypo.etiquette(p.texteSecondaire, taille: 14))),
              SmoothCounterText(totaux.total, style: AppTypo.montant(p.texte, taille: 24)),
            ],
          ),
          Text('${totaux.nombre} paiement(s)', style: AppTypo.chiffres(AppTypo.etiquette(p.texteDiscret, taille: 12))),
          if (utilises.isNotEmpty) ...[
            const SizedBox(height: 14),
            for (final t in utilises) _BarreMode(total: t, part: totaux.part(t)),
          ],
        ],
      ),
    );
  }
}

class _BarreMode extends StatelessWidget {
  final TotalMode total;
  final double part;
  const _BarreMode({required this.total, required this.part});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final c = couleurMode(total.mode);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: [
          Row(
            children: [
              Icon(iconeMode(total.mode), size: 20, color: c),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${total.mode.libelle} · ${total.nombre}',
                  style: AppTypo.etiquette(p.texte, taille: 14, poids: FontWeight.w600),
                ),
              ),
              Text('${(part * 100).round()} %', style: AppTypo.chiffres(AppTypo.etiquette(p.texteDiscret, taille: 12))),
              const SizedBox(width: 10),
              Text(fcfa(total.montant), style: AppTypo.montant(p.texte, taille: 15, poids: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: part,
              minHeight: 8,
              color: c,
              backgroundColor: c.withValues(alpha: 0.12),
            ),
          ),
        ],
      ),
    );
  }
}

class _FiltreMode extends StatelessWidget {
  final String texte;
  final IconData? icone;
  final bool actif;
  final Color couleur;
  final VoidCallback onTap;
  const _FiltreMode({required this.texte, this.icone, required this.actif, required this.couleur, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final fg = actif ? Colors.white : p.texte;
    return Semantics(
      button: true,
      selected: actif,
      label: texte,
      excludeSemantics: true,
      child: BouncyTapWrapper(
        onTap: onTap,
        child: AnimatedContainer(
          duration: duree(context, 240),
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: actif ? couleur : p.surface,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: actif ? couleur : p.bordure),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icone != null) ...[
                Icon(icone, size: 18, color: actif ? Colors.white : couleur),
                const SizedBox(width: 6),
              ],
              Text(texte, style: AppTypo.chiffres(AppTypo.etiquette(fg, taille: 14, poids: FontWeight.w700))),
            ],
          ),
        ),
      ),
    );
  }
}

class _LignePaiement extends StatelessWidget {
  final Encaissement encaissement;
  final String table;
  final bool avecDate;
  const _LignePaiement({required this.encaissement, required this.table, required this.avecDate});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final e = encaissement;
    final c = couleurMode(e.mode);
    final details = [
      avecDate ? dateHeure(e.date) : heure(e.date),
      if (table.isNotEmpty) table.toLowerCase().startsWith('table') ? table : 'Table $table',
      if (e.caissier.isNotEmpty) e.caissier,
    ].join(' · ');
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(identite.arrondi * 0.8),
        border: Border.all(color: p.bordure),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
            child: Icon(iconeMode(e.mode), color: c, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(e.objet, style: AppTypo.chiffres(AppTypo.etiquette(p.texte, taille: 14, poids: FontWeight.w700))),
                Text(details, style: AppTypo.chiffres(AppTypo.etiquette(p.texteSecondaire, taille: 12))),
                if (e.reference.isNotEmpty)
                  Text('Réf. ${e.reference}', style: AppTypo.chiffres(AppTypo.etiquette(p.texteDiscret, taille: 12))),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(fcfa(e.montant), style: AppTypo.montant(p.texte, taille: 16, poids: FontWeight.w700)),
              const SizedBox(height: 4),
              Pastille(e.mode.libelle, c),
            ],
          ),
        ],
      ),
    );
  }
}
