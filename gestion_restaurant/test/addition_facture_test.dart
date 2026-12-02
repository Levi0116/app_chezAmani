import 'package:flutter_test/flutter_test.dart';
import 'package:gestion_restaurant/core/calculs.dart';
import 'package:gestion_restaurant/donnees/base.dart';
import 'package:gestion_restaurant/features/caisse/encaissement.dart';
import 'package:gestion_restaurant/models/modeles.dart';
import 'package:gestion_restaurant/services/caisse_service.dart';
import 'package:gestion_restaurant/services/commande_service.dart';
import 'package:gestion_restaurant/services/db.dart';
import 'package:gestion_restaurant/services/donnees_demo.dart';
import 'package:gestion_restaurant/services/ticket.dart';
import 'package:gestion_restaurant/theme/app_theme.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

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

Future<String> commander(String idTable, Map<String, int> articles, {String? idSession}) async {
  final panier = [for (final e in articles.entries) ElementPanier(await art(e.key), quantite: e.value)];
  return cmd.validerTour(
    serveuse: awa,
    panier: panier,
    table: await table(idTable),
    session: idSession == null ? null : await session(idSession),
  );
}

/// Texte lisible du ticket (sans balises), pour vérifier ce que lit le client.
String texte(String html) => html.replaceAll(RegExp(r'<[^>]+>'), ' ').replaceAll(RegExp(r'\s+'), ' ');

void main() {
  setUpAll(() => initializeDateFormatting('fr'));

  setUp(() async {
    db = RestoDb(fs: BaseLocale.autonome(), idRestaurant: 'demo', appareil: 'test');
    await remplirDemo(db);
    cmd = CommandeService(db);
    caisse = CaisseService(db);
  });

  test('addition demandée → addition imprimée → paiement Orange Money → facture complète', () async {
    final j = JourneeCaisse.fromDoc(await db.journeesCaisse.doc(await caisse.ouvrirCaisse(koffi, 20000)).get());

    // La serveuse ajoute au fur et à mesure.
    final s = await commander('t-1', {'a-flag': 3, 'a-poulet': 1});
    await commander('t-1', {'a-flag': 2, 'a-coca': 1}, idSession: s);
    await cmd.demanderAddition(awa, await session(s));
    var ss = await session(s);
    expect(ss.statut, StatutSession.addition);
    expect(ss.additionImprimeeLe, isNull, reason: 'la caisse doit imprimer automatiquement');

    // Addition : toutes les consommations de la table, regroupées, lisibles.
    final lignes = await caisse.lignesSession(s);
    final tot = calculerTotaux(lignes.map((l) => l.calcul));
    final addition = texte(ticketAddition(await resto(), ss, lignes, tot));
    expect(addition, contains('ADDITION'));
    expect(addition, contains('5 Flag 65 cl'), reason: '3 + 2 Flag sur une seule ligne');
    expect(addition, contains('5 × 700 F'));
    expect(addition, contains('3 500 F'));
    expect(addition, contains('Poulet braisé'));
    expect(addition, contains('7 article(s)'));
    expect(addition, contains('À PAYER 8 000 F'));
    expect(addition, contains("n'est pas une facture"));
    expect(addition, isNot(contains('FAC-')));

    await caisse.noterImpressionAddition(koffi, ss);
    ss = await session(s);
    expect(ss.additionImprimeeLe, isNotNull);
    expect(ss.nbImpressionsAddition, 1);

    // Le client paie : facture puis encaissement par Orange Money.
    final ids = await caisse.emettreFactures(caissier: koffi, session: ss, restaurant: await resto());
    final monnaie = await caisse.encaisser(
      caissier: koffi,
      facture: await facture(ids.single),
      montantRecu: 999999, // ignoré hors espèces : montant exact
      journee: j,
      mode: ModePaiement.orangeMoney,
      reference: 'OM2612.1234',
    );
    expect(monnaie, 0);
    final f = await facture(ids.single);
    expect(f.statut, StatutFacture.payee);
    expect(f.montantRecu, 8000);

    final paiement = await caisse.paiementDe(f);
    expect(paiement!.mode, ModePaiement.orangeMoney);
    expect(paiement.reference, 'OM2612.1234');

    final fact = texte(ticketFacture(await resto(), f, paiement: paiement));
    expect(fact, contains('FACTURE'));
    expect(fact, contains(f.numero));
    expect(fact, contains('Moyen de paiement Orange Money'));
    expect(fact, contains('Référence OM2612.1234'));
    expect(fact, contains('Montant reçu 8 000 F'));
    expect(fact, contains('Monnaie rendue 0 F'));
    expect(fact, contains('PAYÉE'));
    expect(fact, contains('Caisse Koffi'));
    expect(fact, contains('Serveuse Awa'));

    // Deuxième table en espèces, avec monnaie rendue.
    final s2 = await commander('t-2', {'a-coca': 3});
    await cmd.demanderAddition(awa, await session(s2));
    final ids2 = await caisse.emettreFactures(caissier: koffi, session: await session(s2), restaurant: await resto());
    expect(
      await caisse.encaisser(caissier: koffi, facture: await facture(ids2.single), montantRecu: 2000, journee: j),
      500,
    );
    final f2 = await facture(ids2.single);
    final fact2 = texte(ticketFacture(await resto(), f2, paiement: await caisse.paiementDe(f2)));
    expect(fact2, contains('Moyen de paiement Espèces'));
    expect(fact2, contains('Montant reçu 2 000 F'));
    expect(fact2, contains('Monnaie rendue 500 F'));

    // Clôture : seul l'argent liquide est attendu dans le tiroir.
    final jo = JourneeCaisse.fromDoc(await db.journeesCaisse.doc(j.id).get());
    expect(jo.totalEncaisse, 9500);
    expect(jo.totalHorsEspeces, 8000);
    final jc = await caisse.cloturerCaisse(koffi, jo, 21500);
    expect(jc.totalTheorique, 20000 + 1500);
    expect(jc.ecart, 0);
  });

  test('largeur du papier : automatique (58 ou 80 mm selon l’imprimante) ou forcée', () async {
    final r = await resto();
    try {
      largeurTicketMm = 0;
      final auto = ticketTest(r);
      expect(auto, contains('@page { margin: 0; }'));
      expect(auto, contains('width: 100%; max-width: 80mm;'));
      expect(auto, isNot(contains('size: 80mm')));
      largeurTicketMm = 58;
      expect(ticketTest(r), contains('size: 58mm auto'));
      largeurTicketMm = 80;
      expect(ticketTest(r), contains('size: 80mm auto'));
    } finally {
      largeurTicketMm = 0;
    }
  });

  testWidgets('pavé : paiement Wave avec référence, montant exact', (t) async {
    await t.binding.setSurfaceSize(const Size(1280, 900));
    late Future<Paiement?> resultat;
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.clair,
        home: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => resultat = demanderPaiement(context, aPayer: 6700),
              child: const Text('go'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('Wave'));
    await t.pumpAndSettle();
    expect(find.text('Saisissez le montant reçu'), findsNothing);
    await t.enterText(find.byType(TextField), 'WV-889');
    await t.tap(find.text('Valider · Wave'));
    await t.pumpAndSettle();
    final p = await resultat;
    expect(p!.mode, ModePaiement.wave);
    expect(p.montantRecu, 6700);
    expect(p.reference, 'WV-889');
  });
}
