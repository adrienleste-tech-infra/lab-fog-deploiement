#!/usr/bin/env bash
# Calcule (ou vérifie) l'empreinte SHA-256 des fichiers d'une image FOG.
# Usage : registre-sha256.sh creer  <nom-image>
#         registre-sha256.sh verifier <nom-image>
set -euo pipefail
ACTION="${1:?creer|verifier}"
IMAGE="${2:?nom-image}"
DIR="/images/${IMAGE}"
REG="/images/registre/${IMAGE}.sha256"

[ -d "$DIR" ] || { echo "Image introuvable : $DIR" >&2; exit 1; }
mkdir -p /images/registre
cd "$DIR"

case "$ACTION" in
  creer)    sha256sum -- * > "$REG" && echo "Registre créé : $REG" ;;
  verifier) sha256sum -c --quiet "$REG" && echo "INTEGRITE OK : $IMAGE" ;;
  *)        echo "Action inconnue : $ACTION" >&2; exit 2 ;;
esac
