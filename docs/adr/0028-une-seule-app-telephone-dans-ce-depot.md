# 0028. Une seule app téléphone, « Ma maison », gardée dans ce dépôt

- Statut : proposée
- Date : 2026-12-04

## Contexte

Deux bouts d'app Android vivaient pour le même Galaxy S25 :

- l'app **Home device manager** (dépôt `payssho/Home-device-manager`,
  `app/`) : lampes iStrip+ en Bluetooth LE, ampoules WiZ en UDP, identité
  « veilleuse », 33 tests, release de l'APK à chaque push sur `main` ;
- la **télécommande des écrans Veilleuse**, écrite dans ce projet pour le
  lanceur du projecteur (ADR 0027) mais poussée dans la PR #1 de l'autre
  dépôt : pavé tactile, croix, applis, texte, appairage par code, mDNS.

Le serveur de la télécommande vit ici (`projecteur/lanceur`, `Serveur.kt`),
et la box télé en aura un aussi. Marius veut une seule app, rangée avec
l'OS qu'elle pilote, mais garder son dépôt Home device manager à jour, et
pouvoir installer l'app sur le S25 directement depuis GitHub.

## Options envisagées

1. **App dans ce dépôt (`telephone/`), recopiée telle quelle dans
   Home-device-manager (`app/`).** Le protocole et son client changent dans
   le même dépôt, dans la même PR ; l'autre dépôt reste à jour par une
   recopie scriptée.
2. **App dans Home-device-manager seul**, comme avant. Chaque changement du
   protocole demande deux PR dans deux dépôts, dans le bon ordre.
3. **Paquet Dart partagé** (dépendance git d'un dépôt vers l'autre). Propre
   sur le papier, mais deux CI à synchroniser et des versions à épingler
   pour un seul utilisateur.

## Décision

Option 1.

- **Source** : `telephone/` de ce dépôt. Base : l'app Home device manager
  (lampes, drivers, état, thème), plus la télécommande de la PR #1 de
  Home-device-manager, renommée pour tout écran Veilleuse (`telecommande/`,
  `ui/telecommande_screen.dart`). Le serveur de référence reste `Serveur.kt`.
- **Recopie** : `scripts/telephone/recopier-dans-hdm.sh` copie `telephone/`
  dans `app/` d'un clone de Home-device-manager et y pose le même
  workflow. On ne modifie jamais `app/` là-bas directement.
- **Identité Android inchangée** : paquet `com.payssho.home_device_manager`,
  nom « Ma maison », pour que la nouvelle version remplace l'ancienne.
- **Code de version** : minutes depuis le 2026-01-01 à la date du commit,
  donc croissant quel que soit le dépôt qui construit l'APK.
- **Flutter 3.50.0 figé**, `material_ui` (ADR 0022), AGP 9.3.1 comme le
  lanceur, pour que l'app se construise aussi sur le PC de Marius.
- **Interface** : identité veilleuse (ADR 0013), en plus sobre. Accueil =
  titre, une ligne par lumière, et en bas sous le pouce Télécommande,
  Tout éteindre, Ajouter. Télécommande = pavé tactile (ou croix) qui prend
  l'écran, rail de défilement, quatre touches rondes, Applis et volume.
  Appairage : quatre grandes cases pour le code. Aucun texte d'aide qui
  reste à l'écran.
- **CI** : workflow `Téléphone` (format, analyse, tests, APK). Sur `main`,
  release `telephone-v2.0.<n°>` avec `ma-maison.apk`. Clé de signature
  fixe si les secrets `ANDROID_KEYSTORE_*` existent, sinon clé de debug.

## Conséquences

- Un changement du protocole de télécommande se fait dans une seule PR, ici,
  avec le serveur et le client.
- Home-device-manager devient un miroir : sa PR #1 est remplacée, et ses
  releases continuent (même workflow), mais il faut relancer la recopie après
  chaque fusion de `telephone/`.
- Deux dépôts peuvent publier un APK : le code de version par date garde
  l'ordre, mais sans clé de signature fixe commune, passer d'un APK de
  l'un à l'autre demande de désinstaller d'abord.
- Le hub Rust de la box (ADR 0012) reste prévu dans Home-device-manager ;
  l'app lui parlera depuis `telephone/`.
- À vérifier sur le S25 : appairage avec le projecteur, pavé et rail dans
  Netflix, annonce mDNS sur la Livebox, lampes réelles.
