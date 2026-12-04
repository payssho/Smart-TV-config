#!/usr/bin/env bash
# Recopie l'app du téléphone (telephone/, la source, ADR 0028) dans un clone
# de payssho/Home-device-manager : app/ et son workflow. Ne commite rien :
# relire le diff, puis committer et ouvrir la PR dans ce dépôt-là.
#
#   scripts/telephone/recopier-dans-hdm.sh ../Home-device-manager
set -euo pipefail

racine="$(cd "$(dirname "$0")/../.." && pwd)"
cible="${1:?Usage : $0 <clone de Home-device-manager>}"

if [[ ! -d "$cible/.git" ]]; then
  echo "Pas un clone git : $cible" >&2
  exit 1
fi

# Fichiers suivis par git seulement : ni build/, ni .dart_tool/, ni clés.
mkdir -p "$cible/app"
find "$cible/app" -mindepth 1 -maxdepth 1 -exec rm -rf {} +
git -C "$racine" archive --prefix=app/ HEAD:telephone | tar -x -C "$cible"

# Même workflow, adapté au dossier app/ et aux tags de l'autre dépôt.
mkdir -p "$cible/.github/workflows"
sed -e 's,telephone/,app/,g' \
  -e 's,working-directory: telephone,working-directory: app,' \
  -e 's,name: Téléphone,name: App mobile,' \
  -e 's,telephone-v,v,' \
  -e 's,group: telephone-,group: app-,' \
  -e 's,(ADR 0028),(source : payssho/Smart-TV-config telephone/\, ADR 0028),' \
  "$racine/.github/workflows/telephone.yml" >"$cible/.github/workflows/app.yml"

echo "Recopié depuis $(git -C "$racine" rev-parse --short HEAD) dans $cible/app."
