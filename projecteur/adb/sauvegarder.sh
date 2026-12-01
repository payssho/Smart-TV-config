#!/usr/bin/env bash
# Copie COMPLÈTE de l'eMMC du projecteur vers le PC, en LECTURE SEULE
# (ADR 0025). Possible sans root parce que le firmware laisse
# /dev/block/mmcblk0 lisible par tous (brw-rw-rw-, relevé du 2026-12-01).
# Prérequis de toute idée de flash. Environ 7,8 Go sur le PC, compter 15 à
# 40 min en USB. Reprend là où elle s'est arrêtée si on la relance.
#   projecteur/adb/sauvegarder.sh            # dans etat/sauvegarde-emmc/
#   projecteur/adb/sauvegarder.sh <dossier>  # ailleurs (disque externe…)
# Copie « à chaud » : les partitions système sont fidèles, les données
# d'applis peuvent bouger pendant la copie.
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=commun.sh
source "$(dirname "$0")/commun.sh"
verifier_adb

dossier="${1:-$ETAT/sauvegarde-emmc}"
mkdir -p "$dossier"
image="$dossier/mmcblk0.img"
bloc=$((1024 * 1024))     # 1 Mio
morceau=64                # Mio par transfert : un transfert long peut caler

secteurs="$(sh_proj cat /sys/block/mmcblk0/size)"
[[ "$secteurs" =~ ^[0-9]+$ ]] || die "taille de l'eMMC illisible ($secteurs)."
total=$((secteurs * 512))
total_mio=$(((total + bloc - 1) / bloc))
echo "eMMC : $total octets ($total_mio Mio) -> $image"

taille_fichier() { if [[ -f "$1" ]]; then wc -c <"$1" | tr -d ' '; else echo 0; fi; }

# Reprise : on repart du dernier Mio complet.
deja="$(taille_fichier "$image")"
debut=$((deja / bloc))
if ((deja % bloc)); then
  truncate -s $((debut * bloc)) "$image"
fi

for ((i = debut; i < total_mio; i += morceau)); do
  n=$((total_mio - i < morceau ? total_mio - i : morceau))
  attendu=$(((i + n) * bloc))
  ((attendu > total)) && attendu=$total
  # exec-out : flux binaire brut ; le texte de dd part vers /dev/null côté
  # projecteur, sinon il se mêlerait aux octets.
  # timeout : un transfert USB peut caler sans rendre la main (vu le 1/12).
  timeout 300 adb exec-out "dd if=/dev/block/mmcblk0 bs=$bloc skip=$i count=$n 2>/dev/null" >>"$image" || true
  obtenu="$(taille_fichier "$image")"
  if ((obtenu != attendu)); then
    truncate -s $((i * bloc)) "$image"
    die "transfert incomplet au Mio $i ($obtenu au lieu de $attendu). Relancer : la copie reprendra ici."
  fi
  printf '\r%d / %d Mio' $((i + n)) "$total_mio"
done
echo

# Empreintes : celle du PC doit égaler celle calculée sur le projecteur.
echo "Empreinte SHA-256 (PC puis projecteur, plusieurs minutes)…"
local_sum="$(sha256sum "$image" | cut -d' ' -f1)"
distant_sum="$(sh_proj sha256sum /dev/block/mmcblk0 | cut -d' ' -f1)"
{
  echo "date=$(date -Iseconds)"
  echo "octets=$total"
  echo "sha256_pc=$local_sum"
  echo "sha256_projecteur=$distant_sum"
  sh_proj ls -l /dev/block/by-name/
} >"$dossier/empreinte.txt"
if [[ "$local_sum" == "$distant_sum" ]]; then
  echo "Sauvegarde vérifiée : $image (détails dans empreinte.txt)."
else
  echo "Empreintes différentes : normal pour userdata qui bouge (copie à chaud)."
  echo "Les partitions système se vérifient une à une avant tout usage."
fi
