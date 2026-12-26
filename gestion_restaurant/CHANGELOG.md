# Journal des versions

Format : `majeure.mineure.correctif` (section 9.1 du cahier des charges). La version de l'application est dans `pubspec.yaml` ; la version proposée aux appareils se règle dans `serveur/.env` (`VERSION_DERNIERE`, `VERSION_MINIMALE`).

## 2.4.0 — Paiements par mode (espèces, Wave, Orange Money…)

### Caisse
- Nouvel onglet **Paiements** : historique de tous les paiements (factures et remboursements d'ardoises) avec l'heure, la facture, la table, le caissier, le **mode de paiement** et la référence de la transaction.
- Période au choix : aujourd'hui, hier, 7 derniers jours, ce mois.
- **Total par mode** (montant, nombre de paiements, part du total) et **filtre par mode** : « Wave · 2 » n'affiche que les paiements Wave et leur total.
- **Journée** : le détail par mode remplace la ligne « dont Mobile Money / carte ». Le ticket de clôture imprime aussi ce détail.

### Rapports (jour / semaine / mois)
- Nouvelle carte **Paiements par mode** : combien a été payé en espèces, par Wave, Orange Money, Moov Money et carte, avec la part de chaque mode et l'évolution par rapport à la période précédente.
- Export **Excel** : nouvelle feuille « Paiements » (totaux par mode + liste détaillée). Export **PDF** : nouvelle section « Paiements par mode ».

### Rapport complet (PDF)
- Synthèse : encaissements par mode de paiement.
- Factures : nouvelle colonne **Paiement**.
- Caisse : tableau des totaux par mode, colonnes **Mode** et **Référence** dans la liste des encaissements.
- **Correctifs** : les ventes à crédit (ardoises) n'étaient pas comptées dans le chiffre d'affaires du rapport complet, et les avoirs étaient ajoutés au résultat au lieu d'être retirés.

- Les remboursements d'ardoise sont comptés en espèces (comme dans le comptage de la caisse).
- Seule l'application LWS est à remplacer (serveur inchangé). Les paiements déjà enregistrés apparaissent avec leur mode.

## 2.3.2 — Tables bloquées à la caisse

- **Correctif** : une table dont **tous les articles ont été annulés** (0 F) restait bloquée à la caisse (« Addition demandée » ou « En cours ») sans aucun bouton. La caisse affiche maintenant **« Fermer la table »** dès qu'il ne reste rien à facturer ni à encaisser ; la table redevient libre en salle. La fermeture est notée dans le journal d'audit.
- **Correctif** : une table **facturée en plusieurs fois** (partage par article) ou dont le reste a été annulé après une facture partielle ne se libérait pas après le paiement. Elle se libère maintenant automatiquement dès que toutes ses factures sont réglées et qu'il ne reste plus d'article à facturer.
- Les tables déjà bloquées (comme celles du 16/12) se débloquent avec le nouveau bouton « Fermer la table ».
- Seule l'application LWS est à remplacer (serveur inchangé).

## 2.3.1 — Zones et tables : modifier, déplacer, supprimer

- **Zones** (menu des trois points) : renommer, monter / descendre (ordre d'affichage), supprimer. À la suppression, les tables de la zone sont **déplacées vers une autre zone** ou **supprimées avec elle**.
- **Tables** (toucher une table) : modifier le numéro, la zone et le nombre de places, désactiver / réactiver, supprimer.
- Sécurités : tables occupées non supprimables ni renommables, noms de zone et numéros de table uniques, actions notées dans le journal d'audit. Les anciennes factures gardent le numéro de table.
- Seule l'application LWS est à remplacer (serveur inchangé).

## 2.3.0 — Réinitialisation sécurisée, historique des appareils

### Appareils
- La page **Appareils** sépare les **appareils actifs** et l'**historique des appareils retirés**.
- Retrait avec **motif** (Perdu, Volé, Remplacé, En panne, Plus utilisé, Lié en double + précision).
- **Fiche d'un appareil** : liaison (type, poste, date et heure, dernière activité) et retrait (date et heure, auteur, appareil d'où il a été retiré, motif, durée d'utilisation). Le retrait est noté dans le journal d'audit.

### Réinitialisation (Contrôle → Réinitialisation)
- **Réinitialiser cet appareil** : efface sa copie locale et la retélécharge (rien n'est effacé ailleurs). Code PIN exigé.
- **Réinitialiser les données du restaurant** : « Effacer l'activité » (option stock à zéro) ou « Tout effacer ». Comptes, appareils et paramètres toujours gardés.
- Sécurité : administrateur connecté en ligne, mot EFFACER, **code PIN vérifié par le serveur** (blocage 15 min après 5 erreurs, 10 essais / 15 min), copie archivée sur le serveur, historique des réinitialisations.
- Tous les appareils effacent automatiquement leur copie locale à leur prochaine connexion ; les écritures antérieures sont refusées par le serveur.

### Hébergement
- **Serveur ET application à mettre à jour** (nouvelles colonnes et tables créées automatiquement au démarrage).
- Guide PDF : `GUIDE_REINITIALISATION_APPAREILS.pdf`.

## 2.2.0 — Addition et facture séparées, moyens de paiement

### Caisse
- **Addition imprimée automatiquement** au poste de caisse dès que la serveuse la demande : toutes les consommations de la table, regroupées par article (« 5 × Flag »), couverts, heure d'arrivée, total « À PAYER », mention « Ce document n'est pas une facture ». Bouton « Imprimer / Réimprimer l'addition » (la réimpression est marquée).
- **Facture imprimée après le paiement** : numéro, date, table, serveuse, caissier, détail, sous-total, remise, TVA, total, **moyen de paiement**, référence de transaction, montant reçu, monnaie rendue, tampon « PAYÉE ». Le duplicata reprend le moyen de paiement.
- **Moyens de paiement** : Espèces, Orange Money, Moov Money, Wave, Carte bancaire. Hors espèces : montant exact, référence facultative, rien à rendre.
- **Caisse sur ordinateur, tablette ou téléphone** : réglage « Imprimante » propre à chaque appareil (icône imprimante de l'en-tête). Ordinateur : addition imprimée toute seule. Tablette / téléphone : fenêtre « Addition demandée · Table X → Imprimer l'addition » (le système demande toujours un geste pour imprimer). « Pas d'imprimante ici » : simple alerte. Ticket d'essai.
- Impression fiable sur Android, iPhone et iPad : seul le ticket sort sur le papier (plus l'écran entier).
- **Largeur du papier automatique** : addition et facture prennent la largeur du rouleau de l'imprimante, 58 mm comme 80 mm ; largeur forçable à 58 ou 80 mm si besoin.
- Écran caisse adapté au téléphone (en-tête, caisse fermée, boutons).
- Clôture : seules les espèces sont attendues dans le tiroir (« Espèces attendues ») ; la part Mobile Money / carte est affichée à part.

### Hébergement
- Aucune modification du serveur alwaysdata : seule l'application LWS est à remplacer.

## 2.0.0 — PWA, serveur Node.js + MySQL, refonte « Signature Amani »

### Architecture
- Application web installable (PWA) sur Android et Windows, à la place de l'APK et de Firebase.
- Serveur Node.js (Express) + MySQL : API, droits d'écriture vérifiés, synchronisation en temps réel (écoute longue), alertes de stock, rapport du jour, journal d'audit.
- Hors ligne : copie locale IndexedDB, file d'attente persistante (conservée au redémarrage), incréments sans conflit, service worker (démarrage sans internet).

### Comptes et sécurité
- Seul l'administrateur connecté en ligne crée, modifie ou supprime un compte ; au moins un administrateur garanti.
- Codes personnels de 6 à 10 chiffres, codes trop simples refusés, un code par employé, blocage 15 min après 5 erreurs, empreinte PBKDF2-SHA256 salée.
- Codes de liaison de 8 caractères ; appareil retiré : données effacées.
- Hébergement durci : HTTPS, CSP, HSTS, limitation des requêtes, pare-feu, fail2ban, MySQL local, sauvegarde quotidienne.

### Design
- Nouvelle identité « Signature Amani » : nuit de forêt et sable, orange braise et or, police de marque Fraunces, motif Kita, boutons pilules.
- Écran de connexion avec panneau de marque, slogan « Le goût de l'Afrique, la signature AMANI » et prestations.
- Nouvelles cartes de tables (tables actives mises en avant) et cartes employés.
- Menu de démonstration : cuisine ivoirienne et boissons locales.

## 1.0.0 — première livraison

### Service
- Plan de salle temps réel par zone (libre / occupée / addition), prise de commande en 3 touches, tours horodatés, notes, articles indisponibles grisés, favoris, transfert, fusion, vente à emporter.
- Demande d'addition avec alerte sonore à la caisse ; demande d'annulation avec motif.

### Caisse
- Ticket provisoire automatique, pré-addition, facture numérotée sans trou (FAC-AAAA-NNNNNN), ticket thermique 80 mm.
- Pavé d'encaissement (billets cumulés, monnaie à rendre), partage par article ou en parts égales, ardoises, duplicata.
- Ouverture et clôture par comptage des billets et pièces, écart, journée verrouillée.

### Stock
- Déduction automatique à la vente, livraisons en casiers, coût moyen, pertes, inventaire validé, seuils, rupture automatique, fiches techniques des plats, consignes, historique.

### Administration
- Menu, tables et zones, employés, appareils (liaison par QR code, retrait à distance), paramètres, validations, avoirs, journal d'audit, tableau de bord, rapports jour / semaine / mois avec export Excel et PDF.

### Serveur
- Cloud Functions : liaison des appareils, élévation administrateur par PIN vérifié côté serveur, retrait, alertes de stock, notifications de validation, rapport du jour, sauvegarde quotidienne.
- Règles Firestore testées sur l'émulateur.

### Design
- Identité « Chez les Amani » (orange, vert forêt, crème), thèmes sombre (salle) et clair (caisse, administration), animations (rebond, compteurs, cascade, halo d'alerte, Hero carte de table → en-tête), chiffres à chasse fixe.

### Hors ligne
- Copie locale Firestore, file d'attente, indicateur « Hors ligne – N en attente », stock par incréments sans conflit.
