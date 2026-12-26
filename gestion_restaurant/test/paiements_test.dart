import 'package:flutter_test/flutter_test.dart';
import 'package:gestion_restaurant/core/paiements.dart';
import 'package:gestion_restaurant/core/rapports.dart';
import 'package:gestion_restaurant/donnees/base.dart';
import 'package:gestion_restaurant/models/modeles.dart';
import 'package:gestion_restaurant/services/caisse_service.dart';
import 'package:gestion_restaurant/services/commande_service.dart';
import 'package:gestion_restaurant/services/db.dart';
import 'package:gestion_restaurant/services/donnees_demo.dart';
import 'package:gestion_restaurant/services/export_rapport.dart';
import 'package:gestion_restaurant/services/ticket.dart';
import 'package:intl/date_symbol_data_local.dart';

/// Historique et rapports des paiements par moyen (espèces, Wave, Orange Money…).
const awa = Acteur(id: 'e-awa', nom: 'Awa', role: Role.serveuse);
const koffi = Acteur(id: 'e-koffi', nom: 'Koffi', role: Role.caissier);

late RestoDb db;
late CommandeService cmd;
late CaisseService caisse;

Future<Article> art(String id) async => Article.fromDoc(await db.articles.doc(id).get());
Future<TableResto> table(String id) async => TableResto.fromDoc(await db.tables.doc(id).get());
Future<SessionTable> session(String id) async => SessionTable.fromDoc(await db.sessions.doc(id).get());
Future<Restaurant> resto() async => Restaurant.fromDoc(await db.resto.get());
Future<Facture> facture(String id) async => Facture.fromDoc(await db.factures.doc(id).get());

/// Commande, facture et paiement d'une table ; renvoie le total payé.
Future<int> servirEtPayer(String idTable, Map<String, int> articles, JourneeCaisse j, ModePaiement mode) async {
  final panier = [for (final e in articles.entries) ElementPanier(await art(e.key), quantite: e.value)];
  final s = await cmd.validerTour(serveuse: awa, panier: panier, table: await table(idTable), session: null);
  final ids = await caisse.emettreFactures(caissier: koffi, session: await session(s), restaurant: await resto());
  final f = await facture(ids.single);
  await caisse.encaisser(
    caissier: koffi,
    facture: f,
    montantRecu: f.total,
    journee: j,
    mode: mode,
    reference: 'REF-$idTable',
  );
  return f.total;
}

Future<List<Encaissement>> journal() async => (await db.encaissements.get()).docs.map(Encaissement.fromDoc).toList();

void main() {
  setUpAll(() => initializeDateFormatting('fr'));
  setUp(() async {
    db = RestoDb(fs: BaseLocale.autonome(), idRestaurant: 'demo', appareil: 'test');
    await remplirDemo(db);
    cmd = CommandeService(db);
    caisse = CaisseService(db);
  });

  test('chaque paiement garde son mode, sa table et sa référence ; totaux par mode', () async {
    final j = JourneeCaisse.fromDoc(await db.journeesCaisse.doc(await caisse.ouvrirCaisse(koffi, 10000)).get());
    final espece = await servirEtPayer('t-1', {'a-flag': 2}, j, ModePaiement.especes);
    final wave1 = await servirEtPayer('t-2', {'a-coca': 3}, j, ModePaiement.wave);
    final wave2 = await servirEtPayer('t-3', {'a-poulet': 1}, j, ModePaiement.wave);
    final om = await servirEtPayer('t-4', {'a-castel': 1}, j, ModePaiement.orangeMoney);

    final enc = await journal();
    final w = enc.firstWhere((e) => e.numeroTable == '2');
    expect(w.mode, ModePaiement.wave);
    expect(w.reference, 'REF-t-2');

    final t = totauxParMode(enc);
    expect(t.de(ModePaiement.especes).montant, espece);
    expect(t.de(ModePaiement.wave).montant, wave1 + wave2);
    expect(t.de(ModePaiement.wave).nombre, 2);
    expect(t.de(ModePaiement.orangeMoney).montant, om);
    expect(t.total, espece + wave1 + wave2 + om);
    expect(t.horsEspeces, wave1 + wave2 + om);
    expect(t.utilises.map((m) => m.mode), isNot(contains(ModePaiement.carte)));

    // La journée de caisse et le ticket de clôture sont cohérents.
    final jj = JourneeCaisse.fromDoc(await db.journeesCaisse.doc(j.id).get());
    expect(jj.totalHorsEspeces, t.horsEspeces);
    final ticket = ticketCloture(await resto(), jj, nbFactures: enc.length, parMode: t);
    expect(ticket, contains('Wave (2)'));
    expect(ticket, contains('Orange Money (1)'));
  });

  test('remboursement d’ardoise : compté en espèces', () async {
    final j = JourneeCaisse.fromDoc(await db.journeesCaisse.doc(await caisse.ouvrirCaisse(koffi, 0)).get());
    final panier = [ElementPanier(await art('a-coca'), quantite: 2)];
    final s = await cmd.validerTour(serveuse: awa, panier: panier, table: await table('t-5'), session: null);
    final ids = await caisse.emettreFactures(caissier: koffi, session: await session(s), restaurant: await resto());
    await caisse.mettreEnArdoise(caissier: koffi, facture: await facture(ids.single), client: 'Koné');
    final a = Ardoise.fromDoc((await db.ardoises.get()).docs.single);
    await caisse.rembourserArdoise(caissier: koffi, ardoise: a, montant: 500, journee: j);
    final e = (await journal()).single;
    expect(e.estRemboursementArdoise, isTrue);
    expect(e.mode, ModePaiement.especes);
    expect(e.objet, 'Ardoise · Koné');
  });

  test('rapport de la période : paiements par mode, Excel et PDF', () async {
    final j = JourneeCaisse.fromDoc(await db.journeesCaisse.doc(await caisse.ouvrirCaisse(koffi, 0)).get());
    final e1 = await servirEtPayer('t-1', {'a-flag': 1}, j, ModePaiement.especes);
    final w = await servirEtPayer('t-2', {'a-coca': 1}, j, ModePaiement.wave);
    final factures = (await db.factures.get()).docs.map(Facture.fromDoc).toList();
    final per = Periode.contenant(TypePeriode.jour, DateTime.now());
    final enc = await journal();
    Rapport calc(Periode p) => calculerRapport(periode: p, factures: factures, articles: const [], encaissements: enc);
    final r = calc(per);
    expect(r.parMode.de(ModePaiement.wave).montant, w);
    expect(r.parMode.de(ModePaiement.especes).montant, e1);
    expect(r.parMode.total, r.encaisse);
    expect(r.paiements.length, 2);
    final prec = calc(per.precedente);
    expect(prec.parMode.total, 0);
    final html = rapportHtml(await resto(), r, prec);
    expect(html, contains('Paiements par mode'));
    expect(html, contains('Wave'));
    expect(rapportExcel(await resto(), r, prec), isNotEmpty);
  });
}
