import 'dart:async';
import 'dart:math';

import '../core/pin.dart';
import '../donnees/api.dart';
import '../donnees/base.dart';
import '../models/modeles.dart';
import 'db.dart';

/// Code de liaison à usage unique, affiché en QR code (valable 15 minutes).
class CodeLiaison {
  final String code;
  final DateTime expire;
  const CodeLiaison({required this.code, required this.expire});

  /// Contenu du QR code.
  String get contenuQr => 'AMANI-LIAISON:$code';

  static String? lireQr(String brut) {
    final m = RegExp(r'([A-Z2-9]{8})$').firstMatch(brut.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9:]'), ''));
    return m?.group(1);
  }
}

enum TypeAppareil {
  tablette('Tablette serveuse'),
  caisse('Ordinateur de caisse'),
  telephone('Téléphone');

  final String libelle;
  const TypeAppareil(this.libelle);
}

/// Ce que la réinitialisation des données du restaurant efface.
enum PorteeReinitialisation {
  activite(
    'Effacer l’activité',
    'Commandes, factures, encaissements, journées de caisse, ardoises, mouvements de stock, dépenses, notifications et journal. '
        'Le menu, les tables, le stock, les comptes et les appareils restent.',
  ),
  tout(
    'Tout effacer (repartir de zéro)',
    'Toute l’activité, plus le menu, les catégories, les recettes, les fournisseurs, les zones et les tables. '
        'Seuls les comptes employés, les appareils liés et les paramètres du restaurant restent.',
  );

  final String libelle;
  final String detail;
  const PorteeReinitialisation(this.libelle, this.detail);
}

/// Collections effacées selon la portée (identiques au serveur).
const collectionsActivite = {
  'sessions', 'factures', 'avoirs', 'encaissements', 'journeesCaisse', 'rapportsJour', 'ardoises', 'compteurs',
  'demandesValidation', 'notifications', 'mouvementsStock', 'mouvementsConsignes', 'livraisons', 'depenses', 'journalAudit',
};
const collectionsCarte = {'zones', 'tables', 'categories', 'articles', 'recettes', 'fournisseurs', 'historiquePrix'};

/// Résultat d'une connexion par code PIN.
class Connexion {
  final Employe employe;

  /// Vrai si le serveur a vérifié le code (session ouverte en ligne).
  final bool enLigne;
  const Connexion(this.employe, {required this.enLigne});
}

/// Opérations de sécurité : connexion des employés, comptes (réservés à
/// l'administrateur), liaison et retrait des appareils.
abstract class ServeurAppareils {
  /// Téléphone du gérant : droits administrateur permanents.
  bool get appareilAdmin;

  /// Postes autorisés sur cet appareil (null = tous). L'accueil n'affiche
  /// que ces comptes, et le serveur refuse les autres.
  Set<Role>? get postes;

  /// Droits administrateur utilisables maintenant (session vérifiée en ligne
  /// ou téléphone du gérant).
  bool droitsAdmin(Employe? e);

  Future<Connexion> connecter(Employe e, String pin);
  void deconnecter();

  Future<void> creerEmploye({required String nom, required Role role, required String pin});
  Future<void> modifierEmploye(String id, {String? nom, Role? role, bool? actif, String? pin});
  Future<void> supprimerEmploye(String id);

  Future<CodeLiaison> creerCode({required String nom, required TypeAppareil type, bool admin = false, Set<Role>? postes});
  Future<void> revoquer(String idAppareil, {String motif = ''});

  /// Efface les données du restaurant sur le serveur et sur tous les
  /// appareils. Exige l'administrateur connecté en ligne et son code PIN.
  /// Renvoie le nombre d'enregistrements effacés.
  Future<int> reinitialiserRestaurant({required Employe admin, required String pin, required PorteeReinitialisation portee, bool stockAZero = false});

  /// Efface la copie locale de CET appareil (et ses écritures en attente),
  /// puis retélécharge tout depuis le serveur. Exige le code PIN.
  Future<void> reinitialiserCetAppareil({required Employe employe, required String pin});
}

/// Postes lus depuis le serveur ou le stockage (« serveuse,admin »).
Set<Role>? lirePostes(Object? v) {
  final liste = v is List ? v.map((e) => '$e') : (v is String ? v.split(',') : const <String>[]);
  final r = {for (final x in liste) ?Role.values.asNameMap()[x.trim()]};
  return r.isEmpty ? null : r;
}

String _texte(Object e) => e is ErreurApi ? e.message : '$e';

// ============================================================ Serveur Node.js

class ServeurApi implements ServeurAppareils {
  final Api api;
  final BaseLocale base;
  @override
  final bool appareilAdmin;
  @override
  Set<Role>? postes;
  bool _sessionEnLigne = false;

  /// Branché par la racine : efface la copie locale et recharge (nouvelle époque).
  Future<void> Function(int epoque)? surReinitialisation;
  ServeurApi({required this.api, required this.base, required this.appareilAdmin, this.postes});

  @override
  bool droitsAdmin(Employe? e) => e?.role == Role.admin && (appareilAdmin || _sessionEnLigne);

  @override
  Future<Connexion> connecter(Employe e, String pin) async {
    if (postes != null && !postes!.contains(e.role)) {
      throw ErreurMetier('Ce compte ne peut pas se connecter sur cet appareil.');
    }
    try {
      final r = await api.connexion(e.id, pin).timeout(const Duration(seconds: 10));
      api.session = r['session'] as String;
      base
        ..auteur = e.id
        ..session = api.session;
      _sessionEnLigne = true;
      return Connexion(e, enLigne: true);
    } on ErreurApi catch (err) {
      if (!err.horsLigne) throw ErreurMetier(err.message);
    } on TimeoutException {
      // serveur injoignable : vérification locale ci-dessous
    }
    // Hors ligne : vérification sur l'appareil (empreinte salée).
    if (!await pinCorrect(pin, e.pinVerif)) throw ErreurMetier('Code incorrect');
    api.session = null;
    base
      ..auteur = e.id
      ..session = null;
    _sessionEnLigne = false;
    return Connexion(e, enLigne: false);
  }

  @override
  void deconnecter() {
    api.session = null;
    base
      ..auteur = null
      ..session = null;
    _sessionEnLigne = false;
  }

  Future<T> _admin<T>(Future<T> Function() f) async {
    if (!_sessionEnLigne) throw ErreurMetier('Action réservée à l’administrateur connecté en ligne : vérifiez internet puis reconnectez-vous.');
    try {
      return await f();
    } on ErreurApi catch (e) {
      throw ErreurMetier(_texte(e));
    }
  }

  @override
  Future<void> creerEmploye({required String nom, required Role role, required String pin}) {
    final e = verifierFormatPin(pin);
    if (e != null) throw ErreurMetier(e);
    return _admin(() => api.creerEmploye(nom: nom.trim(), role: role.name, pin: pin));
  }

  @override
  Future<void> modifierEmploye(String id, {String? nom, Role? role, bool? actif, String? pin}) {
    if (pin != null) {
      final e = verifierFormatPin(pin);
      if (e != null) throw ErreurMetier(e);
    }
    return _admin(
      () => api.modifierEmploye(id, {
        if (nom != null) 'nom': nom.trim(),
        if (role != null) 'role': role.name,
        if (actif != null) 'actif': actif,
        if (pin != null) 'pin': pin,
      }),
    );
  }

  @override
  Future<void> supprimerEmploye(String id) => _admin(() => api.supprimerEmploye(id));

  @override
  Future<CodeLiaison> creerCode({required String nom, required TypeAppareil type, bool admin = false, Set<Role>? postes}) =>
      _admin(() async {
    final r = await api.creerCodeLiaison(type: type.name, nom: nom.trim(), admin: admin, roles: postes?.map((p) => p.name).toList());
    return CodeLiaison(code: r['code'] as String, expire: DateTime.parse(r['expire'] as String).toLocal());
  });

  @override
  Future<void> revoquer(String idAppareil, {String motif = ''}) => _admin(() => api.retirerAppareil(idAppareil, motif: motif.trim()));

  @override
  Future<int> reinitialiserRestaurant({
    required Employe admin,
    required String pin,
    required PorteeReinitialisation portee,
    bool stockAZero = false,
  }) async {
    final r = await _admin(() => api.reinitialiser(portee: portee.name, pin: pin, stockAZero: stockAZero));
    final nb = (r['nbDocuments'] as num?)?.toInt() ?? 0;
    // Cet appareil efface aussi sa copie tout de suite (les autres le font à leur prochaine synchronisation).
    unawaited(surReinitialisation?.call((r['epoque'] as num).toInt()));
    return nb;
  }

  @override
  Future<void> reinitialiserCetAppareil({required Employe employe, required String pin}) async {
    if (!await pinCorrect(pin, employe.pinVerif)) throw ErreurMetier('Code incorrect');
    await surReinitialisation?.call(api.epoque);
  }
}

// ======================================================= Démonstration

/// Mode démonstration (sans serveur) : mêmes règles, simulées sur la base locale.
class ServeurDemo implements ServeurAppareils {
  final RestoDb db;
  ServeurDemo(this.db);

  static const _alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  @override
  bool get appareilAdmin => false;

  @override
  Set<Role>? get postes => null;

  @override
  bool droitsAdmin(Employe? e) => e?.role == Role.admin;

  @override
  Future<Connexion> connecter(Employe e, String pin) async {
    if (!await pinCorrect(pin, e.pinVerif)) throw ErreurMetier('Code incorrect');
    db.fs.auteur = e.id;
    return Connexion(e, enLigne: true);
  }

  @override
  void deconnecter() => db.fs.auteur = null;

  Future<List<Employe>> _actifs() async =>
      (await db.employes.get()).docs.map(Employe.fromDoc).where((e) => !e.supprime).toList();

  Future<void> _pinLibre(String pin, [String? sauf]) async {
    for (final e in await _actifs()) {
      if (e.id != sauf && await pinCorrect(pin, e.pinVerif)) throw ErreurMetier('Ce code est déjà utilisé par un autre employé.');
    }
  }

  Future<void> _resteUnAdmin(String sauf) async {
    if (!(await _actifs()).any((e) => e.id != sauf && e.role == Role.admin && e.actif)) {
      throw ErreurMetier('Il doit toujours rester au moins un administrateur actif.');
    }
  }

  @override
  Future<void> creerEmploye({required String nom, required Role role, required String pin}) async {
    final err = verifierFormatPin(pin);
    if (err != null) throw ErreurMetier(err);
    if (nom.trim().length < 2) throw ErreurMetier('Nom trop court.');
    await _pinLibre(pin);
    await db.employes.doc(db.nouvelId()).set({
      'nom': nom.trim(),
      'role': role.name,
      'actif': true,
      'supprime': false,
      'pinVerif': await hacherPin(pin),
      'creeLe': Timestamp.now(),
    });
  }

  @override
  Future<void> modifierEmploye(String id, {String? nom, Role? role, bool? actif, String? pin}) async {
    final avant = Employe.fromDoc(await db.employes.doc(id).get());
    if (pin != null) {
      final err = verifierFormatPin(pin);
      if (err != null) throw ErreurMetier(err);
      await _pinLibre(pin, id);
    }
    if (avant.role == Role.admin && ((role != null && role != Role.admin) || actif == false)) await _resteUnAdmin(id);
    await db.employes.doc(id).set({
      if (nom != null) 'nom': nom.trim(),
      if (role != null) 'role': role.name,
      if (actif != null) 'actif': actif,
      if (pin != null) 'pinVerif': await hacherPin(pin),
      'modifieLe': Timestamp.now(),
    }, const SetOptions(merge: true));
  }

  @override
  Future<void> supprimerEmploye(String id) async {
    if (id == db.fs.auteur) throw ErreurMetier('Vous ne pouvez pas supprimer votre propre compte.');
    final e = Employe.fromDoc(await db.employes.doc(id).get());
    if (e.role == Role.admin) await _resteUnAdmin(id);
    await db.employes.doc(id).set({'actif': false, 'supprime': true, 'pinVerif': null}, const SetOptions(merge: true));
  }

  @override
  Future<CodeLiaison> creerCode({required String nom, required TypeAppareil type, bool admin = false, Set<Role>? postes}) async {
    if (nom.trim().isEmpty) throw ErreurMetier('Donnez un nom à l’appareil.');
    final r = Random.secure();
    final code = List.generate(8, (_) => _alphabet[r.nextInt(_alphabet.length)]).join();
    // En démonstration, l'appareil apparaît aussitôt dans la liste.
    await db.appareils.doc('demo-${code.toLowerCase()}').set({
      'nom': nom.trim(),
      'type': type.name,
      'admin': admin && type == TypeAppareil.telephone,
      'roles': [...?postes?.map((p) => p.name)],
      'revoque': false,
      'lieLe': Timestamp.now(),
    });
    return CodeLiaison(code: code, expire: DateTime.now().add(const Duration(minutes: 15)));
  }

  @override
  Future<void> revoquer(String idAppareil, {String motif = ''}) async {
    final auteur = db.fs.auteur == null ? null : await db.employes.doc(db.fs.auteur!).get();
    await db.appareils.doc(idAppareil).set({
      'revoque': true,
      'revoqueLe': Timestamp.now(),
      'revoquePar': auteur?.data()?['nom'] ?? 'Administrateur',
      'revoqueDepuis': 'Cet appareil',
      'motifRetrait': motif.trim(),
    }, const SetOptions(merge: true));
  }

  @override
  Future<int> reinitialiserRestaurant({
    required Employe admin,
    required String pin,
    required PorteeReinitialisation portee,
    bool stockAZero = false,
  }) async {
    if (admin.role != Role.admin) throw ErreurMetier('Réservé à l’administrateur.');
    if (!await pinCorrect(pin, admin.pinVerif)) throw ErreurMetier('Code incorrect');
    final cols = {...collectionsActivite, if (portee == PorteeReinitialisation.tout) ...collectionsCarte};
    final prefixe = '${db.resto.path}/';
    bool cible(String c) => c.startsWith(prefixe) && cols.contains(c.substring(prefixe.length).split('/').first);
    var nb = 0;
    await db.fs.effacerLocalement((c) {
      final oui = cible(c);
      if (oui) nb++;
      return oui;
    });
    final b = db.fs.batch();
    if (portee == PorteeReinitialisation.activite) {
      for (final t in (await db.tables.get()).docs) {
        b.set(t.reference, {'statut': 'libre', 'idSession': null}, const SetOptions(merge: true));
      }
      for (final a in (await db.articles.get()).docs) {
        b.set(a.reference, {'nbVentes': 0, if (stockAZero) ...{'stock': 0, 'vides': 0}}, const SetOptions(merge: true));
      }
    }
    b.set(db.col('reinitialisations').doc(db.nouvelId()), {
      'faiteLe': Timestamp.now(),
      'par': admin.nom,
      'parId': admin.id,
      'appareil': 'Démonstration',
      'portee': portee.name,
      'stockAZero': portee == PorteeReinitialisation.activite && stockAZero,
      'nbDocuments': nb,
    });
    await b.commit();
    return nb;
  }

  @override
  Future<void> reinitialiserCetAppareil({required Employe employe, required String pin}) async {
    if (!await pinCorrect(pin, employe.pinVerif)) throw ErreurMetier('Code incorrect');
  }
}
