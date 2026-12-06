# 0027. Télécommande du téléphone par un service d'accessibilité

- Statut : proposée
- Date : 2026-12-02

## Contexte

Marius veut piloter le projecteur depuis son Galaxy S25, dans l'app Home
device manager : croix, OK, retour, accueil, volume, lancer une appli, et
surtout un **pavé tactile** pour déplacer un pointeur et un **bouton de
défilement**. Dans Netflix (version téléphone, la seule qui marche sur ce
projecteur, ADR 0025), la télécommande d'origine ne permet pas de descendre
dans les rangées de films ; elle a déjà un mode souris et un mode croix.

Ce que permet Android 11 sans root :

- injecter des touches (`KEYCODE_DPAD_*`) dans une autre appli : **non**
  (permission `INJECT_EVENTS` réservée au système) ;
- toucher l'écran à la place de l'utilisateur : **oui**, par un service
  d'accessibilité (`dispatchGesture`) ;
- retour, accueil, applis récentes : **oui**, `performGlobalAction` ;
- déplacer le focus : **en partie**, en lisant l'arbre d'accessibilité
  (`focusSearch`) ; les touches de croix globales n'arrivent qu'en
  Android 13 ;
- dessiner un pointeur par-dessus tout : **oui**, fenêtre
  `TYPE_ACCESSIBILITY_OVERLAY`, sans permission de superposition ;
- lecture, pause, volume : **oui**, `AudioManager`, sans permission.

Un service d'accessibilité s'active d'habitude à la main dans les réglages.
Ici, adb (déjà ouvert, ADR 0025) peut l'activer :
`settings put secure enabled_accessibility_services`.

## Options envisagées

1. **Service d'accessibilité dans l'APK du lanceur**, qui ouvre un petit
   serveur TCP sur le réseau local. Un seul APK à installer, un service
   qu'Android garde en vie même quand Netflix prend la mémoire.
2. **Serveur dans le moteur Flutter du lanceur.** Le moteur s'endort ou est
   tué dès qu'une appli vidéo passe devant, avec 954 Mo de RAM : la
   télécommande disparaîtrait au pire moment.
3. **adb depuis le téléphone** (`input keyevent`, `input swipe`). Marche
   pour tout, mais demande d'appairer adb sur le téléphone, laisse un accès
   shell complet, et chaque commande prend 100 à 300 ms.
4. **Appli de télécommande existante** (Google TV, CetusPlay…). Pas dans
   Home device manager, pas de pavé tactile fiable sur ce firmware.

## Décision

Option 1. `TelecommandeService` (Kotlin, `projecteur/lanceur/android`) :

- **Réseau** : TCP sur le port 8765, un objet JSON par ligne (UTF-8),
  annoncé en mDNS sous `_veilleuse._tcp`. Le téléphone peut aussi saisir
  l'adresse IP à la main.
- **Appairage** : le téléphone envoie `{"t":"bonjour","jeton":…}`. Jeton
  inconnu : le projecteur affiche un code à 4 chiffres, répond
  `{"t":"code"}`, et attend `{"t":"code","code":"1234"}` (5 essais). Bon
  code : `{"t":"ok","jeton":"<32 hex>","nom":…,"version":1}`, jeton gardé
  des deux côtés. Rien d'autre n'est accepté avant.
- **Commandes** :

  | Message | Effet |
  |---|---|
  | `{"t":"souris","dx":…,"dy":…}` | déplace le pointeur (pixels, il se cache après 6 s) |
  | `{"t":"clic"}` | clique sous le pointeur (ADR 0029) |
  | `{"t":"defiler","sens":"bas","force":1}` | glisse le doigt (bas, haut, gauche, droite) |
  | `{"t":"touche","nom":"retour"}` | retour, accueil, recents, haut, bas, gauche, droite, ok, lecture, suivant, precedent, avance, recul, volume+, volume-, muet |
  | `{"t":"texte","valeur":"…"}` | remplit le champ qui a le focus (recherche) |
  | `{"t":"applis"}` | renvoie la liste des applis lançables |
  | `{"t":"lancer","paquet":"…"}` | lance une appli |
  | `{"t":"lampes","liste":[…]}` | donne au lanceur les lampes du téléphone (ADR 0026) |
  | `{"t":"ping"}` | renvoie `{"t":"pong"}` (toutes les 30 s) |

- **Activation** : `projecteur/adb/activer-telecommande.sh --appliquer`
  (garde les autres services d'accessibilité, journalise, `--annuler`
  défait). La tuile « Téléphone » des Réglages ouvre aussi l'écran
  d'accessibilité.
- Le lanceur vise Android 11 seul (`minSdk = 30`).

## Conséquences

- Le mode souris et le défilement marchent dans toutes les applis, Netflix
  compris, puisque ce sont de vrais gestes à l'écran.
- La croix et OK passent par l'arbre d'accessibilité : fiables dans les
  applis pensées pour la télécommande, inégaux ailleurs. Le mode souris
  prend alors le relais.
- Sécurité : le port 8765 n'accepte rien sans code vu sur le mur, ou sans
  jeton déjà donné. Il ne donne ni shell ni fichiers. Le réseau reste
  celui où adb est déjà ouvert (choix de Marius du 2026-12-02).
- Un service d'accessibilité voit le contenu de l'écran : celui-ci n'écoute
  aucun événement et ne lit l'écran qu'à la demande du téléphone. À
  réexaminer si Google Play Protect ou une mise à jour s'en plaint.
- À vérifier sur le projecteur : activation par adb sur ce firmware, gestes
  dans Netflix, focus dans Canal+ et YouTube, annonce mDNS sur la Livebox.
