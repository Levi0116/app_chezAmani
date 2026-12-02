import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../models/modeles.dart';
import '../../services/impression/reglages_impression.dart';
import '../../state/providers.dart';
import '../../theme/animated_widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/identite.dart';
import '../../theme/motif.dart';
import '../../widgets/barre_etat.dart';
import '../../widgets/commun.dart';
import 'commun_caisse.dart';
import 'factures_ardoises.dart';
import 'journee_caisse.dart';
import 'tables_ouvertes.dart';

/// ============================================================================
///  CAISSE (section 3.2) — ambiance claire « crème Amani », poste fixe
/// ============================================================================
///
/// En-tête : logo, état de la journée et indicateurs en direct (encaissé,
/// en cours, additions en attente qui pulsent). Quatre sections : tables
/// ouvertes (ticket + encaissement), factures du jour, ardoises, journée
/// (ouverture / clôture avec comptage des billets).
class EcranCaisse extends ConsumerStatefulWidget {
  /// false quand l'écran est intégré dans l'espace administrateur.
  final bool avecBarre;
  const EcranCaisse({super.key, this.avecBarre = true});

  @override
  ConsumerState<EcranCaisse> createState() => _EcranCaisseState();
}

enum _Section { tables, factures, ardoises, journee }

class _EcranCaisseState extends ConsumerState<EcranCaisse> {
  _Section _section = _Section.tables;
  String? _selection;

  /// Additions déjà envoyées à l'imprimante depuis l'ouverture de l'écran
  /// (clé : session + heure de la demande), pour ne jamais imprimer deux fois
  /// la même pendant que la synchronisation se fait.
  final _additionsImprimees = <String>{};

  /// Additions en attente de confirmation (tablette / téléphone).
  final _aConfirmer = <SessionTable>[];
  bool _dialogueOuvert = false;

  @override
  void initState() {
    super.initState();
    // Charge les réglages de l'appareil (largeur du papier des tickets).
    ref.read(reglagesImpressionProvider);
    // Le poste de caisse imprime l'addition dès que la serveuse la demande
    // (pas l'écran caisse intégré dans l'espace administrateur).
    if (widget.avecBarre) {
      ref.listenManual(sessionsEnCoursProvider, (_, apres) {
        final sessions = apres.value;
        if (sessions != null) _imprimerAdditionsDemandees(sessions);
      }, fireImmediately: true);
    }
  }

  Future<void> _imprimerAdditionsDemandees(List<SessionTable> sessions) async {
    final mode = ref.read(reglagesImpressionProvider).mode;
    if (mode == ModeImpression.desactivee) return;
    for (final s in sessions) {
      if (s.statut != StatutSession.addition || s.additionImprimeeLe != null) continue;
      final cle = '${s.id}@${s.additionDemandeeLe?.millisecondsSinceEpoch}';
      if (!_additionsImprimees.add(cle)) continue;
      if (mode == ModeImpression.confirmation) {
        // Tablette / téléphone : pas d'impression silencieuse possible, la
        // fenêtre d'impression du système demande de toute façon un geste.
        _aConfirmer.add(s);
        continue;
      }
      try {
        final ok = await imprimerAddition(mounted ? context : null, ref, s);
        if (ok && mounted) {
          afficherMessage(context, 'Addition de la table ${s.numeroTable} imprimée');
        }
      } catch (_) {
        // Réessai possible avec le bouton « Imprimer l'addition ».
        _additionsImprimees.remove(cle);
      }
    }
    unawaited(_confirmerSuivante());
  }

  /// Une fenêtre à la fois : « Addition demandée — Table 3 · Imprimer ».
  Future<void> _confirmerSuivante() async {
    if (_dialogueOuvert || _aConfirmer.isEmpty || !mounted) return;
    _dialogueOuvert = true;
    final s = _aConfirmer.removeAt(0);
    final imprimerMaintenant = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final p = ctx.pal;
        return AlertDialog(
          icon: Icon(Icons.receipt_long_rounded, color: p.addition, size: 40),
          title: Text('Addition demandée · Table ${s.numeroTable}'),
          content: Text(
            '${s.nomServeuse} demande l’addition (${fcfa(s.total)}).',
            textAlign: TextAlign.center,
            style: AppTypo.etiquette(p.texteSecondaire, taille: 15),
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Plus tard')),
            FilledButton.icon(
              onPressed: () => Navigator.pop(ctx, true),
              icon: const Icon(Icons.print_rounded),
              label: const Text('Imprimer l’addition'),
            ),
          ],
        );
      },
    );
    if (imprimerMaintenant == true && mounted) {
      // Lancée depuis le geste de la caissière : accepté par tous les navigateurs.
      final frais = ref.read(sessionsEnCoursProvider).value?.where((x) => x.id == s.id).firstOrNull ?? s;
      await imprimerAddition(context, ref, frais);
    }
    _dialogueOuvert = false;
    unawaited(_confirmerSuivante());
  }

  @override
  Widget build(BuildContext context) {
    // Alerte sonore discrète quand une nouvelle addition est demandée.
    ref.listen(sessionsEnCoursProvider, (avant, apres) {
      int n(AsyncValue<List<SessionTable>>? v) =>
          v?.value?.where((s) => s.statut == StatutSession.addition).length ?? 0;
      if (n(apres) > n(avant)) {
        SystemSound.play(SystemSoundType.alert);
        HapticFeedback.mediumImpact();
      }
    });
    final p = context.pal;
    final corps = switch (_section) {
      _Section.tables => VueTablesOuvertes(selection: _selection, onSelection: (id) => setState(() => _selection = id)),
      _Section.factures => const VueFacturesDuJour(),
      _Section.ardoises => const VueArdoises(),
      _Section.journee => const VueJournee(),
    };
    return Theme(
      data: AppTheme.clair,
      child: Scaffold(
        backgroundColor: p.fond,
        body: SafeArea(
          child: Column(
            children: [
              _EnTeteCaisse(avecBarre: widget.avecBarre),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: _Selecteur(section: _section, onSection: (s) => setState(() => _section = s)),
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: duree(context, 280),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, a) => FadeTransition(
                    opacity: a,
                    child: SlideTransition(
                      position: Tween(begin: const Offset(0, 0.015), end: Offset.zero).animate(a),
                      child: child,
                    ),
                  ),
                  child: KeyedSubtree(key: ValueKey(_section), child: corps),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ================================================================= En-tête

class _EnTeteCaisse extends ConsumerWidget {
  final bool avecBarre;
  const _EnTeteCaisse({required this.avecBarre});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    final resto = ref.watch(restaurantProvider).value;
    final journee = ref.watch(journeeOuverteProvider).value;
    final sessions = ref.watch(sessionsEnCoursProvider).value ?? const <SessionTable>[];
    final e = ref.watch(utilisateurProvider);
    final enCours = sessions.fold(0, (s, x) => s + x.total);
    final attente = sessions.where((s) => s.statut != StatutSession.ouverte).length;
    final etroit = MediaQuery.sizeOf(context).width < 900;

    final indicateurs = Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        _Indicateur(
          icone: journee == null ? Icons.lock_rounded : Icons.savings_rounded,
          titre: journee == null ? 'Caisse fermée' : 'Encaissé',
          valeur: journee?.totalEncaisse,
          couleur: journee == null ? p.occupee : p.libre,
        ),
        _Indicateur(icone: Icons.table_restaurant_rounded, titre: 'En cours', valeur: enCours, couleur: p.texte),
        PulseGlow(
          active: attente > 0,
          couleur: p.addition,
          rayon: BorderRadius.circular(identite.arrondi),
          child: _Indicateur(
            icone: Icons.notifications_active_rounded,
            titre: 'À encaisser',
            nombre: attente,
            couleur: attente > 0 ? p.addition : p.texteDiscret,
            accent: attente > 0,
          ),
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (avecBarre) ...[
                Hero(
                  tag: 'logo',
                  child: LogoResto(nom: resto?.nom ?? '', taille: etroit ? 40 : 52),
                ),
                SizedBox(width: etroit ? 10 : 14),
              ],
              if (!avecBarre) const Spacer(),
              if (avecBarre)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Caisse',
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.fade,
                        style: AppTypo.marque(p.texte, taille: etroit ? 24 : 30),
                      ),
                      Text(
                        resto?.nom ?? '',
                        overflow: TextOverflow.ellipsis,
                        style: AppTypo.etiquette(p.texteSecondaire, taille: 14, poids: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
              if (!etroit) ...[indicateurs, const SizedBox(width: 14)],
              if (avecBarre) ...[
                IconButton(
                  tooltip: 'Imprimante de cet appareil',
                  visualDensity: etroit ? VisualDensity.compact : null,
                  onPressed: () => reglerImprimante(context, ref),
                  icon: Icon(Icons.print_rounded, color: p.texteSecondaire),
                ),
                const SizedBox(width: 4),
              ],
              if (avecBarre) IndicateurConnexion(compact: etroit),
              if (avecBarre && e != null) ...[const SizedBox(width: 10), _Utilisateur(nom: e.nom, compact: etroit)],
            ],
          ),
          if (etroit) ...[const SizedBox(height: 12), indicateurs],
        ],
      ),
    );
  }
}

class _Indicateur extends StatelessWidget {
  final IconData icone;
  final String titre;
  final int? valeur;
  final int? nombre;
  final Color couleur;
  final bool accent;
  const _Indicateur({
    required this.icone,
    required this.titre,
    required this.couleur,
    this.valeur,
    this.nombre,
    this.accent = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final style = AppTypo.montant(p.texte, taille: 17);
    return AnimatedContainer(
      duration: duree(context, 300),
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: accent ? Color.alphaBlend(couleur.withValues(alpha: 0.10), p.surface) : p.surface,
        borderRadius: BorderRadius.circular(identite.arrondi),
        border: Border.all(color: accent ? couleur.withValues(alpha: 0.5) : p.bordure),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icone, size: 20, color: couleur),
          const SizedBox(width: 10),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(titre, style: AppTypo.etiquette(p.texteSecondaire, taille: 12)),
              if (valeur != null)
                SmoothCounterText(valeur!, style: style)
              else if (nombre != null)
                SmoothCounterText.nombre(nombre!, style: style),
            ],
          ),
        ],
      ),
    );
  }
}

class _Utilisateur extends ConsumerWidget {
  final String nom;
  final bool compact;
  const _Utilisateur({required this.nom, this.compact = false});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    return Semantics(
      container: true,
      button: true,
      label: '$nom, changer d’utilisateur',
      excludeSemantics: true,
      child: BouncyTapWrapper(
        onTap: () {
          Navigator.of(context).popUntil((r) => r.isFirst);
          ref.read(utilisateurProvider.notifier).deconnecter();
        },
        child: Container(
          height: 52,
          padding: EdgeInsets.fromLTRB(6, 6, compact ? 10 : 14, 6),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: p.bordure),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 19,
                backgroundColor: identite.secondaire,
                child: Text(nom.characters.first, style: AppTypo.titre(Colors.white, taille: 15)),
              ),
              if (!compact) ...[
                const SizedBox(width: 8),
                Text(nom, style: AppTypo.etiquette(p.texte, taille: 15)),
              ],
              const SizedBox(width: 6),
              Icon(Icons.logout_rounded, size: 18, color: p.texteDiscret),
            ],
          ),
        ),
      ),
    );
  }
}

// ================================================================ Sections

/// Sections de la caisse, chacune avec son compteur.
class _Selecteur extends ConsumerWidget {
  final _Section section;
  final ValueChanged<_Section> onSection;
  const _Selecteur({required this.section, required this.onSection});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessions = ref.watch(sessionsEnCoursProvider).value ?? const <SessionTable>[];
    final factures = ref.watch(facturesDepuisProvider(debutJour())).value ?? const <Facture>[];
    final ardoises = (ref.watch(ardoisesProvider).value ?? const <Ardoise>[]).where((a) => a.montantDu > 0).length;
    final journeeOuverte = ref.watch(journeeOuverteProvider).value != null;
    return SelecteurSections<_Section>(
      valeur: section,
      onChange: onSection,
      items: [
        ItemSection(_Section.tables, Icons.table_restaurant_rounded, 'Tables', sessions.length),
        ItemSection(_Section.factures, Icons.receipt_long_rounded, 'Factures', factures.length),
        ItemSection(_Section.ardoises, Icons.menu_book_rounded, 'Ardoises', ardoises),
        ItemSection(_Section.journee, journeeOuverte ? Icons.lock_open_rounded : Icons.lock_rounded, 'Journée'),
      ],
    );
  }
}
