import '../models/modeles.dart';

/// Total et nombre de paiements pour un moyen de paiement.
class TotalMode {
  final ModePaiement mode;
  int montant = 0;
  int nombre = 0;
  TotalMode(this.mode);
}

/// Totaux par moyen de paiement (espèces, Wave, Orange Money…).
class TotauxModes {
  /// Un total par moyen de paiement, dans l'ordre de [ModePaiement.values].
  final List<TotalMode> modes;
  const TotauxModes(this.modes);

  int get total => modes.fold(0, (s, m) => s + m.montant);
  int get nombre => modes.fold(0, (s, m) => s + m.nombre);
  int get horsEspeces => modes.where((m) => !m.mode.estEspeces).fold(0, (s, m) => s + m.montant);
  TotalMode de(ModePaiement m) => modes.firstWhere((t) => t.mode == m);

  /// Moyens réellement utilisés, du plus gros montant au plus petit.
  List<TotalMode> get utilises =>
      modes.where((m) => m.nombre > 0).toList()..sort((a, b) => b.montant.compareTo(a.montant));

  /// Part d'un moyen dans le total (0 à 1).
  double part(TotalMode m) => total == 0 ? 0 : m.montant / total;
}

TotauxModes totauxParMode(Iterable<Encaissement> encaissements) {
  final modes = [for (final m in ModePaiement.values) TotalMode(m)];
  for (final e in encaissements) {
    final t = modes[e.mode.index];
    t.montant += e.montant;
    t.nombre++;
  }
  return TotauxModes(modes);
}
