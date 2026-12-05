import 'package:flutter_test/flutter_test.dart';
import 'package:gestion_restaurant/donnees/base.dart';
import 'package:gestion_restaurant/models/modeles.dart';
import 'package:gestion_restaurant/services/admin_service.dart';
import 'package:gestion_restaurant/services/commande_service.dart';
import 'package:gestion_restaurant/services/db.dart';
import 'package:gestion_restaurant/services/donnees_demo.dart';

const patron = Acteur(id: 'e-patron', nom: 'Patron', role: Role.admin);
const awa = Acteur(id: 'e-awa', nom: 'Awa', role: Role.serveuse);

void main() {
  late RestoDb db;
  late AdminService svc;

  Future<List<Zone>> zones() async =>
      (await db.zones.get()).docs.map(Zone.fromDoc).where((z) => !z.supprimee).toList()..sort((a, b) => a.ordre.compareTo(b.ordre));
  Future<TableResto> table(String id) async => TableResto.fromDoc(await db.tables.doc(id).get());

  setUp(() async {
    db = RestoDb(fs: BaseLocale.autonome(), idRestaurant: 'demo', appareil: 'test');
    await remplirDemo(db);
    svc = AdminService(db);
  });

  test('renommer une zone (nom en double refusé)', () async {
    await svc.enregistrerZone(patron, id: 'z-vip', nom: 'Salon VIP');
    expect((await zones()).firstWhere((z) => z.id == 'z-vip').nom, 'Salon VIP');
    expect((await zones()).firstWhere((z) => z.id == 'z-vip').ordre, 2, reason: 'renommer ne change pas l’ordre');
    expect(() => svc.enregistrerZone(patron, id: 'z-vip', nom: 'terrasse'), throwsA(isA<ErreurMetier>()));
  });

  test('monter / descendre une zone', () async {
    await svc.deplacerZone(patron, 'z-vip', -1);
    expect((await zones()).map((z) => z.id), ['z-salle', 'z-vip', 'z-terrasse']);
    await svc.deplacerZone(patron, 'z-salle', 1);
    expect((await zones()).map((z) => z.id), ['z-vip', 'z-salle', 'z-terrasse']);
  });

  test('supprimer une zone en déplaçant ses tables', () async {
    await svc.supprimerZone(patron, 'z-vip', versZone: 'z-terrasse');
    expect((await zones()).map((z) => z.id), isNot(contains('z-vip')));
    expect((await table('t-11')).idZone, 'z-terrasse');
    expect((await table('t-11')).supprimee, isFalse);
  });

  test('supprimer une zone avec ses tables', () async {
    await svc.supprimerZone(patron, 'z-vip');
    expect((await table('t-11')).supprimee, isTrue);
    expect((await table('t-12')).supprimee, isTrue);
    // Le numéro est de nouveau libre.
    await svc.enregistrerTable(patron, numero: '11', idZone: 'z-salle');
  });

  test('zone avec une table occupée : suppression refusée', () async {
    final t = await table('t-11');
    final art = Article.fromDoc(await db.articles.doc('a-flag').get());
    await CommandeService(db).validerTour(serveuse: awa, panier: [ElementPanier(art, quantite: 1)], table: t);
    expect(() => svc.supprimerZone(patron, 'z-vip'), throwsA(isA<ErreurMetier>()));
    expect(() => svc.supprimerTable(patron, 't-11'), throwsA(isA<ErreurMetier>()));
    expect(() => svc.enregistrerTable(patron, id: 't-11', numero: '99', idZone: 'z-vip'), throwsA(isA<ErreurMetier>()));
  });

  test('modifier et supprimer une table', () async {
    await svc.enregistrerTable(patron, id: 't-1', numero: 'VIP 1', idZone: 'z-vip', capacite: 6);
    final t = await table('t-1');
    expect((t.numero, t.idZone, t.capacite), ('VIP 1', 'z-vip', 6));
    expect(() => svc.enregistrerTable(patron, id: 't-2', numero: 'vip 1', idZone: 'z-salle'), throwsA(isA<ErreurMetier>()));
    await svc.supprimerTable(patron, 't-2');
    expect((await table('t-2')).supprimee, isTrue);
  });

  test('réservé à l’administrateur', () async {
    expect(() => svc.supprimerZone(awa, 'z-vip'), throwsA(isA<ErreurMetier>()));
  });
}
