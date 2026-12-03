#!/usr/bin/env bash
# Coupe le débogage adb à la fin d'une séance (ADR 0025). Sur les HY300 Pro
# H713, adb écoute sur le port TCP 5555 à chaque démarrage : laissé actif, il
# donne un shell du projecteur à tout appareil du réseau local.
#   projecteur/adb/couper-adb.sh   # coupe adb (USB et réseau)
# Pour revenir : Options pour les développeurs > Débogage USB, sur le projecteur.
set -euo pipefail
# shellcheck source-path=SCRIPTDIR source=commun.sh
source "$(dirname "$0")/commun.sh"
verifier_adb

echo "Port adb réseau actuel : $(sh_proj getprop service.adb.tcp.port)"
sh_proj settings put global adb_wifi_enabled 0 || true
# La connexion tombe pendant cette commande : c'est le signe que c'est fait.
sh_proj settings put global adb_enabled 0 || true
echo "Débogage adb coupé. Le réactiver depuis les Options pour les développeurs."
