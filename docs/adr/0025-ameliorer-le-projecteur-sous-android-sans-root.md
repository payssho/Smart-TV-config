# 0025. Améliorer le projecteur HY300 Pro sous son Android d'origine, sans root

- Statut : proposée
- Date : 2026-11-19, revue le 2026-12-01 (faits relevés par adb)

## Contexte

Marius possède un projecteur Magcubic HY300 Pro, dalle native 1280 × 720.
La première version de cette ADR reprenait la fiche AliExpress (Android 14,
SoC H726). Le relevé adb du 2026-12-01 sur l'appareil réel la contredit :

| Propriété | Valeur relevée |
|---|---|
| Modèle | `HY300Pro` |
| Build | `UI_Veng.projector.20240716.173712` |
| Android | 11, espace utilisateur 32 bits (`armeabi-v7a`) |
| Plateforme | `ares` (Allwinner `sun50iw12p1`, c'est-à-dire H713), applis `com.softwinner.*` |
| Mémoire | 954 Mo, environ 310 à 350 Mo disponibles ; `ro.config.low_ram=true` et zram de 840 Mo déjà actifs |
| Stockage | 8 Go, `/data` 4,3 Go dont 3 Go libres |
| Sécurité | `ro.secure=1`, pas de `su`, correctifs de février 2022, `/dev/block/mmcblk0` lisible par tous (`brw-rw-rw-`) |
| Lanceur d'origine | `com.htc.htclauncherhighenglishd08` (58 Mo de PSS au repos) |
| Mise à jour | menu « Local Upgrade » qui lit un `update.zip` sur clé USB |

C'est donc un HY300 Pro de la génération H713 (4 × Cortex-A53, Mali-G31 MP2),
le modèle le plus documenté par la communauté. Un relevé public sur un
HY300 Pro+ H713 d'un autre lot (build `projector.20250325`, dépôt
`caglarsayin/hy300pro-plus-toolkit`) apporte trois points utiles, à vérifier
sur l'appareil de Marius :

- le débogage adb réseau est forcé sur le port TCP 5555 à chaque démarrage :
  tout appareil du réseau local peut alors ouvrir un shell sur le projecteur ;
- des composants du fabricant font de la publicité, de la télémétrie ou des
  téléchargements en tâche de fond (`com.htc.expandsdk`,
  `com.htc.eventuploadservice`, `com.htc.storeos`,
  `com.hotack.screensaversdk`, `com.htc.htcotaupdate`,
  `android.rockchip.update.service`) ; le lanceur d'origine y est
  `com.htc.spectraos` ;
- le disque eMMC entier y est lisible par l'utilisateur `shell`, ce qui
  permettrait une sauvegarde complète sans root.

Le projecteur fait des choses qu'aucun autre OS ne sait refaire sur ce
matériel : trapèze et mise au point motorisée (appli et pilotes du
fabricant), Wi-Fi, Bluetooth, audio, Netflix, Canal+ et YouTube avec leurs
DRM (Widevine L3). Linux est écarté (étude du 2026-11-11 : seul un projet de
recherche sur H713, rien d'utilisable au quotidien). Marius veut un projecteur
plus fluide et une interface qu'il modifie à son goût. Règles qui
s'appliquent : aucun contournement de DRM (ADR 0003), navigation 100 %
télécommande (ADR 0009), identité « veilleuse » (ADR 0013).

Ce que permet un `adb shell` sans root sur Android 11 (utilisateur `shell`) :

- `pm disable-user --user 0` : couper une appli système pour l'utilisateur,
  réversible par `pm enable` ; `pm uninstall -k --user 0` la masque,
  réversible par `cmd package install-existing` ;
- `settings put global|secure|system` : échelles d'animation, scans Wi-Fi et
  Bluetooth permanents, économiseur d'écran, débogage adb ;
- `cmd package set-home-activity` ou `cmd role add-role-holder
  android.app.role.HOME` : choisir le lanceur par défaut ;
- `cmd package compile`, `cmd package bg-dexopt-job`, `pm trim-caches` ;
- `am set-standby-bucket`, `cmd appops` : brider une appli qu'on garde.

Ce qui demande un accès plus profond : modifier `/system` ou `/vendor`,
changer les propriétés `ro.*`, régler la taille du zram et le gouverneur CPU,
retirer pour de bon le lanceur du fabricant. Le fabricant a déjà activé
`low_ram` et le zram : le gain qu'on attendait du root sur ce point est déjà
acquis. Le
bootloader se déclare verrouillé et `vbmeta` est signé.

## Options envisagées

1. **Lanceur custom + allègement adb + réglages, sans root.** Une appli
   Flutter déclarée écran d'accueil (`HOME` / `LEANBACK_LAUNCHER`), reprise de
   l'interface de la télé (3 onglets Regarder / Ambiance / Réglages), que
   Marius modifie et réinstalle à volonté. Les fonctions du fabricant restent
   en place et s'ouvrent depuis l'onglet Réglages. Tout se défait depuis un
   PC, sans flash. Inconvénient : le lanceur d'origine reste installé, la
   touche Accueil peut y être câblée.
2. **Lanceur natif Kotlin / Compose for TV.** Plus léger qu'un moteur
   Flutter (de l'ordre de 30 à 50 Mo de RAM en moins), mais on ne réutilise
   ni le code ni les tests de `ui/`.
3. **Lanceur existant (Projectivy, FLauncher) + allègement.** Rapide, mais
   pas l'identité veilleuse ni la liberté de tout redessiner.
4. **Flash d'une image complète** (`update.zip` du menu Local Upgrade, ou
   image Allwinner par câble USB A-A et outil PhoenixSuit). Le menu Local
   Upgrade n'accepte que des paquets signés par le fabricant : on ne peut pas
   y passer une image à nous. Aucun firmware officiel du build
   `UI_Veng.projector.20240716` n'est publié par Magcubic ; les images qui
   circulent (androidpctv.com, forums) viennent de tiers, pour d'autres lots,
   parfois rootées. Risques : télécommande, trapèze ou dalle mal reconnus,
   brique, perte de Widevine. Rien ne justifie ce risque tant que l'option 1
   n'est pas mesurée.
5. **Root (Magisk sur `boot_a` par fastboot).** Un propriétaire l'a réussi
   sur un autre build H713, mais sans chemin de restauration testé, avec un
   slot B vide et un risque de casser Canal+. Écarté.

## Décision

Option 1. Dans `projecteur/` : des scripts adb sans root (inventaire en
lecture seule, allègement et réglages réversibles, journaux, restauration,
coupure du débogage réseau) et un lanceur Flutter « Veilleuse » construit
pour `armeabi-v7a` seul. Pas de root, pas de flash.

L'option 2 reste le repli si le lanceur Flutter coûte trop sur 954 Mo :
seuil abaissé à **90 Mo de PSS au repos** (`dumpsys meminfo
fr.veilleuse.lanceur`), soit le quart de la mémoire disponible relevée.

## Conséquences

- Tout se défait depuis un PC : `restaurer.sh` rejoue le journal de
  l'allègement, `regler-perf.sh --annuler` remet les réglages,
  `installer-lanceur.sh --origine` remet le lanceur d'origine. En dernier
  recours, la réinitialisation d'usine réactive les applis système.
- La liste protégée (trapèze, mise au point, HDMI, Wi-Fi, Bluetooth,
  Google Play, Widevine, Netflix, Canal+, YouTube, lanceur d'origine) passe
  avant tout, même si un paquet est mis par erreur dans la liste à alléger.
- La liste à alléger part des composants publicitaires et de télémétrie
  connus sur H713 ; ceux qui n'existent pas sur ce build sont ignorés. Elle
  se complète avec l'inventaire du vrai firmware.
- Le débogage adb se coupe après chaque séance (`couper-adb.sh`) : laissé
  ouvert sur le port 5555, il donne un shell à tout le réseau local.
- APK en 32 bits seul : moins lourd à installer et à charger que l'APK
  universel. Pas de fond animé lourd, rendu en 1280 × 720.
- Sauvegarde : l'eMMC étant lisible par tous, `sauvegarder.sh` en fait une
  copie complète sans root, en lecture seule. Le revers : n'importe quelle
  appli installée peut lire tout le disque ; n'installer que des applis de
  confiance.
- Flash : envisageable seulement avec un paquet officiel Magcubic du même
  lot, après une sauvegarde complète vérifiée, et avec l'accord explicite de
  Marius. Ce sera une nouvelle ADR.
- À surveiller : la touche Accueil. Si elle mène toujours au lanceur
  d'origine, piste sans root : un service d'accessibilité qui la redirige.
- On reviendrait sur cette décision si Magcubic publie un firmware officiel
  pour ce lot, ou si une méthode de root sûre, restaurable et compatible
  Widevine apparaît pour le H713.
