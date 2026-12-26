import '../core/calculs.dart';
import '../core/format.dart';
import '../core/paiements.dart';
import '../models/modeles.dart';

/// Ticket thermique 80 mm (section 4.5) : mis en page en HTML avec
/// `@page { size: 80mm auto; }`, environ 48 caractères par ligne.
String _e(String s) =>
    s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

/// Largeur du rouleau de CE poste, réglée dans « Imprimante » :
/// 0 = automatique (le ticket prend la largeur du papier de l'imprimante,
/// 58 ou 80 mm), sinon 58 ou 80 pour la forcer.
int largeurTicketMm = 0;

String get _style {
  final auto = largeurTicketMm == 0;
  // En automatique, mise en page prévue pour tenir dès 58 mm et s'élargir.
  final petit = auto || largeurTicketMm < 70;
  final marge = petit ? 2 : 4;
  final base = auto ? 11 : (petit ? 10.5 : 12);
  final page = auto ? '@page { margin: 0; }' : '@page { size: ${largeurTicketMm}mm auto; margin: 0; }';
  final largeur = auto ? 'width: 100%; max-width: 80mm;' : 'width: ${largeurTicketMm}mm;';
  return '''
$page
* { box-sizing: border-box; }
body { $largeur margin: 0; padding: 3mm ${marge}mm; font-family: 'Courier New', monospace;
  font-size: ${base}px; line-height: 1.35; color: #000; }
.c { text-align: center; } .b { font-weight: bold; }
.nom { font-size: ${petit ? 14 : 16}px; font-weight: bold; }
.logo { max-width: ${petit ? 30 : 40}mm; max-height: 20mm; }
hr { border: none; border-top: 1px dashed #000; margin: 4px 0; }
table { width: 100%; border-collapse: collapse; }
td { vertical-align: top; padding: 1px 0; overflow-wrap: anywhere; }
td.r { text-align: right; white-space: nowrap; padding-left: 2mm; }
.total td { font-size: ${petit ? 15 : 18}px; font-weight: bold; padding-top: 4px; }
.barre { text-decoration: line-through; }
.dup { font-size: ${petit ? 14 : 16}px; font-weight: bold; border: 2px solid #000; padding: 2px; margin: 4px 0; }
.titre { font-size: ${petit ? 17 : 20}px; font-weight: bold; letter-spacing: ${petit ? 2 : 3}px; margin: 4px 0 2px; }
.petit, small { font-size: ${petit ? 9.5 : 11}px; }
.art .th td { font-weight: bold; border-bottom: 1px solid #000; }
.art td.q { width: ${petit ? 6 : 8}mm; font-weight: bold; }
.paye { font-size: ${petit ? 14 : 16}px; font-weight: bold; border: 2px solid #000; padding: 3px; margin: 6px ${petit ? 6 : 12}mm 0; }
''';
}

String _entete(Restaurant r) =>
    '''
<div class="c">
${r.logoUrl.isNotEmpty ? '<img class="logo" src="${_e(r.logoUrl)}"><br>' : ''}
<div class="nom">${_e(r.nom)}</div>
${r.adresse.isNotEmpty ? '<div>${_e(r.adresse)}</div>' : ''}
${r.telephone.isNotEmpty ? '<div>Tél : ${_e(r.telephone)}</div>' : ''}
${r.mentionsFacture.isNotEmpty ? '<div>${_e(r.mentionsFacture)}</div>' : ''}
</div><hr>''';

/// Articles regroupés : 3 lignes « Brakina » saisies à des tours différents
/// deviennent « 3 × Brakina », plus simple à vérifier pour le client.
class _Groupe {
  final String nom;
  final int prixUnitaire;
  final bool offert;
  final bool annulee;
  int quantite = 0;
  _Groupe(this.nom, this.prixUnitaire, this.offert, this.annulee);
  int get montant => annulee || offert ? 0 : quantite * prixUnitaire;
}

List<_Groupe> _regrouper(List<LigneCommande> lignes) {
  final groupes = <String, _Groupe>{};
  for (final l in lignes) {
    final cle = '${l.nom}|${l.prixUnitaire}|${l.offert}|${l.annulee}';
    groupes.putIfAbsent(cle, () => _Groupe(l.nom, l.prixUnitaire, l.offert, l.annulee)).quantite += l.quantite;
  }
  return groupes.values.toList();
}

int _nbArticles(List<LigneCommande> lignes) =>
    lignes.where((l) => !l.annulee).fold(0, (s, l) => s + l.quantite);

String _lignes(List<LigneCommande> lignes) {
  final sb = StringBuffer('<table class="art"><tr class="th"><td>Qté</td><td>Désignation</td><td class="r">Montant</td></tr>');
  for (final g in _regrouper(lignes)) {
    final cls = g.annulee ? ' class="barre"' : '';
    final suffixe = g.annulee ? ' (annulé)' : (g.offert ? ' (offert)' : '');
    sb.write(
      '<tr$cls><td class="q">${g.quantite}</td><td>${_e(g.nom)}$suffixe'
      '<br><small>${g.quantite} × ${fcfa(g.prixUnitaire)}</small></td>'
      '<td class="r">${g.offert && !g.annulee ? 'Offert' : fcfa(g.montant)}</td></tr>',
    );
  }
  sb.write('</table>');
  return sb.toString();
}

String _page(String corps) =>
    '<!doctype html><html><head><meta charset="utf-8"><style>$_style</style></head><body>$corps</body></html>';

/// Facture finale (ou duplicata), remise au client APRÈS le paiement :
/// numéro, détail, totaux, moyen de paiement, montant reçu, monnaie rendue.
String ticketFacture(Restaurant r, Facture f, {bool duplicata = false, Paiement? paiement}) {
  final sb = StringBuffer(_entete(r));
  if (duplicata) sb.write('<div class="c dup">DUPLICATA</div>');
  sb.write('<div class="c titre">FACTURE</div>');
  sb.write(
    '<div class="c b">N° ${_e(f.numero)}'
    '${f.partie != null ? ' (part ${f.partie})' : ''}</div><hr>',
  );
  sb.write('<table>');
  sb.write('<tr><td>Date</td><td class="r">${dateHeure(f.date)}</td></tr>');
  sb.write('<tr><td>Table</td><td class="r">${_e(f.numeroTable)}</td></tr>');
  sb.write('<tr><td>Serveuse</td><td class="r">${_e(f.nomServeuse)}</td></tr>');
  sb.write('<tr><td>Caisse</td><td class="r">${_e(f.nomCaissier)}</td></tr>');
  sb.write('</table><hr>');
  sb.write(_lignes(f.lignes));
  sb.write('<div class="petit">${_nbArticles(f.lignes)} article(s)</div>');
  sb.write('<hr><table>');
  sb.write('<tr><td>Sous-total</td><td class="r">${fcfa(f.sousTotal)}</td></tr>');
  if (f.remise > 0) {
    sb.write(
      '<tr><td>Remise${f.motifRemise != null ? ' (${_e(f.motifRemise!)})' : ''}</td>'
      '<td class="r">-${fcfa(f.remise)}</td></tr>',
    );
  }
  if (f.partie != null) {
    sb.write('<tr><td>Total table</td><td class="r">${fcfa(f.sousTotal - f.remise)}</td></tr>');
  }
  if (f.tva > 0) {
    sb.write('<tr><td>dont TVA</td><td class="r">${fcfa(f.tva)}</td></tr>');
  }
  sb.write(
    '<tr class="total"><td>TOTAL${f.partie != null ? ' PART' : ''}</td>'
    '<td class="r">${fcfa(f.total)}</td></tr></table>',
  );
  if (f.statut == StatutFacture.payee) {
    final mode = paiement?.mode ?? ModePaiement.especes;
    sb.write('<hr><div class="b">Règlement</div><table>');
    sb.write('<tr><td>Moyen de paiement</td><td class="r b">${_e(mode.libelle)}</td></tr>');
    if (paiement != null && paiement.reference.isNotEmpty) {
      sb.write('<tr><td>Référence</td><td class="r">${_e(paiement.reference)}</td></tr>');
    }
    sb.write('<tr><td>Montant reçu</td><td class="r">${fcfa(f.montantRecu)}</td></tr>');
    sb.write('<tr><td>Monnaie rendue</td><td class="r">${fcfa(f.monnaieRendue)}</td></tr>');
    sb.write('</table><div class="c paye">PAYÉE</div>');
  } else if (f.statut == StatutFacture.credit) {
    sb.write('<hr><div class="c paye">À CRÉDIT (ardoise)</div>');
  }
  sb.write('<hr><div class="c">${_e(r.messageBasTicket)}</div>');
  return _page(sb.toString());
}

/// Addition : imprimée quand la serveuse la demande, remise au client AVANT
/// le paiement pour qu'il vérifie lui-même sa consommation. Pas de numéro de
/// facture : ce n'est pas une facture.
String ticketAddition(
  Restaurant r,
  SessionTable s,
  List<LigneCommande> lignes,
  Totaux totaux, {
  String? motifRemise,
  bool reimpression = false,
}) {
  final valides = lignes.where((l) => !l.annulee).toList();
  final sb = StringBuffer(_entete(r));
  sb.write('<div class="c titre">ADDITION</div>');
  if (reimpression) sb.write('<div class="c petit">(réimpression)</div>');
  sb.write('<hr><table>');
  sb.write('<tr><td>Table</td><td class="r b">${_e(s.numeroTable)}</td></tr>');
  if (s.couverts > 0) sb.write('<tr><td>Couverts</td><td class="r">${s.couverts}</td></tr>');
  sb.write('<tr><td>Serveuse</td><td class="r">${_e(s.nomServeuse)}</td></tr>');
  sb.write('<tr><td>Arrivée</td><td class="r">${heure(s.ouverture)}</td></tr>');
  sb.write('<tr><td>Addition du</td><td class="r">${dateHeure(DateTime.now())}</td></tr>');
  sb.write('</table><hr>');
  sb.write(_lignes(valides));
  sb.write('<div class="petit">${_nbArticles(valides)} article(s)</div>');
  sb.write('<hr><table>');
  if (totaux.remise > 0) {
    sb.write('<tr><td>Sous-total</td><td class="r">${fcfa(totaux.sousTotal)}</td></tr>');
    sb.write(
      '<tr><td>Remise${motifRemise != null && motifRemise.isNotEmpty ? ' (${_e(motifRemise)})' : ''}</td>'
      '<td class="r">-${fcfa(totaux.remise)}</td></tr>',
    );
  }
  sb.write('<tr class="total"><td>À PAYER</td><td class="r">${fcfa(totaux.total)}</td></tr></table><hr>');
  sb.write('<div class="c">Merci de vérifier votre consommation.</div>');
  sb.write(
    '<div class="c petit">Paiement : ${ModePaiement.values.map((m) => _e(m.libelle)).join(' · ')}</div>',
  );
  sb.write('<hr><div class="c b">Ce document n\'est pas une facture</div>');
  sb.write('<div class="c petit">La facture vous sera remise après le paiement.</div>');
  return _page(sb.toString());
}

/// Ticket d'essai : vérifie l'imprimante et la largeur du papier.
String ticketTest(Restaurant r) {
  final sb = StringBuffer(_entete(r));
  sb.write('<div class="c titre">TEST</div>');
  sb.write('<div class="c">Papier ${largeurTicketMm == 0 ? 'automatique' : '$largeurTicketMm mm'}</div>');
  sb.write('<div class="c">${dateHeure(DateTime.now())}</div><hr>');
  sb.write('<table><tr><td>Si cette ligne tient</td><td class="r">12 500 F</td></tr></table>');
  sb.write('<hr><div class="c b">L\'imprimante fonctionne</div>');
  return _page(sb.toString());
}

/// Rapport de clôture de caisse.
///
/// [parMode] détaille les encaissements par moyen de paiement.
String ticketCloture(Restaurant r, JourneeCaisse j, {required int nbFactures, TotauxModes? parMode}) {
  final sb = StringBuffer(_entete(r));
  sb.write('<div class="c b">CLÔTURE DE CAISSE</div>');
  sb.write('<div>Ouverture : ${dateHeure(j.ouverture)}</div>');
  if (j.cloture != null) sb.write('<div>Clôture : ${dateHeure(j.cloture!)}</div>');
  sb.write('<div>Caissier : ${_e(j.caissier)}</div><hr><table>');
  sb.write('<tr><td>Fond de caisse</td><td class="r">${fcfa(j.fond)}</td></tr>');
  sb.write('<tr><td>Encaissements ($nbFactures)</td><td class="r">${fcfa(j.totalEncaisse)}</td></tr>');
  final modes = parMode?.utilises ?? const <TotalMode>[];
  for (final m in modes) {
    sb.write('<tr><td>&nbsp;&nbsp;${_e(m.mode.libelle)} (${m.nombre})</td><td class="r">${fcfa(m.montant)}</td></tr>');
  }
  if (j.totalHorsEspeces > 0) {
    sb.write('<tr><td>Hors espèces (pas en caisse)</td><td class="r">-${fcfa(j.totalHorsEspeces)}</td></tr>');
  }
  sb.write('<tr class="b"><td>Espèces attendues</td><td class="r">${fcfa(j.totalTheorique)}</td></tr>');
  sb.write('<tr><td>Argent compté</td><td class="r">${fcfa(j.totalCompte ?? 0)}</td></tr>');
  sb.write('<tr class="total"><td>ÉCART</td><td class="r">${fcfa(j.ecart ?? 0)}</td></tr>');
  sb.write('</table><hr><div class="c">Journée verrouillée</div>');
  return _page(sb.toString());
}
