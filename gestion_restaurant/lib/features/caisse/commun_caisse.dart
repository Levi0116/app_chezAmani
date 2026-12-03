import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/calculs.dart';
import '../../models/modeles.dart';
import '../../services/impression/impression.dart';
import '../../services/ticket.dart';
import '../../services/impression/reglages_impression.dart';
import '../../state/providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/panneaux.dart';
import '../../widgets/commun.dart';
import 'comptage.dart';

export '../../widgets/panneaux.dart';

/// Imprime un ticket ; sur tablette (sans imprimante), prévient.
Future<void> imprimer(BuildContext context, String html) async {
  final ok = await imprimerHtml(html);
  if (!ok && context.mounted) {
    afficherMessage(context, 'Impression impossible sur cet appareil', erreur: true);
  }
}

/// Bouton « Imprimante » de l'en-tête de la caisse : ouvre les réglages
/// d'impression de cet appareil.
class BoutonImprimante extends ConsumerWidget {
  final bool compact;
  const BoutonImprimante({super.key, this.compact = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    return Tooltip(
      message: 'Imprimante de cet appareil',
      child: Material(
        color: p.surface,
        shape: StadiumBorder(side: BorderSide(color: p.bordure)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () => reglerImprimante(context, ref),
          child: Container(
            height: compact ? 44 : 52,
            padding: EdgeInsets.symmetric(horizontal: compact ? 11 : 16),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.print_rounded, size: 22, color: p.principale),
                if (!compact) ...[
                  const SizedBox(width: 8),
                  Text('Imprimante', style: AppTypo.etiquette(p.texte, taille: 15, poids: FontWeight.w600)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Encart de l'onglet Journée : réglages d'impression actuels de l'appareil.
class EncartImprimante extends ConsumerWidget {
  const EncartImprimante({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    final r = ref.watch(reglagesImpressionProvider);
    final largeur = r.largeurPapier == 0 ? 'largeur automatique' : 'papier ${r.largeurPapier} mm';
    return PanneauCaisse(
      padding: const EdgeInsets.all(18),
      child: Wrap(
        spacing: 14,
        runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Icon(Icons.print_rounded, color: p.principale, size: 30),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Imprimante de cet appareil', style: AppTypo.titre(p.texte, taille: 17)),
                Text('${r.mode.libelle} · $largeur', style: AppTypo.etiquette(p.texteSecondaire, taille: 14)),
              ],
            ),
          ),
          OutlinedButton.icon(
            onPressed: () => reglerImprimante(context, ref),
            icon: const Icon(Icons.tune_rounded),
            label: const Text('Régler l’imprimante'),
          ),
        ],
      ),
    );
  }
}

/// Réglages de l'imprimante de CET appareil : la caisse peut être un
/// ordinateur, une tablette ou un téléphone.
Future<void> reglerImprimante(BuildContext context, WidgetRef ref) => showDialog<void>(
  context: context,
  builder: (ctx) => Consumer(
    builder: (ctx, ref, _) {
      final r = ref.watch(reglagesImpressionProvider);
      final notif = ref.read(reglagesImpressionProvider.notifier);
      final p = ctx.pal;
      final mobile = estAppareilMobile();
      return AlertDialog(
        title: const Text('Imprimante de cet appareil'),
        content: SizedBox(
          width: 480,
          child: ListView(
            shrinkWrap: true,
            children: [
              Text('Quand la serveuse demande l’addition', style: AppTypo.etiquette(p.texteSecondaire)),
              const SizedBox(height: 6),
              RadioGroup<ModeImpression>(
                groupValue: r.mode,
                onChanged: (m) => notif.changer(r.copier(mode: m)),
                child: Column(
                  children: [
                    for (final m in ModeImpression.values)
                      RadioListTile<ModeImpression>(
                        value: m,
                        contentPadding: EdgeInsets.zero,
                        title: Text(m.libelle),
                        subtitle: Text(m.detail),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text('Largeur du papier', style: AppTypo.etiquette(p.texteSecondaire)),
              const SizedBox(height: 8),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, label: Text('Auto')),
                  ButtonSegment(value: 58, label: Text('58 mm')),
                  ButtonSegment(value: 80, label: Text('80 mm')),
                ],
                selected: {r.largeurPapier},
                showSelectedIcon: false,
                onSelectionChanged: (v) => notif.changer(r.copier(largeurPapier: v.first)),
              ),
              const SizedBox(height: 6),
              Text(
                r.largeurPapier == 0
                    ? 'Addition et facture prennent la largeur du rouleau de l’imprimante (58 ou 80 mm).'
                    : 'Largeur forcée à ${r.largeurPapier} mm : à utiliser si l’imprimante coupe ou rétrécit le ticket.',
                style: AppTypo.etiquette(p.texteSecondaire, taille: 13),
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: () async {
                  final resto = ref.read(restaurantProvider).value;
                  if (resto != null) await imprimer(ctx, ticketTest(resto));
                },
                icon: const Icon(Icons.print_rounded),
                label: const Text('Imprimer un ticket d’essai'),
              ),
              const SizedBox(height: 14),
              Text(
                mobile
                    ? 'Tablette ou téléphone : la fenêtre d’impression du système s’ouvre à chaque ticket. '
                          'Android : jumelez l’imprimante en Bluetooth puis installez son service d’impression '
                          '(application du fabricant ou RawBT) ; imprimante Wi-Fi : service Mopria. '
                          'iPhone / iPad : imprimante compatible AirPrint.'
                    : 'Ordinateur : lancez la caisse avec le raccourci Chrome « --kiosk-printing » pour que '
                          'les tickets sortent sans fenêtre de confirmation, sur l’imprimante par défaut.',
                style: AppTypo.etiquette(p.texteSecondaire, taille: 13),
              ),
            ],
          ),
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fermer'))],
      );
    },
  ),
);

/// Imprime l'addition d'une table (toutes les consommations pas encore
/// facturées) et la note sur la session. Appelée automatiquement quand la
/// serveuse demande l'addition, ou à la main pour une réimpression.
///
/// Renvoie false s'il n'y avait rien à imprimer ou pas d'imprimante.
Future<bool> imprimerAddition(BuildContext? context, WidgetRef ref, SessionTable s) async {
  final resto = ref.read(restaurantProvider).value;
  final acteur = ref.read(acteurProvider);
  if (resto == null || acteur == null) return false;
  final caisse = ref.read(caisseServiceProvider);
  final lignes = (await caisse.lignesSession(s.id)).where((l) => !l.annulee && l.idFacture == null).toList();
  if (lignes.isEmpty) return false;
  final totaux = calculerTotaux(lignes.map((l) => l.calcul), remise: s.remise, tauxTva: resto.tauxTvaEffectif);
  final html = ticketAddition(
    resto,
    s,
    lignes,
    totaux,
    motifRemise: s.remise?.motif,
    reimpression: s.nbImpressionsAddition > 0,
  );
  final ok = await imprimerHtml(html);
  if (!ok) {
    if (context != null && context.mounted) {
      afficherMessage(context, 'Impression impossible sur cet appareil', erreur: true);
    }
    return false;
  }
  await caisse.noterImpressionAddition(acteur, s);
  return true;
}

/// Ouverture de caisse : comptage du fond par billets et pièces.
Future<void> ouvrirCaisse(BuildContext context, WidgetRef ref) async {
  final fond = await demanderComptage(
    context,
    titre: 'Ouverture de caisse',
    sousTitre: 'Comptez le fond de caisse',
    libelleBouton: 'Ouvrir la caisse',
  );
  if (fond == null || !context.mounted) return;
  await essayer(
    context,
    () => ref.read(caisseServiceProvider).ouvrirCaisse(ref.read(acteurProvider)!, fond),
    succes: 'Caisse ouverte',
  );
}

/// « depuis 42 min », « depuis 1 h 05 ».
String depuis(DateTime debut, DateTime maintenant) {
  final d = maintenant.difference(debut);
  if (d.inMinutes < 1) return 'à l’instant';
  if (d.inMinutes < 60) return 'depuis ${d.inMinutes} min';
  return 'depuis ${d.inHours} h ${(d.inMinutes % 60).toString().padLeft(2, '0')}';
}
