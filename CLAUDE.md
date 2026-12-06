# CLAUDE.md

Projet personnel de Marius : OS de télé maison sur box Amlogic S905X3 (4/32 Go), noyau mainline, interface Flutter via flutter-pi. La box est aussi le hub domotique de la maison (dépôt voisin `payssho/Home-device-manager`). Répondre, commenter le code et écrire l'interface en français.

## Règles

- Ne jamais écrire sur l'eMMC de la box (Android d'origine, sert au double démarrage pour Netflix/Canal+) sans accord explicite de Marius (ADR 0003). Les scripts du dépôt ne touchent qu'à la SD ou à l'USB.
- Aucun contournement de DRM. Widevine L3 uniquement, récupéré légalement (ADR 0003).
- Usages prioritaires : YouTube et Twitch dans notre OS, Netflix et Canal+ sous Android (ADR 0014).
- Cible 1080p, Ethernet d'abord (ADR 0001, 0002). Navigation 100 % télécommande : croix + OK + retour, focus toujours visible, aucune dépendance au tactile ou à la souris (ADR 0009).
- Le contrat gRPC/Protobuf vit dans Home-device-manager, pas ici (ADR 0012).
- L'interface reprend l'identité « veilleuse » de l'app (tokens de thème, police Bricolage Grotesque) (ADR 0013).
- Matériel rejeté, ne pas reproposer : S905X4/Tanix X4, clés Fire TV/certifiées, Raspberry Pi 5, Rockchip RK3528, Allwinner H313 (ADR 0001).
- Builds Buildroot complets (1–2 h, 15–25 Go) : en GitHub Actions ou sous WSL2 chez Marius, jamais dans le conteneur de l'agent. Ce qui se teste sans la box se teste sans la box (flutter test, QEMU).
- Un ADR par choix technique non trivial dans `docs/adr/` (index dans `docs/adr/README.md`). Une ADR acceptée ne se réécrit pas : on la remplace.
- Une issue = une branche = une PR (`Closes #n`), CI verte avant fusion.

## Commandes

- Vérifs locales de la CI : `scripts/ci/verifier.sh` (shellcheck, markdownlint, index des ADR).
- Milestones GitHub (une par phase, issues rangées par label `phase-N`) : `scripts/github/creer-milestones.sh` (CLI gh).
- Diagnostic matériel (sur la box sous Armbian, lecture seule) : `sudo scripts/materiel/diagnostic.sh > rapport.txt`.
- Prévisu de l'interface : `maquette/banc-interface.html`, publiée comme page Claude (voir `maquette/README.md`).
- Interface Flutter : `cd ui && flutter test` ; prévisu publiable : `scripts/previsu/construire.sh` (ADR 0015, détail dans `ui/README.md`).
- Banc mémoire 2 Go / 4 Go : `scripts/emulation/lancer.sh` (Docker, environ 12 min, ADR 0016, résultats dans `docs/emulation-memoire.md`).
- Projecteur HY300 Pro (Android d'origine, ADR 0025) : `cd projecteur/lanceur && flutter test` ; scripts adb sans root dans `projecteur/adb/` (Android 11, 32 bits, 954 Mo ; `mesurer.sh` et `inventaire.sh` en lecture seule d'abord, `couper-adb.sh` en fin de séance ; télécommande du téléphone : `activer-telecommande.sh`, ADR 0027 ; lampes ADR 0026 ; voir `projecteur/README.md`).
- App téléphone « Ma maison » : `cd telephone && flutter test` ; APK et release par le workflow `Téléphone` à chaque push sur main (ADR 0028). Après fusion, recopier dans Home-device-manager : `scripts/telephone/recopier-dans-hdm.sh <clone>`.
- (à remplir : build Buildroot, test QEMU, flash SD)

## Arborescence

- `docs/` : vision, architecture, roadmap, plan de réalisation (jalons, budget mémoire), ADR, matériel.
- `maquette/` : banc de prévisu HTML de l'interface (profils 2 Go et 4 Go).
- `scripts/` : outils shell (CI, diagnostic matériel, plus tard image et flash).
- `ui/` : app Flutter TV (onglets, ambiances, feu de cheminée), testable sans la box.
- `projecteur/` : chantier séparé, projecteur HY300 Pro sous son Android d'origine (lanceur Flutter « Veilleuse », scripts adb sans root).
- `telephone/` : app Android du téléphone (lampes + télécommande), source de vérité recopiée dans Home-device-manager (ADR 0028).
- À venir : `buildroot/` (arbre `BR2_EXTERNAL`, phase 3).

## Matériel validé

- Télé : Philips 1080p (modèle exact à relever), HDMI 1 ARC + HDMI 2, CEC « EasyLink ». Box sur HDMI 2.
- Box : pas encore commandée (2026-11-03).
- (à remplir après la phase 1 : modèle reçu, DTB, CEC, IR, Wi‑Fi, vidéo ; détail dans `docs/materiel.md`)
