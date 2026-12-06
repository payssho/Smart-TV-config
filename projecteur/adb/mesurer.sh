#!/usr/bin/env bash
# Mesure, en LECTURE SEULE, la mémoire du projecteur et du lanceur actif
# (ADR 0025). À lancer au repos sur l'écran d'accueil, avant et après chaque
# changement, et à garder dans etat/ pour comparer.
#   projecteur/adb/mesurer.sh
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=commun.sh
source "$(dirname "$0")/commun.sh"
verifier_adb

fichier="$ETAT/mesure-$(horodatage).txt"
lanceur="$(sh_proj cmd package resolve-activity --brief \
  -a android.intent.action.MAIN -c android.intent.category.HOME | tail -n 1)"
paquet="${lanceur%%/*}"
{
  echo "== $(date -Iseconds)"
  # Filtre côté PC : adb shell recolle les arguments, un « | » partirait
  # dans le shell du projecteur.
  sh_proj cat /proc/meminfo | grep -E 'MemTotal|MemAvailable|SwapTotal|SwapFree'
  echo "Paquets désactivés : $(sh_proj pm list packages -d | wc -l)"
  echo "Lanceur : $lanceur"
  # PSS total du lanceur (seuil de repli : 90 Mo pour Veilleuse).
  sh_proj dumpsys meminfo "$paquet" | grep -E 'TOTAL PSS|TOTAL:' | head -n 1 || true
} | tee "$fichier"
echo "Gardé dans $fichier"
