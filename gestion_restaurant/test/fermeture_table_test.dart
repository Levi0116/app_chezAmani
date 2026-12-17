import 'package:flutter_test/flutter_test.dart';
import 'package:gestion_restaurant/donnees/base.dart';
import 'package:gestion_restaurant/models/modeles.dart';
import 'package:gestion_restaurant/services/admin_service.dart';
import 'package:gestion_restaurant/services/caisse_service.dart';
import 'package:gestion_restaurant/services/commande_service.dart';
import 'package:gestion_restaurant/services/db.dart';
import 'package:gestion_restaurant/services/donnees_demo.dart';

/// Tables restées bloquées à la caisse : articles tous annulés (0 F), ou
/// facture partielle payée puis le reste annulé.
const awa = Acteur(id: 'e-awa', nom: 'Awa', role: Role.serveuse);
const koffi = Acteur(id: 'e-koffi', nom: 'Koffi', role: Role.caissier);
const patron = Acteur(id: 'e-patron', nom: 'Patron', role: Role.admin);

late RestoDb db;
late CommandeService cmd;
late CaisseService caisse;
late AdminService admin;

Future<Article> art(String id) async => Article.fromDoc(await db.articles.doc(id).get());
Future<TableResto> table(String id) async => TableResto.fromDoc(await db.tables.doc(id).get());
Future<SessionTable> session(String id) async => SessionTable.fromDoc(await db.sessions.doc(id).get());
Future<Restaurant> resto() async => Restaurant.fromDoc(await db.resto.get());
Future<Facture> facture(String id) async => Facture.fromDoc(await db.factures.doc(id).get());

Future<String> commander(String idTable, Map<String, int> articles) async {
  final panier = [for (final e in articles.entries) ElementPanier(await art(e.key), quantite: e.value)];
  return cmd.validerTour(serveuse: awa, panier: panier, table: await table(idTable), session: null);
}

Future<void> annuler(String idSession, String idArticle) async {
  final l = (await caisse.lignesSession(idSession)).firstWhere((l) => l.idArticle == idArticle && !l.annulee);
  await cmd.demanderAnnulation(awa, await session(idSession), l, 'ne veulent plus');
  final dem = (await db.demandesValidation.get()).docs
      .map(DemandeValidation.fromDoc)
      .firstWhere((d) => d.statut == StatutValidation.enAttente);
  await admin.traiterDemande(patron, dem, true);
}

Future<JourneeCaisse> journee() async =>
    await caisse.journeeOuverte() ??
    JourneeCaisse.fromDoc(await db.journeesCaisse.doc(await caisse.ouvrirCaisse(koffi, 0)).get());

void main() {
  setUp(() async {
    db = RestoDb(fs: BaseLocale.autonome(), idRestaurant: 'demo', appareil: 'test');
    await remplirDemo(db);
    cmd = CommandeService(db);
    caisse = CaisseService(db);
    admin = AdminService(db);
  });

  test('tous les articles annulés : la caisse peut fermer la table', () async {
    final s = await commander('t-2', {'a-flag': 1, 'a-coca': 5});
    await cmd.demanderAddition(awa, await session(s));
    await annuler(s, 'a-flag');
    await annuler(s, 'a-coca');
    expect((await session(s)).total, 0);
    // Rien à facturer : la facture finale est refusée…
    expect(
      () async => caisse.emettreFactures(caissier: koffi, session: await session(s), restaurant: await resto()),
      throwsA(isA<ErreurMetier>()),
    );
    // … mais la table se ferme.
    await caisse.fermerTableSoldee(koffi, await session(s));
    expect((await session(s)).statut, StatutSession.payee);
    expect((await table('t-2')).statut, StatutTable.libre);
    expect((await table('t-2')).idSession, isNull);
  });

  test('il reste un article : fermeture refusée', () async {
    final s = await commander('t-3', {'a-flag': 1, 'a-coca': 1});
    await annuler(s, 'a-flag');
    expect(() async => caisse.fermerTableSoldee(koffi, await session(s)), throwsA(isA<ErreurMetier>()));
    expect((await table('t-3')).statut, isNot(StatutTable.libre));
  });

  test('facture émise non encaissée : fermeture refusée', () async {
    final s = await commander('t-4', {'a-coca': 1});
    await caisse.emettreFactures(caissier: koffi, session: await session(s), restaurant: await resto());
    expect(() async => caisse.fermerTableSoldee(koffi, await session(s)), throwsA(isA<ErreurMetier>()));
  });

  test('facture partielle payée, le reste annulé : la table se libère au paiement', () async {
    final j = await journee();
    final s = await commander('t-5', {'a-flag': 1, 'a-coca': 1});
    final coca = (await caisse.lignesSession(s)).firstWhere((l) => l.idArticle == 'a-coca');
    final ids = await caisse.emettreFactures(
      caissier: koffi,
      session: await session(s),
      restaurant: await resto(),
      idsLignes: {coca.id},
    );
    await annuler(s, 'a-flag');
    await caisse.encaisser(caissier: koffi, facture: await facture(ids.single), montantRecu: 10000, journee: j);
    expect((await session(s)).statut, StatutSession.payee);
    expect((await table('t-5')).statut, StatutTable.libre);
  });

  test('facture partielle payée avant l’annulation du reste : bouton Fermer', () async {
    final j = await journee();
    final s = await commander('t-6', {'a-flag': 1, 'a-coca': 1});
    final coca = (await caisse.lignesSession(s)).firstWhere((l) => l.idArticle == 'a-coca');
    final ids = await caisse.emettreFactures(
      caissier: koffi,
      session: await session(s),
      restaurant: await resto(),
      idsLignes: {coca.id},
    );
    await caisse.encaisser(caissier: koffi, facture: await facture(ids.single), montantRecu: 10000, journee: j);
    expect((await table('t-6')).statut, isNot(StatutTable.libre));
    await annuler(s, 'a-flag');
    await caisse.fermerTableSoldee(koffi, await session(s));
    expect((await session(s)).statut, StatutSession.payee);
    expect((await table('t-6')).statut, StatutTable.libre);
  });
}
