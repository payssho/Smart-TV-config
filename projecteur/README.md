# Projecteur HY300 Pro : mieux sous son Android d'origine

Chantier séparé de la box S905X3. But : un projecteur plus fluide et une
interface « veilleuse » que Marius modifie à son goût, **sans perdre aucune
fonction** (trapèze, mise au point, Wi-Fi, Bluetooth, Netflix, Canal+,
YouTube) et **sans root ni flash**. Le pourquoi est dans
l'[ADR 0025](../docs/adr/0025-ameliorer-le-projecteur-sous-android-sans-root.md).

## L'appareil (relevé adb du 2026-12-01)

HY300Pro, build `UL_Veng.projector.20240716.173712`, **Android 11 en 32 bits**
(`armeabi-v7a`), plateforme `ares` (Allwinner H713), **954 Mo de RAM**
(environ 347 Mo libres au repos), `/data` 4,3 Go dont 3 Go libres, pas de
root. La fiche AliExpress (Android 14, H726) ne correspond pas.

## Ce qu'on fait, et ce que ça demande

| Levier | Sans root (adb) | Effet attendu |
|---|---|---|
| Lanceur « Veilleuse » (Regarder / Ambiance / Réglages) | oui | interface sobre, modifiable à volonté, moins d'applis au démarrage |
| Désactiver publicité, télémétrie et magasin du fabricant | oui, réversible | RAM libérée, moins de réveils et de trafic |
| Animations à 0,5, scans Wi-Fi / Bluetooth permanents coupés | oui, réversible | interface plus vive |
| Vider les caches, compiler les applis à l'avance | oui | applis qui démarrent plus vite |
| Couper adb après chaque séance | oui | ferme le port 5555 ouvert à tout le réseau |
| zram, `ro.config.low_ram`, gouverneur CPU, retrait dans `/system` | **non** (root ou image modifiée) | gains réels mais risque de brique et de perdre Widevine / Canal+ : écarté |

Le lanceur d'origine reste installé : il héberge peut-être le trapèze.

## Plan, étape par étape

Chaque étape se défait. Rien ne s'applique sans `--appliquer`.

| # | Étape | Commande | Retour arrière |
|---|---|---|---|
| 0 | Mesure de départ (lecture seule) | `adb/mesurer.sh` | rien à défaire |
| 1 | Inventaire (lecture seule) | `adb/inventaire.sh` | rien à défaire |
| 2 | Allègement : simulation puis application | `adb/alleger.sh`, puis `--appliquer` | `adb/restaurer.sh` |
| 3 | Réglages de performance | `adb/regler-perf.sh`, puis `--appliquer` | `adb/regler-perf.sh --annuler` |
| 4 | Entretien (caches, compilation, quelques minutes) | `adb/regler-perf.sh --entretien` | rien à défaire |
| 5 | Lanceur Veilleuse | `adb/installer-lanceur.sh app-release.apk` | `adb/installer-lanceur.sh --origine` |
| 6 | Mesure après | `adb/mesurer.sh` | rien à défaire |
| 7 | Fin de séance | `adb/couper-adb.sh` | réactiver le débogage dans les Options développeur |

Filet ultime : la réinitialisation d'usine réactive toutes les applis
système désactivées (elle efface aussi les comptes et les applis installées).

Sous Windows, lancer les scripts depuis **Git Bash** (fourni avec Git pour
Windows) ou WSL, avec `adb` dans le `PATH`. Les scripts exigent un seul
appareil branché (`ANDROID_SERIAL` sinon) et gardent sauvegardes, mesures et
journaux dans `adb/etat/` (ignoré par git).

Le lanceur se télécharge dans les artefacts du workflow « Projecteur »
(`lanceur-veilleuse-apk`). Il est construit pour `armeabi-v7a` seul. Seuil de
repli vers un lanceur natif Kotlin : plus de **90 Mo de PSS** au repos.

## Flasher un firmware ? Pas maintenant

- Le menu **Local Upgrade** n'installe que des `update.zip` signés par le
  fabricant : impossible d'y passer une image modifiée par nous.
- Magcubic ne publie **aucun firmware officiel** pour le build
  `UL_Veng.projector.20240716`. Les images qui circulent (androidpctv.com,
  forums XDA) viennent de tiers, pour d'autres lots du HY300 Pro H713, au
  format image Allwinner (câble USB A-A, bouton de flash, PhoenixSuit), et
  certaines sont rootées. Rien ne garantit que télécommande, trapèze et dalle
  y soient bien reconnus.
- Une **sauvegarde complète** est peut-être possible sans root : sur un autre
  HY300 Pro H713, le disque eMMC est lisible par adb. L'inventaire le vérifie
  (section « Droits sur l'eMMC »). Sans cette sauvegarde vérifiée, pas de flash.
- Conditions pour en reparler : un paquet officiel Magcubic du même lot, une
  sauvegarde complète vérifiée, l'accord explicite de Marius, et une nouvelle
  ADR.

## Contenu

- `adb/` : scripts bash sans root. `inventaire.sh` et `mesurer.sh` ne font que
  lire ; les autres simulent par défaut.
- `lanceur/` : appli Flutter Android (`fr.veilleuse.lanceur`), déclarée écran
  d'accueil et appli TV. Dessinée en 1280 × 720, identité veilleuse, police
  Bricolage Grotesque, navigation croix + OK + retour. Retour ne quitte
  jamais. C'est ici qu'on modifie l'interface.

## Vérifier sans le projecteur

```sh
cd projecteur/lanceur
flutter test          # 6 tests : rangement, focus, Ambiance, Réglages, Retour
flutter analyze
```

L'APK se construit en CI (le conteneur de l'agent n'a pas de SDK Android).

## Reste à faire avec le vrai projecteur

- Sortie de `inventaire.sh` : liste des paquets, mémoire par processus,
  lanceur d'origine, droits sur l'eMMC.
- Remplir `ciblesTrapeze` et `ciblesMiseAuPoint` dans
  `lanceur/lib/donnees/catalogue.dart`, et resserrer les motifs larges de
  `paquets-proteges.txt`.
- Vérifier que la touche Accueil de la télécommande mène bien à Veilleuse ;
  sinon, piste d'un service d'accessibilité qui la redirige (sans root).
