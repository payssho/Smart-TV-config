# Projecteur HY300 Pro : mieux sous son Android d'origine

Chantier séparé de la box S905X3. But : un projecteur plus fluide et une
interface « veilleuse » que Marius modifie à son goût, **sans perdre aucune
fonction** (trapèze, mise au point, Wi-Fi, Bluetooth, Netflix, Canal+,
YouTube) et **sans root ni flash**. Le pourquoi est dans
l'[ADR 0025](../docs/adr/0025-ameliorer-le-projecteur-sous-android-sans-root.md).

## L'appareil (relevé adb du 2026-12-01)

HY300Pro, build `UI_Veng.projector.20240716.173712`, **Android 11 en 32 bits**
(`armeabi-v7a`), plateforme `ares` (Allwinner H713), **954 Mo de RAM**
(environ 310 à 350 Mo libres, `low_ram` et zram de 840 Mo déjà actifs),
`/data` 4,3 Go dont 3,2 Go libres, pas de root, correctifs de février 2022.
La fiche AliExpress (Android 14, H726) ne correspond pas. Lanceur d'origine :
`com.htc.htclauncherhighenglishd08` (58 Mo au repos). Plus gros consommateurs
au repos : Play Store (190 Mo quand il met à jour), services Google, magasin
du fabricant `com.htc.storeos` (61 Mo), lanceur d'origine.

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
| 0 bis | Copie complète de l'eMMC (lecture seule, 7,8 Go) | `adb/sauvegarder.sh` | rien à défaire |
| 1 | Inventaire (lecture seule) | `adb/inventaire.sh` | rien à défaire |
| 2 | Allègement : simulation puis application | `adb/alleger.sh`, puis `--appliquer` | `adb/restaurer.sh` |
| 3 | Réglages de performance | `adb/regler-perf.sh`, puis `--appliquer` | `adb/regler-perf.sh --annuler` |
| 4 | Entretien (caches, compilation, quelques minutes) | `adb/regler-perf.sh --entretien` | rien à défaire |
| 5 | Lanceur Veilleuse | `adb/installer-lanceur.sh app-release.apk` | `adb/installer-lanceur.sh --origine` |
| 5 bis | Télécommande du téléphone (ADR 0027) | `adb/activer-telecommande.sh`, puis `--appliquer` | `adb/activer-telecommande.sh --annuler` |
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

## Premier passage (2026-12-01)

Sauvegarde complète faite sur le PC de Marius (7 818 182 656 octets ; les 17
partitions système vérifiées une à une contre le projecteur). Allègement :
13 paquets désactivés, aucun refus. Animations à 0,5. Mémoire disponible au
repos : **313 Mo avant, 483 Mo après** (+169 Mo), sans redémarrage.

## Netflix et ménage final (2026-12-01 / 02)

Le premier allègement avait coïncidé avec la panne de Netflix ; tout a été
réactivé, puis Marius a installé la version téléphone récente
(`com.netflix.mediaclient`). La version TV (`com.netflix.ninja`) ne marche pas
ici : le projecteur n'a que Widevine L3 et elle exige un appareil certifié L1.
Ménage refait par groupes, Netflix testé après chacun, aucun coupable :
26 paquets désactivés (plus NFC d'origine). Mémoire disponible après
redémarrage : **482 Mo** (313 Mo au départ). Miracast gardé.

## Flasher un firmware ? Pas maintenant

- Le menu **Local Upgrade** n'installe que des `update.zip` signés par le
  fabricant : impossible d'y passer une image modifiée par nous.
- Magcubic ne publie **aucun firmware officiel** pour le build
  `UI_Veng.projector.20240716`. Les images qui circulent (androidpctv.com,
  forums XDA) viennent de tiers, pour d'autres lots du HY300 Pro H713, au
  format image Allwinner (câble USB A-A, bouton de flash, PhoenixSuit), et
  certaines sont rootées. Rien ne garantit que télécommande, trapèze et dalle
  y soient bien reconnus.
- Une **sauvegarde complète** est possible sans root : l'eMMC est lisible
  par tous (`brw-rw-rw-`, relevé du 2026-12-01). `sauvegarder.sh` la copie
  par morceaux vérifiés. Sans cette sauvegarde, pas de flash. Revers : toute
  appli installée peut lire le disque entier, donc applis de confiance
  seulement.
- Conditions pour en reparler : un paquet officiel Magcubic du même lot, une
  sauvegarde complète vérifiée, l'accord explicite de Marius, et une nouvelle
  ADR.

## Contenu

- `adb/` : scripts bash sans root. `inventaire.sh`, `mesurer.sh` et
  `sauvegarder.sh` ne font que lire ; les autres simulent par défaut.
- `lanceur/` : appli Flutter Android (`fr.veilleuse.lanceur`), déclarée écran
  d'accueil et appli TV. Dessinée en 1280 × 720, identité veilleuse, police
  Bricolage Grotesque, navigation croix + OK + retour. Retour ne quitte
  jamais. C'est ici qu'on modifie l'interface.

## Vérifier sans le projecteur

```sh
cd projecteur/lanceur
flutter test          # rangement, focus, Play Store, Ambiance, Réglages, Retour
flutter analyze
```

L'APK se construit en CI (le conteneur de l'agent n'a pas de SDK Android).

## Reste à faire avec le vrai projecteur

- Confirmer que `com.htc.htcsettings/com.htc.activity.ProjectionActivity`
  ouvre bien le trapèze (le lanceur essaie ensuite `ProjectionActivity2`
  et `3`), et chercher l'écran de mise au point (`com.htc.closedialog`).
- Vérifier que la tuile HDMI ouvre `com.softwinner.vis/.VideoInputActivity`
  (sinon `com.softwinner.awsource/.MainActivity`) et que Recopie lance
  Miracast.
- Décider du sort de `com.htc.htcotaupdate` (mise à jour du fabricant) et
  tester `com.htc.closedialog` avant de l'alléger.
- Télécommande du téléphone : activation par adb, code affiché au mur,
  pointeur et défilement dans Netflix, croix dans Canal+ et YouTube.
- Lampes : diffusion WiZ en Wi-Fi, connexion BLE au ruban iStrip+.
- Vérifier que la touche Accueil de la télécommande mène bien à Veilleuse ;
  sinon, piste d'un service d'accessibilité qui la redirige (sans root).
