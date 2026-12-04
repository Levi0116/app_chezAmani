import 'package:flutter_test/flutter_test.dart';
import 'package:gestion_restaurant/donnees/base.dart';
import 'package:gestion_restaurant/models/modeles.dart';
import 'package:gestion_restaurant/services/caisse_service.dart';
import 'package:gestion_restaurant/services/commande_service.dart';
import 'package:gestion_restaurant/services/db.dart';
import 'package:gestion_restaurant/services/donnees_demo.dart';
import 'package:gestion_restaurant/services/serveur_appareils.dart';
import 'package:gestion_restaurant/state/providers.dart';

const awa = Acteur(id: 'e-awa', nom: 'Awa', role: Role.serveuse);
const koffi = Acteur(id: 'e-koffi', nom: 'Koffi', role: Role.caissier);

void main() {
  late RestoDb db;
  late ServeurDemo serveur;
  late Employe patron;

  setUp(() async {
    db = RestoDb(fs: BaseLocale.autonome(), idRestaurant: 'demo', appareil: 'test');
    await remplirDemo(db);
    serveur = ServeurDemo(db);
    final employes = (await db.employes.get()).docs.map(Employe.fromDoc).toList();
    patron = employes.firstWhere((e) => e.role == Role.admin);
    db.fs.auteur = patron.id;
    // Une soirée : une table servie, une facture, la caisse ouverte.
    await CaisseService(db).ouvrirCaisse(koffi, 20000);
    final table = TableResto.fromDoc(await db.tables.doc('t-1').get());
    final article = Article.fromDoc(await db.articles.doc('a-flag').get());
    await CommandeService(db).validerTour(serveuse: awa, panier: [ElementPanier(article, quantite: 2)], table: table);
  });

  test('PIN faux : rien n’est effacé', () async {
    await expectLater(
      serveur.reinitialiserRestaurant(admin: patron, pin: '000001', portee: PorteeReinitialisation.activite),
      throwsA(isA<ErreurMetier>()),
    );
    expect((await db.sessions.get()).docs, isNotEmpty);
  });

  test('un compte non administrateur ne peut pas réinitialiser', () async {
    final awaE = (await db.employes.get()).docs.map(Employe.fromDoc).firstWhere((e) => e.role == Role.serveuse);
    await expectLater(
      serveur.reinitialiserRestaurant(admin: awaE, pin: '241197', portee: PorteeReinitialisation.activite),
      throwsA(isA<ErreurMetier>()),
    );
  });

  test('effacer l’activité : ventes parties, menu et comptes gardés, tables libres', () async {
    expect((await db.sessions.get()).docs, isNotEmpty);
    final nb = await serveur.reinitialiserRestaurant(admin: patron, pin: '482615', portee: PorteeReinitialisation.activite);
    expect(nb, greaterThan(0));
    expect((await db.sessions.get()).docs, isEmpty);
    expect((await db.journeesCaisse.get()).docs, isEmpty);
    expect((await db.articles.get()).docs, isNotEmpty);
    expect((await db.employes.get()).docs, isNotEmpty);
    final t1 = TableResto.fromDoc(await db.tables.doc('t-1').get());
    expect(t1.statut, StatutTable.libre);
    final traces = (await db.col('reinitialisations').get()).docs.map(Reinitialisation.fromDoc).toList();
    expect(traces.single.par, patron.nom);
    expect(traces.single.portee, PorteeReinitialisation.activite);
  });

  test('tout effacer : la carte part aussi, les comptes restent', () async {
    await serveur.reinitialiserRestaurant(admin: patron, pin: '482615', portee: PorteeReinitialisation.tout);
    expect((await db.articles.get()).docs, isEmpty);
    expect((await db.tables.get()).docs, isEmpty);
    expect((await db.employes.get()).docs, isNotEmpty);
    expect((await db.resto.get()).data(), isNotNull);
  });

  test('appareil retiré : passe dans l’historique avec le motif', () async {
    await serveur.creerCode(nom: 'Tablette terrasse', type: TypeAppareil.tablette);
    final id = (await db.appareils.get()).docs.firstWhere((d) => d.data()['nom'] == 'Tablette terrasse').id;
    await serveur.revoquer(id, motif: 'Volé');
    final a = Appareil.fromDoc(await db.appareils.doc(id).get());
    expect(a.actif, isFalse);
    expect(a.motifRetrait, 'Volé');
    expect(a.retirePar, patron.nom);
    expect(a.retireLe, isNotNull);
    expect(a.dureeLiaison, isNotNull);
  });
}
