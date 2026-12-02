import 'impression.dart';

/// Ce que fait CE poste de caisse quand la serveuse demande l'addition.
enum ModeImpression {
  automatique('Automatique', 'Ordinateur avec imprimante reliée : l’addition sort toute seule.'),
  confirmation(
    'Avec confirmation',
    'Tablette ou téléphone : une fenêtre propose d’imprimer l’addition d’un seul geste.',
  ),
  desactivee('Pas d’imprimante ici', 'Ce poste prévient seulement ; l’addition s’imprime ailleurs ou à la main.');

  final String libelle;
  final String detail;
  const ModeImpression(this.libelle, this.detail);
}

/// Réglages d'impression propres à l'appareil (gardés dans le navigateur) :
/// une caisse peut être un ordinateur, une tablette ou un téléphone.
class ReglagesImpression {
  final ModeImpression mode;

  /// Largeur du rouleau : 0 = automatique (celle du papier de l'imprimante),
  /// ou forcée à 80 mm (comptoir) / 58 mm (Bluetooth de poche).
  final int largeurPapier;
  const ReglagesImpression({required this.mode, required this.largeurPapier});

  static const _cleMode = 'amani.impression.mode';
  static const _cleLargeur = 'amani.impression.largeur';

  /// Par défaut : largeur automatique ; ordinateur → impression automatique,
  /// tablette / téléphone → avec confirmation.
  factory ReglagesImpression.charger() {
    final mobile = estAppareilMobile();
    final mode = ModeImpression.values.where((m) => m.name == lireReglageLocal(_cleMode)).firstOrNull;
    final largeur = int.tryParse(lireReglageLocal(_cleLargeur) ?? '');
    return ReglagesImpression(
      mode: mode ?? (mobile ? ModeImpression.confirmation : ModeImpression.automatique),
      largeurPapier: largeur == 58 || largeur == 80 ? largeur! : 0,
    );
  }

  void enregistrer() {
    ecrireReglageLocal(_cleMode, mode.name);
    ecrireReglageLocal(_cleLargeur, '$largeurPapier');
  }

  ReglagesImpression copier({ModeImpression? mode, int? largeurPapier}) =>
      ReglagesImpression(mode: mode ?? this.mode, largeurPapier: largeurPapier ?? this.largeurPapier);
}
