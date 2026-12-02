/// Hors navigateur (tests) : pas d'imprimante liée.
Future<bool> imprimerHtml(String html) async => false;

String? lireReglageLocal(String cle) => null;
void ecrireReglageLocal(String cle, String valeur) {}

/// Téléphone ou tablette (pas d'impression silencieuse possible).
bool estAppareilMobile() => false;
