# 0029. Télécommande : agir par l'arbre d'accessibilité, gestes en repli

- Statut : proposée
- Date : 2026-12-06

## Contexte

Le 6/12, Marius signale que la télécommande de l'app « Ma maison » marche
mal : le défilement ne fait rien, et toucher le pavé tactile ne clique pas.
L'audit de toutes les touches (PR de ce jour, tableau dans la description)
trouve plusieurs causes, côté téléphone et côté projecteur :

- le **clic** n'agissait que si le pointeur était affiché ; or il se cache
  après 6 s sans bouger et n'existe pas avant le premier glissé. Toucher le
  pavé sans l'avoir bougé juste avant ne faisait donc rien. Côté téléphone,
  un toucher où le doigt bougeait de 18 à 36 px était perdu (ni toucher ni
  glissé pour Flutter) ;
- le **défilement** n'était qu'un glissement simulé (`dispatchGesture`) de
  280 ms. Chaque glissement annule celui en cours : un geste à deux doigts,
  qui en envoie plusieurs, s'annulait lui-même. Et les listes faites pour la
  télécommande ignorent souvent ces glissements ;
- la **croix** et **OK** passaient par `focusSearch` de l'arbre
  d'accessibilité, toujours vide dans une interface Flutter : dans le
  lanceur lui-même, la croix ne faisait rien. Ailleurs, quand l'appli ne
  sait pas répondre, rien ne se passait non plus ;
- **Écrire** exigeait un champ qui ait déjà le focus, et ne lançait pas la
  recherche ;
- une **liaison coupée en silence** (téléphone en veille, Wi‑Fi perdu)
  laissait l'app afficher « connecté » en avalant toutes les touches.

Android 11 sans root interdit toujours d'injecter des touches dans une autre
appli (ADR 0027).

## Options envisagées

1. **Garder les gestes simulés partout** et seulement les enchaîner sans
   qu'ils s'annulent. Simple, mais reste à la merci des applis qui ignorent
   les touchers simulés ou n'ont pas de défilement tactile.
2. **Agir d'abord par l'arbre d'accessibilité** (cliquer l'élément sous le
   pointeur, demander à la liste de défiler, déplacer le focus soi-même),
   et ne simuler un toucher qu'à défaut. Plus de code, mais c'est le langage
   que comprennent toutes les applis Android, Flutter compris.
3. **adb depuis le téléphone** pour injecter de vraies touches : écarté dans
   l'ADR 0027 (appairage adb, accès shell complet, lenteur).

## Décision

Option 2, dans `TelecommandeService` :

- **Clic** : le pointeur réapparaît à sa dernière position (il ne revient
  plus au centre après s'être caché). On clique l'élément cliquable le plus
  profond sous le pointeur, dans la fenêtre la plus haute ; à défaut on
  touche l'écran. Pointeur jamais placé : le clic vaut OK et montre le
  pointeur au centre.
- **Défilement** : action « défiler » de la liste sous le pointeur (ou au
  centre), directionnelle si l'élément l'annonce, sinon avant / arrière
  seulement si la liste défile dans le bon axe (une rangée horizontale de
  Netflix ne doit pas glisser de côté quand on descend). Une action par
  quart de seconde au plus. À défaut seulement, glissement simulé, jamais
  par-dessus un glissement en cours.
- **Croix et OK** : quand l'écran d'accueil Veilleuse est devant (même
  processus que le service), on lui remet de vraies touches
  `KEYCODE_DPAD_*` par `Activity.dispatchKeyEvent`, comme la télécommande
  d'origine. Ailleurs : `focusSearch`, puis repli géométrique (élément
  focalisable le plus proche dans la direction). OK sans focus clique sous
  le pointeur s'il est affiché.
- **Écrire** : champ qui a le focus, sinon premier champ visible, puis
  « Entrée » (`ACTION_IME_ENTER`, Android 11) pour lancer la recherche.
- Les décisions sans Android (voisin de la croix, choix de l'action de
  défilement, trajet du glissement) vivent dans `Navigation.kt`, testées sur
  la JVM en CI (`:app:testReleaseUnitTest`).
- **Téléphone** : le clic du pavé est décidé au lever du doigt (court, moins
  de 24 px), plus par le « toucher » de Flutter ; au retour dans l'app, une
  liaison qui semble ouverte est vérifiée par un `ping` (2 s), et reprise
  sinon ; une écriture qui échoue passe la liaison à « déconnecté ».

Le protocole (ADR 0027) ne change pas : un téléphone ancien marche avec le
nouveau lanceur, et inversement.

## Conséquences

- Clic, défilement, croix et OK marchent dans le lanceur, dans les applis
  Android classiques et dans celles qui ignorent les touchers simulés.
- Un défilement par action avance d'environ une page, moins finement qu'un
  glissé du doigt. Le glissement reste en repli pour les pages web et les
  vues sans liste.
- Le service lit davantage l'arbre d'accessibilité, mais seulement quand le
  téléphone envoie une commande : rien au repos.
- Lecture/pause passe toujours par la session média active : sans appli
  vidéo ouverte, Android peut relancer la dernière appli qui jouait du son.
- À vérifier sur le projecteur : Netflix, YouTube, Canal+, Deezer et le
  lanceur, touche par touche (liste dans la PR).
