import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/calculs.dart';
import '../../models/modeles.dart';
import '../../services/impression/impression.dart';
import '../../services/ticket.dart';
import '../../state/providers.dart';
import '../../widgets/commun.dart';
import 'comptage.dart';

export '../../widgets/panneaux.dart';

/// Imprime un ticket ; sur tablette (sans imprimante), prévient.
Future<void> imprimer(BuildContext context, String html) async {
  final ok = await imprimerHtml(html);
  if (!ok && context.mounted) {
    afficherMessage(context, 'Impression disponible sur l’ordinateur de la caisse');
  }
}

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
      afficherMessage(context, 'Impression disponible sur l’ordinateur de la caisse');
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
