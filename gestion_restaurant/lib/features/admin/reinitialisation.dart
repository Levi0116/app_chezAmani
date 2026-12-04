import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../models/modeles.dart';
import '../../services/serveur_appareils.dart';
import '../../state/providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/commun.dart';
import '../../widgets/panneaux.dart';

/// Zone sensible : réinitialiser cet appareil (sa copie locale) ou toutes
/// les données du restaurant. Chaque action exige le code PIN ; la
/// réinitialisation du restaurant exige en plus l'administrateur connecté
/// en ligne et le mot EFFACER.
class PageReinitialisation extends ConsumerStatefulWidget {
  const PageReinitialisation({super.key});
  @override
  ConsumerState<PageReinitialisation> createState() => _PageReinitialisationState();
}

class _PageReinitialisationState extends ConsumerState<PageReinitialisation> {
  PorteeReinitialisation _portee = PorteeReinitialisation.activite;
  bool _stockAZero = false;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final db = ref.watch(dbProvider);
    final historique = ref.watch(reinitialisationsProvider).value ?? const <Reinitialisation>[];
    Widget texte(String t, {Color? couleur, double taille = 14, FontWeight poids = FontWeight.w500}) =>
        Text(t, style: AppTypo.etiquette(couleur ?? p.texteSecondaire, taille: taille, poids: poids));

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const EnTetePage(
          titre: 'Réinitialisation',
          description: 'Effacer la copie locale de cet appareil, ou effacer les données du restaurant sur toute la plateforme. '
              'Chaque action est protégée par votre code PIN.',
        ),
        PanneauCaisse(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const TitreSection(icone: Icons.info_outline_rounded, titre: 'Avant de commencer'),
              const SizedBox(height: 8),
              texte('1. Téléchargez le rapport complet PDF (menu Rapports) : il garde une trace de toutes les ventes.'),
              texte('2. Clôturez la journée de caisse et encaissez les tables ouvertes.'),
              texte('3. Vérifiez qu’internet fonctionne et que vous êtes connecté en administrateur.'),
              texte('4. Choisissez ci-dessous l’action, puis confirmez avec votre code PIN.'),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // ------------------------------------------------ Cet appareil
        PanneauCaisse(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const TitreSection(icone: Icons.phonelink_erase_rounded, titre: 'Réinitialiser cet appareil'),
              const SizedBox(height: 8),
              texte(
                'Efface uniquement les données gardées sur CET appareil, puis les retélécharge depuis le serveur. '
                'Rien n’est effacé sur la plateforme ni sur les autres appareils, et l’appareil reste lié. '
                'Utile si l’appareil affiche des informations anciennes ou incohérentes.',
              ),
              ValueListenableBuilder<int>(
                valueListenable: db.enAttente,
                builder: (_, n, _) => n == 0
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: texte(
                          '⚠ $n envoi(s) pas encore reçu(s) par le serveur seront perdus. Attendez le retour d’internet si possible.',
                          couleur: p.erreur,
                          poids: FontWeight.w700,
                        ),
                      ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.restart_alt_rounded),
                label: const Text('Réinitialiser cet appareil'),
                onPressed: _reinitialiserAppareil,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // ------------------------------------------------ Restaurant
        PanneauCaisse(
          couleur: Color.alphaBlend(p.erreur.withValues(alpha: 0.06), p.surface),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TitreSection(icone: Icons.delete_forever_rounded, titre: 'Réinitialiser les données du restaurant'),
              const SizedBox(height: 8),
              texte(
                'Efface les données sur la plateforme ET sur tous les appareils liés (ils se vident et se rechargent '
                'automatiquement à leur prochaine connexion). Réservé à l’administrateur connecté en ligne.',
              ),
              const SizedBox(height: 10),
              RadioGroup<PorteeReinitialisation>(
                groupValue: _portee,
                onChanged: (v) => setState(() => _portee = v ?? _portee),
                child: Column(
                  children: [
                    for (final x in PorteeReinitialisation.values)
                      RadioListTile<PorteeReinitialisation>(
                        value: x,
                        contentPadding: EdgeInsets.zero,
                        title: Text(x.libelle, style: AppTypo.etiquette(p.texte, taille: 15, poids: FontWeight.w700)),
                        subtitle: Text(x.detail),
                      ),
                  ],
                ),
              ),
              if (_portee == PorteeReinitialisation.activite)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _stockAZero,
                  onChanged: (v) => setState(() => _stockAZero = v ?? false),
                  title: const Text('Remettre aussi le stock à zéro'),
                  subtitle: const Text('Sinon les quantités en stock sont gardées.'),
                ),
              const SizedBox(height: 6),
              texte(
                'Toujours gardés : comptes employés et codes PIN, appareils liés (et leur historique), paramètres du restaurant. '
                'Le serveur archive une copie de ce qui est effacé.',
                taille: 13,
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: p.erreur, foregroundColor: Colors.white),
                icon: const Icon(Icons.lock_rounded),
                label: const Text('Réinitialiser les données…'),
                onPressed: _reinitialiserRestaurant,
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        TitreSection(icone: Icons.history_rounded, titre: 'Historique des réinitialisations (${historique.length})'),
        const SizedBox(height: 10),
        if (historique.isEmpty)
          PanneauCaisse(child: texte('Aucune réinitialisation pour l’instant.'))
        else
          for (final h in historique)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: PanneauCaisse(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Icon(Icons.delete_sweep_rounded, color: p.erreur),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          texte(
                            '${h.portee.libelle}${h.stockAZero ? ' + stock à zéro' : ''}',
                            couleur: p.texte,
                            taille: 15,
                            poids: FontWeight.w700,
                          ),
                          texte(
                            '${h.faiteLe == null ? '' : '${dateHeure(h.faiteLe!)} · '}par ${h.par}'
                            '${h.appareil.isEmpty ? '' : ' · depuis ${h.appareil}'} · ${h.nbDocuments} enregistrement(s) effacé(s)',
                            taille: 13,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }

  Employe? get _moi => ref.read(utilisateurProvider);

  Future<void> _reinitialiserAppareil() async {
    final moi = _moi;
    if (moi == null) return;
    final pin = await demanderPin(
      context,
      titre: 'Réinitialiser cet appareil',
      message: 'Les données gardées sur cet appareil seront effacées puis retéléchargées. Vous serez déconnecté.',
      bouton: 'Réinitialiser l’appareil',
    );
    if (pin == null || !mounted) return;
    await essayer(
      context,
      () => ref.read(serveurAppareilsProvider).reinitialiserCetAppareil(employe: moi, pin: pin),
      succes: 'Appareil réinitialisé',
    );
  }

  Future<void> _reinitialiserRestaurant() async {
    final moi = _moi;
    if (moi == null) return;
    final pin = await demanderPin(
      context,
      titre: 'Réinitialiser les données du restaurant',
      message: '${_portee.libelle}${_portee == PorteeReinitialisation.activite && _stockAZero ? ' + stock à zéro' : ''}.\n'
          '${_portee.detail}\n\nCette action s’applique à tous les appareils. Elle ne peut pas être annulée depuis l’application.',
      bouton: 'Effacer définitivement',
      motConfirmation: 'EFFACER',
    );
    if (pin == null || !mounted) return;
    final nb = await essayer(
      context,
      () => ref
          .read(serveurAppareilsProvider)
          .reinitialiserRestaurant(admin: moi, pin: pin, portee: _portee, stockAZero: _stockAZero),
    );
    if (nb != null && mounted) afficherMessage(context, 'Réinitialisation faite : $nb enregistrement(s) effacé(s)');
  }
}

/// Demande le code PIN (masqué) pour valider une action sensible ;
/// avec [motConfirmation], il faut aussi taper ce mot.
Future<String?> demanderPin(
  BuildContext context, {
  required String titre,
  required String message,
  required String bouton,
  String? motConfirmation,
}) {
  final pin = TextEditingController();
  final mot = TextEditingController();
  var masque = true;
  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final p = ctx.pal;
        final pret = pin.text.length >= 6 && (motConfirmation == null || mot.text.trim().toUpperCase() == motConfirmation);
        return AlertDialog(
          icon: Icon(Icons.lock_rounded, color: p.erreur),
          title: Text(titre),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(message, style: AppTypo.etiquette(p.texteSecondaire, taille: 14, poids: FontWeight.w500)),
                  if (motConfirmation != null) ...[
                    const SizedBox(height: 16),
                    TextField(
                      controller: mot,
                      autofocus: true,
                      textCapitalization: TextCapitalization.characters,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Tapez $motConfirmation pour confirmer',
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  TextField(
                    controller: pin,
                    autofocus: motConfirmation == null,
                    obscureText: masque,
                    keyboardType: TextInputType.number,
                    maxLength: 10,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) {
                      if (pret) Navigator.pop(ctx, pin.text);
                    },
                    style: const TextStyle(fontSize: 22, letterSpacing: 6),
                    decoration: InputDecoration(
                      labelText: 'Votre code PIN',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        tooltip: masque ? 'Afficher' : 'Masquer',
                        icon: Icon(masque ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                        onPressed: () => setState(() => masque = !masque),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: p.erreur, foregroundColor: Colors.white),
              onPressed: pret ? () => Navigator.pop(ctx, pin.text) : null,
              child: Text(bouton),
            ),
          ],
        );
      },
    ),
  );
}
