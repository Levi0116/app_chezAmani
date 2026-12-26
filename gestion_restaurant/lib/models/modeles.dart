/// Modèle de données (section 7 du cahier des charges).
///
/// Toutes les collections sont rangées sous `restaurants/{idRestaurant}/...`.
library;

import '../donnees/base.dart';

import '../core/calculs.dart';

DateTime _date(Object? v) => v is Timestamp
    ? v.toDate()
    : v is DateTime
    ? v
    : DateTime.fromMillisecondsSinceEpoch(0);
int _int(Object? v) => (v as num?)?.toInt() ?? 0;
double _dbl(Object? v) => (v as num?)?.toDouble() ?? 0;

enum Role {
  serveuse('Serveuse'),
  caissier('Caissier'),
  gestionnaire('Gestionnaire de stock'),
  admin('Administrateur');

  final String libelle;
  const Role(this.libelle);
}

class Restaurant {
  final String id;
  final String nom;
  final String adresse;
  final String telephone;
  final String mentionsFacture;
  final String messageBasTicket;
  final bool soumisTva;
  final double tauxTva;
  final int deconnexionMinutes;
  final String logoUrl;

  const Restaurant({
    required this.id,
    required this.nom,
    this.adresse = '',
    this.telephone = '',
    this.mentionsFacture = '',
    this.messageBasTicket = 'Merci et à bientôt',
    this.soumisTva = false,
    this.tauxTva = 18,
    this.deconnexionMinutes = 5,
    this.logoUrl = '',
  });

  double get tauxTvaEffectif => soumisTva ? tauxTva : 0;

  factory Restaurant.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return Restaurant(
      id: d.id,
      nom: m['nom'] as String? ?? 'Mon restaurant',
      adresse: m['adresse'] as String? ?? '',
      telephone: m['telephone'] as String? ?? '',
      mentionsFacture: m['mentionsFacture'] as String? ?? '',
      messageBasTicket: m['messageBasTicket'] as String? ?? 'Merci et à bientôt',
      soumisTva: m['soumisTva'] as bool? ?? false,
      tauxTva: m['tauxTva'] == null ? 18 : _dbl(m['tauxTva']),
      deconnexionMinutes: m['deconnexionMinutes'] == null ? 5 : _int(m['deconnexionMinutes']),
      logoUrl: m['logoUrl'] as String? ?? '',
    );
  }

  Map<String, dynamic> toMap() => {
    'nom': nom,
    'adresse': adresse,
    'telephone': telephone,
    'mentionsFacture': mentionsFacture,
    'messageBasTicket': messageBasTicket,
    'soumisTva': soumisTva,
    'tauxTva': tauxTva,
    'deconnexionMinutes': deconnexionMinutes,
    'logoUrl': logoUrl,
  };
}

class Employe {
  final String id;
  final String nom;
  final Role role;

  /// Empreinte salée du code PIN (vérification hors ligne) ; null si supprimé.
  final Map<String, dynamic>? pinVerif;
  final bool actif;
  final bool supprime;
  const Employe({
    required this.id,
    required this.nom,
    required this.role,
    this.pinVerif,
    this.actif = true,
    this.supprime = false,
  });

  factory Employe.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data()!;
    final v = m['pinVerif'];
    return Employe(
      id: d.id,
      nom: m['nom'] as String? ?? '—',
      role: Role.values.asNameMap()[m['role']] ?? Role.serveuse,
      pinVerif: v is Map ? Map<String, dynamic>.from(v) : null,
      actif: m['actif'] as bool? ?? true,
      supprime: m['supprime'] as bool? ?? false,
    );
  }
}

class Zone {
  final String id;
  final String nom;
  final int ordre;

  /// Zone supprimée : cachée partout, gardée pour l'historique.
  final bool supprimee;
  const Zone({required this.id, required this.nom, this.ordre = 0, this.supprimee = false});
  factory Zone.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data()!;
    return Zone(id: d.id, nom: m['nom'] as String, ordre: _int(m['ordre']), supprimee: m['supprimee'] == true);
  }
}

enum StatutTable { libre, occupee, addition }

class TableResto {
  final String id;
  final String numero;
  final String idZone;
  final int capacite;
  final StatutTable statut;
  final String? idSession;
  final bool active;
  const TableResto({
    required this.id,
    required this.numero,
    required this.idZone,
    this.capacite = 4,
    this.statut = StatutTable.libre,
    this.idSession,
    this.active = true,
    this.supprimee = false,
  });

  /// Table supprimée : cachée partout, gardée pour l'historique (factures).
  final bool supprimee;
  factory TableResto.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data()!;
    return TableResto(
      id: d.id,
      numero: m['numero'] as String,
      idZone: m['idZone'] as String? ?? '',
      capacite: _int(m['capacite']),
      statut: StatutTable.values.byName(m['statut'] as String? ?? 'libre'),
      idSession: m['idSession'] as String?,
      active: m['active'] as bool? ?? true,
      supprimee: m['supprimee'] == true,
    );
  }
}

class Categorie {
  final String id;
  final String nom;
  final int ordre;
  const Categorie({required this.id, required this.nom, this.ordre = 0});
  factory Categorie.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data()!;
    return Categorie(id: d.id, nom: m['nom'] as String, ordre: _int(m['ordre']));
  }
}

/// revendu : bière, sucrerie… une vente retire une unité.
/// prepare : plat, géré en « portions disponibles » ou par fiche technique.
/// ingredient : matière première (poulet, oignons…) : jamais vendue seule,
/// absente du menu, déduite via les fiches techniques.
enum TypeArticle { revendu, prepare, ingredient }

class Article {
  final String id;
  final String nom;
  final String idCategorie;
  final int prixVente;
  final TypeArticle type;
  final String unite;
  final num stock;
  final num seuilAlerte;

  /// false = forcé indisponible à la main par le gestionnaire.
  final bool disponible;

  /// false = article retiré du menu par l'administrateur.
  final bool actif;

  /// true = le stock est suivi (déduction, rupture automatique à 0).
  final bool suiviStock;
  final int coutMoyen;
  final int unitesParCasier;
  final int ordre;
  final int nbVentes;
  final String photoUrl;

  /// Plat géré par fiche technique : la vente déduit ses ingrédients, et
  /// les portions possibles sont calculées (le plat n'a pas de stock propre).
  final bool aRecette;

  /// Bouteille consignée : les vides sont suivis jusqu'au retour fournisseur.
  final bool consigne;

  /// Bouteilles vides en attente de retour au fournisseur.
  final num vides;

  const Article({
    required this.id,
    required this.nom,
    required this.idCategorie,
    required this.prixVente,
    this.type = TypeArticle.revendu,
    this.unite = 'unité',
    this.stock = 0,
    this.seuilAlerte = 0,
    this.disponible = true,
    this.actif = true,
    this.suiviStock = true,
    this.coutMoyen = 0,
    this.unitesParCasier = 0,
    this.ordre = 0,
    this.nbVentes = 0,
    this.photoUrl = '',
    this.aRecette = false,
    this.consigne = false,
    this.vides = 0,
  });

  /// Indisponible si forcé à la main, ou si le stock suivi est épuisé.
  /// Pour un plat à fiche technique, voir [estVendable].
  bool get vendable => actif && disponible && type != TypeArticle.ingredient && (aRecette || !suiviStock || stock > 0);
  bool get sousSeuil => suiviStock && !aRecette && stock <= seuilAlerte;
  bool get auMenu => actif && type != TypeArticle.ingredient;

  /// Vendable compte tenu des portions possibles des plats à fiche technique.
  bool estVendable(Map<String, int> portions) => vendable && (!aRecette || (portions[id] ?? 0) > 0);

  /// Reste à afficher sur la tablette (« reste 3 »), ou null si non suivi.
  num? reste(Map<String, int> portions) => aRecette ? portions[id] : (suiviStock ? stock : null);

  factory Article.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data()!;
    return Article(
      id: d.id,
      nom: m['nom'] as String,
      idCategorie: m['idCategorie'] as String? ?? '',
      prixVente: _int(m['prixVente']),
      type: TypeArticle.values.byName(m['type'] as String? ?? 'revendu'),
      unite: m['unite'] as String? ?? 'unité',
      stock: (m['stock'] as num?) ?? 0,
      seuilAlerte: (m['seuilAlerte'] as num?) ?? 0,
      disponible: m['disponible'] as bool? ?? true,
      actif: m['actif'] as bool? ?? true,
      suiviStock: m['suiviStock'] as bool? ?? true,
      coutMoyen: _int(m['coutMoyen']),
      unitesParCasier: _int(m['unitesParCasier']),
      ordre: _int(m['ordre']),
      nbVentes: _int(m['nbVentes']),
      photoUrl: m['photoUrl'] as String? ?? '',
      aRecette: m['aRecette'] as bool? ?? false,
      consigne: m['consigne'] as bool? ?? false,
      vides: (m['vides'] as num?) ?? 0,
    );
  }

  Map<String, dynamic> toMap() => {
    'nom': nom,
    'idCategorie': idCategorie,
    'prixVente': prixVente,
    'type': type.name,
    'unite': unite,
    'seuilAlerte': seuilAlerte,
    'disponible': disponible,
    'actif': actif,
    'suiviStock': suiviStock,
    'unitesParCasier': unitesParCasier,
    'ordre': ordre,
    'photoUrl': photoUrl,
    'consigne': consigne,
  };
}

/// Un ingrédient d'une fiche technique : « 0,1 kg d'oignons ».
class Ingredient {
  final String idArticle;
  final String nom;
  final num quantite;
  final String unite;
  const Ingredient({required this.idArticle, required this.nom, required this.quantite, this.unite = ''});

  factory Ingredient.fromMap(Map m) => Ingredient(
    idArticle: m['idArticle'] as String,
    nom: m['nom'] as String? ?? '',
    quantite: (m['quantite'] as num?) ?? 0,
    unite: m['unite'] as String? ?? '',
  );

  Map<String, dynamic> toMap() => {'idArticle': idArticle, 'nom': nom, 'quantite': quantite, 'unite': unite};
}

/// Fiche technique d'un plat (collection `recettes`, document = id du plat).
class Recette {
  final String idArticle;
  final List<Ingredient> ingredients;
  const Recette({required this.idArticle, required this.ingredients});

  factory Recette.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) => Recette(
    idArticle: d.id,
    ingredients: ((d.data()?['ingredients'] as List?) ?? const []).cast<Map>().map(Ingredient.fromMap).toList(),
  );
}

/// ouverte → addition (demandée) → facturee → payee | credit.
/// transferee : session fusionnée dans une autre table.
enum StatutSession { ouverte, addition, facturee, payee, credit, fusionnee }

class SessionTable {
  final String id;
  final String? idTable;
  final String numeroTable;
  final String idServeuse;
  final String nomServeuse;
  final DateTime ouverture;
  final StatutSession statut;
  final int total;
  final int couverts;
  final int nbTours;
  final bool aEmporter;
  final Remise? remise;
  final List<String> idsFactures;

  /// Addition demandée par la serveuse, et déjà imprimée à la caisse :
  /// évite de réimprimer l'addition à chaque rechargement de l'écran.
  final DateTime? additionDemandeeLe;
  final DateTime? additionImprimeeLe;
  final int nbImpressionsAddition;
  const SessionTable({
    required this.id,
    required this.idTable,
    required this.numeroTable,
    required this.idServeuse,
    required this.nomServeuse,
    required this.ouverture,
    required this.statut,
    this.total = 0,
    this.couverts = 0,
    this.nbTours = 0,
    this.aEmporter = false,
    this.remise,
    this.idsFactures = const [],
    this.additionDemandeeLe,
    this.additionImprimeeLe,
    this.nbImpressionsAddition = 0,
  });

  bool get enCours =>
      statut == StatutSession.ouverte || statut == StatutSession.addition || statut == StatutSession.facturee;

  factory SessionTable.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data()!;
    return SessionTable(
      id: d.id,
      idTable: m['idTable'] as String?,
      numeroTable: m['numeroTable'] as String? ?? '',
      idServeuse: m['idServeuse'] as String? ?? '',
      nomServeuse: m['nomServeuse'] as String? ?? '',
      ouverture: _date(m['ouverture']),
      statut: StatutSession.values.byName(m['statut'] as String),
      total: _int(m['total']),
      couverts: _int(m['couverts']),
      nbTours: _int(m['nbTours']),
      aEmporter: m['aEmporter'] as bool? ?? false,
      remise: Remise.fromMap(m['remise']),
      idsFactures: List<String>.from(m['idsFactures'] as List? ?? const []),
      additionDemandeeLe: m['additionDemandeeLe'] == null ? null : _date(m['additionDemandeeLe']),
      additionImprimeeLe: m['additionImprimeeLe'] == null ? null : _date(m['additionImprimeeLe']),
      nbImpressionsAddition: _int(m['nbImpressionsAddition']),
    );
  }
}

enum StatutLigne { validee, annulee }

class LigneCommande {
  final String id;
  final String idArticle;
  final String nom;
  final int quantite;
  final int prixUnitaire;
  final String note;
  final int tour;
  final StatutLigne statut;
  final String auteur;
  final DateTime heure;
  final bool offert;
  final String? motifAnnulation;
  final String? validePar;

  /// Ligne déjà affectée à une facture partielle (partage par article).
  final String? idFacture;

  /// Ingrédients déduits à la vente (plat à fiche technique), pour pouvoir
  /// les remettre exactement en stock en cas d'annulation.
  final List<Ingredient> deductions;
  const LigneCommande({
    required this.id,
    required this.idArticle,
    required this.nom,
    required this.quantite,
    required this.prixUnitaire,
    this.note = '',
    required this.tour,
    this.statut = StatutLigne.validee,
    this.auteur = '',
    required this.heure,
    this.offert = false,
    this.motifAnnulation,
    this.validePar,
    this.idFacture,
    this.deductions = const [],
  });

  bool get annulee => statut == StatutLigne.annulee;
  int get montant => annulee || offert ? 0 : quantite * prixUnitaire;
  LigneCalcul get calcul => LigneCalcul(quantite, offert ? 0 : prixUnitaire, annulee: annulee);

  factory LigneCommande.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) => LigneCommande.fromMap(d.id, d.data()!);

  factory LigneCommande.fromMap(String id, Map<String, dynamic> m) => LigneCommande(
    id: id,
    idArticle: m['idArticle'] as String? ?? '',
    nom: m['nom'] as String,
    quantite: _int(m['quantite']),
    prixUnitaire: _int(m['prixUnitaire']),
    note: m['note'] as String? ?? '',
    tour: _int(m['tour']),
    statut: StatutLigne.values.byName(m['statut'] as String? ?? 'validee'),
    auteur: m['auteur'] as String? ?? '',
    heure: _date(m['heure']),
    offert: m['offert'] as bool? ?? false,
    motifAnnulation: m['motifAnnulation'] as String?,
    validePar: m['validePar'] as String?,
    idFacture: m['idFacture'] as String?,
    deductions: ((m['deductions'] as List?) ?? const []).cast<Map>().map(Ingredient.fromMap).toList(),
  );

  Map<String, dynamic> toMap() => {
    'idArticle': idArticle,
    'nom': nom,
    'quantite': quantite,
    'prixUnitaire': prixUnitaire,
    'note': note,
    'tour': tour,
    'statut': statut.name,
    'auteur': auteur,
    'heure': Timestamp.fromDate(heure),
    'offert': offert,
    if (motifAnnulation != null) 'motifAnnulation': motifAnnulation,
    if (validePar != null) 'validePar': validePar,
    if (deductions.isNotEmpty) 'deductions': [for (final d in deductions) d.toMap()],
  };
}

enum StatutFacture { emise, payee, credit }

/// Moyen de paiement choisi à l'encaissement. Les espèces seules passent par
/// le tiroir-caisse : les autres moyens n'entrent pas dans le comptage des
/// billets à la clôture.
enum ModePaiement {
  especes('Espèces'),
  orangeMoney('Orange Money'),
  moovMoney('Moov Money'),
  wave('Wave'),
  carte('Carte bancaire');

  final String libelle;
  const ModePaiement(this.libelle);

  bool get estEspeces => this == ModePaiement.especes;

  static ModePaiement depuis(Object? nom) =>
      ModePaiement.values.where((m) => m.name == nom).firstOrNull ?? ModePaiement.especes;
}

/// Résultat de la saisie d'un paiement à la caisse.
class Paiement {
  final ModePaiement mode;
  final int montantRecu;

  /// Référence de la transaction (Mobile Money, carte), facultative.
  final String reference;
  const Paiement({required this.mode, required this.montantRecu, this.reference = ''});
}

class Facture {
  final String id;
  final String numero;
  final String idSession;
  final String numeroTable;
  final String nomServeuse;
  final String nomCaissier;
  final List<LigneCommande> lignes;
  final int sousTotal;
  final int remise;
  final String? motifRemise;
  final int tva;
  final int total;
  final StatutFacture statut;
  final DateTime date;
  final int montantRecu;
  final int monnaieRendue;
  final String? idArdoise;
  final int nbImpressions;
  final String? partie; // « 1/3 » pour un partage
  const Facture({
    required this.id,
    required this.numero,
    required this.idSession,
    required this.numeroTable,
    required this.nomServeuse,
    required this.nomCaissier,
    required this.lignes,
    required this.sousTotal,
    required this.remise,
    this.motifRemise,
    required this.tva,
    required this.total,
    required this.statut,
    required this.date,
    this.montantRecu = 0,
    this.monnaieRendue = 0,
    this.idArdoise,
    this.nbImpressions = 0,
    this.partie,
  });

  factory Facture.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data()!;
    final lignes = (m['lignes'] as List? ?? const [])
        .cast<Map>()
        .map((l) => LigneCommande.fromMap(l['id'] as String? ?? '', Map<String, dynamic>.from(l)))
        .toList();
    return Facture(
      id: d.id,
      numero: m['numero'] as String,
      idSession: m['idSession'] as String? ?? '',
      numeroTable: m['numeroTable'] as String? ?? '',
      nomServeuse: m['nomServeuse'] as String? ?? '',
      nomCaissier: m['nomCaissier'] as String? ?? '',
      lignes: lignes,
      sousTotal: _int(m['sousTotal']),
      remise: _int(m['remise']),
      motifRemise: m['motifRemise'] as String?,
      tva: _int(m['tva']),
      total: _int(m['total']),
      statut: StatutFacture.values.byName(m['statut'] as String),
      date: _date(m['date']),
      montantRecu: _int(m['montantRecu']),
      monnaieRendue: _int(m['monnaieRendue']),
      idArdoise: m['idArdoise'] as String?,
      nbImpressions: _int(m['nbImpressions']),
      partie: m['partie'] as String?,
    );
  }
}

class MouvementStock {
  final String id;
  final String idArticle;
  final String nomArticle;
  final String type; // vente, entree, perte, inventaire, annulation, ajustement
  final num quantite;
  final String auteur;
  final String motif;
  final DateTime date;
  const MouvementStock({
    required this.id,
    required this.idArticle,
    required this.nomArticle,
    required this.type,
    required this.quantite,
    required this.auteur,
    required this.motif,
    required this.date,
  });
  factory MouvementStock.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data()!;
    return MouvementStock(
      id: d.id,
      idArticle: m['idArticle'] as String? ?? '',
      nomArticle: m['nomArticle'] as String? ?? '',
      type: m['type'] as String,
      quantite: (m['quantite'] as num?) ?? 0,
      auteur: m['auteur'] as String? ?? '',
      motif: m['motif'] as String? ?? '',
      date: _date(m['heureAppareil']),
    );
  }
}

/// Entrée du journal des encaissements : paiement d'une facture ou
/// remboursement d'une ardoise, avec son moyen de paiement.
class Encaissement {
  final String id;
  final DateTime date;

  /// `facture` ou `remboursement_ardoise`.
  final String type;
  final ModePaiement mode;
  final int montant;
  final int montantRecu;
  final int monnaieRendue;
  final String reference;
  final String numeroFacture;
  final String idFacture;
  final String numeroTable;
  final String client;
  final String caissier;
  final String idJournee;
  const Encaissement({
    required this.id,
    required this.date,
    required this.type,
    required this.mode,
    required this.montant,
    this.montantRecu = 0,
    this.monnaieRendue = 0,
    this.reference = '',
    this.numeroFacture = '',
    this.idFacture = '',
    this.numeroTable = '',
    this.client = '',
    this.caissier = '',
    this.idJournee = '',
  });

  bool get estRemboursementArdoise => type == 'remboursement_ardoise';

  /// Ce que le paiement règle : « FAC-2026-000063 » ou « Ardoise · Koné ».
  String get objet => estRemboursementArdoise ? 'Ardoise · $client' : numeroFacture;

  factory Encaissement.depuisMap(String id, Map<String, dynamic> m) => Encaissement(
    id: id,
    date: _date(m['heureAppareil'] ?? m['creeLe']),
    type: m['type'] as String? ?? 'facture',
    // Les remboursements d'ardoise antérieurs n'avaient pas de mode : espèces.
    mode: ModePaiement.depuis(m['modePaiement']),
    montant: _int(m['montant']),
    montantRecu: _int(m['montantRecu']),
    monnaieRendue: _int(m['monnaieRendue']),
    reference: m['referencePaiement'] as String? ?? '',
    numeroFacture: m['numeroFacture'] as String? ?? '',
    idFacture: m['idFacture'] as String? ?? '',
    numeroTable: m['numeroTable'] as String? ?? '',
    client: m['client'] as String? ?? '',
    caissier: m['caissier'] as String? ?? '',
    idJournee: m['idJournee'] as String? ?? '',
  );

  factory Encaissement.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) => Encaissement.depuisMap(d.id, d.data()!);
}

class JourneeCaisse {
  final String id;
  final DateTime ouverture;
  final int fond;
  final int totalEncaisse;

  /// Part des encaissements payée hors espèces (Mobile Money, carte) :
  /// elle n'est pas dans le tiroir et sort du total théorique à compter.
  final int totalHorsEspeces;
  final int totalTheorique;
  final int? totalCompte;
  final int? ecart;
  final String caissier;
  final bool verrouillee;
  final DateTime? cloture;
  const JourneeCaisse({
    required this.id,
    required this.ouverture,
    required this.fond,
    required this.totalEncaisse,
    this.totalHorsEspeces = 0,
    required this.totalTheorique,
    this.totalCompte,
    this.ecart,
    required this.caissier,
    required this.verrouillee,
    this.cloture,
  });

  /// Espèces encaissées : ce qui doit se trouver dans le tiroir en plus du fond.
  int get totalEspeces => totalEncaisse - totalHorsEspeces;
  factory JourneeCaisse.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data()!;
    return JourneeCaisse(
      id: d.id,
      ouverture: _date(m['ouverture']),
      fond: _int(m['fond']),
      totalEncaisse: _int(m['totalEncaisse']),
      totalHorsEspeces: _int(m['totalHorsEspeces']),
      totalTheorique: _int(m['totalTheorique']),
      totalCompte: m['totalCompte'] == null ? null : _int(m['totalCompte']),
      ecart: m['ecart'] == null ? null : _int(m['ecart']),
      caissier: m['caissier'] as String? ?? '',
      verrouillee: m['verrouillee'] as bool? ?? false,
      cloture: m['cloture'] == null ? null : _date(m['cloture']),
    );
  }
}

class Ardoise {
  final String id;
  final String client;
  final String telephone;
  final int montantDu;
  final List<String> idsFactures;
  final DateTime creeLe;
  const Ardoise({
    required this.id,
    required this.client,
    required this.telephone,
    required this.montantDu,
    required this.idsFactures,
    required this.creeLe,
  });
  factory Ardoise.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data()!;
    return Ardoise(
      id: d.id,
      client: m['client'] as String,
      telephone: m['telephone'] as String? ?? '',
      montantDu: _int(m['montantDu']),
      idsFactures: List<String>.from(m['idsFactures'] as List? ?? const []),
      creeLe: _date(m['heureAppareil']),
    );
  }
}

enum TypeValidation { annulation, remise, offert, ajustement }

enum StatutValidation { enAttente, validee, refusee }

class DemandeValidation {
  final String id;
  final TypeValidation type;
  final String demandeur;
  final String motif;
  final Map<String, dynamic> detail;
  final StatutValidation statut;
  final String? valideur;
  final DateTime date;
  const DemandeValidation({
    required this.id,
    required this.type,
    required this.demandeur,
    required this.motif,
    required this.detail,
    required this.statut,
    this.valideur,
    required this.date,
  });
  factory DemandeValidation.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data()!;
    return DemandeValidation(
      id: d.id,
      type: TypeValidation.values.byName(m['type'] as String),
      demandeur: m['demandeur'] as String? ?? '',
      motif: m['motif'] as String? ?? '',
      detail: Map<String, dynamic>.from(m['detail'] as Map? ?? const {}),
      statut: StatutValidation.values.byName(m['statut'] as String),
      valideur: m['valideur'] as String?,
      date: _date(m['heureAppareil']),
    );
  }
}

class EntreeAudit {
  final String id;
  final String employe;
  final String appareil;
  final String action;
  final String detail;
  final DateTime date;
  const EntreeAudit({
    required this.id,
    required this.employe,
    required this.appareil,
    required this.action,
    required this.detail,
    required this.date,
  });
  factory EntreeAudit.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data()!;
    return EntreeAudit(
      id: d.id,
      employe: m['employe'] as String? ?? '',
      appareil: m['appareil'] as String? ?? '',
      action: m['action'] as String? ?? '',
      detail: m['detail'] as String? ?? '',
      date: _date(m['heureAppareil']),
    );
  }
}
