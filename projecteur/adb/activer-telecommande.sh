#!/usr/bin/env bash
# Active (ou coupe) la télécommande du téléphone sur le projecteur (ADR 0027) :
# le service d'accessibilité du lanceur Veilleuse, qui ouvre le port TCP 8765
# aux téléphones appairés. Sans root : réglages « secure » écrits par adb.
#   projecteur/adb/activer-telecommande.sh            # simulation
#   projecteur/adb/activer-telecommande.sh --appliquer
#   projecteur/adb/activer-telecommande.sh --annuler  # coupe le service
# Les autres services d'accessibilité déjà actifs sont gardés tels quels.
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=commun.sh
source "$(dirname "$0")/commun.sh"

SERVICE="fr.veilleuse.lanceur/fr.veilleuse.lanceur.TelecommandeService"
mode="${1:-simulation}"
case "$mode" in
  simulation | --appliquer | --annuler) ;;
  *) die "option inconnue : $mode (--appliquer ou --annuler)" ;;
esac
verifier_adb

sh_proj pm list packages fr.veilleuse.lanceur | grep -q . ||
  die "lanceur Veilleuse absent : installer-lanceur.sh d'abord."

actuels="$(sh_proj settings get secure enabled_accessibility_services)"
[[ "$actuels" == "null" ]] && actuels=""
echo "Services actifs : ${actuels:-aucun}"

# Liste sans notre service, séparateur « : » comme Android.
autres="$(tr ':' '\n' <<<"$actuels" | grep -v -x -F "$SERVICE" | grep -v '^$' | paste -sd: - || true)"

if [[ "$mode" == "--annuler" ]]; then
  nouveaux="$autres"
else
  nouveaux="${autres:+$autres:}$SERVICE"
fi
echo "Après : ${nouveaux:-aucun}"

if [[ "$mode" == "simulation" ]]; then
  echo "Simulation : rien n'a changé. Relancer avec --appliquer."
  exit 0
fi

journal="$ETAT/journal-telecommande-$(horodatage).txt"
echo "avant=$actuels" >"$journal"
if [[ -z "$nouveaux" ]]; then
  sh_proj settings delete secure enabled_accessibility_services >/dev/null
  sh_proj settings put secure accessibility_enabled 0
else
  sh_proj settings put secure enabled_accessibility_services "$nouveaux"
  sh_proj settings put secure accessibility_enabled 1
fi
echo "apres=$nouveaux" >>"$journal"
echo "Fait (journal : $journal)."
[[ "$mode" == "--appliquer" ]] &&
  echo "Ouvrir « Projecteur » dans Home device manager : un code s'affiche sur le mur."
