#!/usr/bin/env bash
# Mise à jour du serveur Amani sur alwaysdata, directement depuis GitHub.
#
#   curl -fsSL https://raw.githubusercontent.com/Levi0116/app_chezAmani/ccr-b949e204-ndtvoi/gestion_restaurant/serveur/deploiement/mettre-a-jour.sh | bash
#
# Garde le fichier .env (réglages) et la base de données. L'ancienne version
# est conservée dans ~/amani-serveur.ancien (retour arrière possible).
set -euo pipefail
DEPOT="${AMANI_DEPOT:-Levi0116/app_chezAmani}"
BRANCHE="${AMANI_BRANCHE:-ccr-b949e204-ndtvoi}"
URL="https://raw.githubusercontent.com/${DEPOT}/${BRANCHE}/gestion_restaurant/livraison/amani-serveur-alwaysdata.tar.gz"

cd ~
echo "→ Téléchargement de la nouvelle version…"
if ! curl -fL --retry 3 -o amani-serveur-alwaysdata.tar.gz "$URL"; then
  echo "✗ Téléchargement impossible. Le dépôt GitHub ${DEPOT} est-il bien PUBLIC ?" >&2
  exit 1
fi
tar -tzf amani-serveur-alwaysdata.tar.gz >/dev/null || { echo "✗ Fichier téléchargé illisible." >&2; exit 1; }

if [ -d amani-serveur ]; then
  echo "→ Sauvegarde de l'ancienne version dans ~/amani-serveur.ancien"
  rm -rf amani-serveur.ancien
  cp -a amani-serveur amani-serveur.ancien
fi

echo "→ Installation…"
tar -xzf amani-serveur-alwaysdata.tar.gz
rm -f amani-serveur-alwaysdata.tar.gz
cd amani-serveur
[ -f .env ] || { echo "✗ Fichier .env absent : lancez d'abord « npm run configurer »." >&2; exit 1; }
npm run migrer --silent

VERSION=$(node -p "require('./package.json').version")
echo ""
echo "✅ Serveur ${VERSION} installé et base à jour."
echo "   Dernière étape : interface alwaysdata → Web → Sites → icône « Redémarrer »."
echo "   Puis vérifiez https://chezamani.alwaysdata.net/api/sante"
