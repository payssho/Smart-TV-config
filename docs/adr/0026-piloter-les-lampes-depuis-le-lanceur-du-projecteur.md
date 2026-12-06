# 0026. Piloter les lampes depuis le lanceur du projecteur

- Statut : proposée
- Date : 2026-12-02

## Contexte

Marius veut commander ses lumières depuis l'écran d'accueil « Veilleuse » du
projecteur (ADR 0025) : des ampoules WiZ (Wi-Fi local, JSON sur UDP) et un
ruban iStrip+ (Bluetooth basse consommation, trames AES fixes). Les pilotes
existent déjà, testés, dans l'app Home device manager (`app/lib/core`,
`app/lib/drivers`, dépôt voisin). Le hub Rust qui doit un jour les porter
pour toute la maison (ADR 0012) n'existe pas encore.

Contraintes du projecteur : 954 Mo de RAM, pas d'écran tactile, Android 11,
pas de root. Le ruban iStrip+ n'accepte qu'une connexion BLE à la fois, et le
téléphone de Marius le pilote aussi.

## Options envisagées

1. **Copier les pilotes Dart de Home device manager dans le lanceur.**
   Mêmes protocoles, mêmes tests. Inconvénient : deux copies à garder
   alignées jusqu'au hub.
2. **Paquet Dart partagé** (dépôt git commun aux deux apps). Une seule
   copie, mais il faut d'abord découper Home device manager, que Marius
   veut refondre plus tard : trop tôt.
3. **Passer par le téléphone** : le lanceur demande au téléphone d'allumer.
   Le projecteur ne marche alors plus sans le téléphone à portée.
4. **Attendre le hub (ADR 0012).** Rien avant des mois.

## Décision

Option 1. `projecteur/lanceur/lib/lumieres/core` et `drivers` sont des
copies conformes de Home device manager (commit noté dans
`lib/lumieres/README.md`), avec leurs tests. Le lanceur ajoute seulement
`maison.dart` : liste des lampes, quatre scènes (Film, Tamisé, Lumière,
Éteindre), recherche des ampoules WiZ par diffusion UDP.

- Aucune connexion gardée : chaque commande ouvre le pilote, envoie l'état
  complet et referme. Le ruban reste libre pour le téléphone, et rien ne
  tourne en fond pendant un film.
- Les ampoules WiZ se trouvent seules sur le réseau. L'adresse du ruban
  iStrip+ vient du téléphone (envoi de la liste des lampes par la
  télécommande, ADR 0027) : pas de balayage BLE, donc pas de permission de
  localisation à accorder sur le projecteur.
- Un blanc est donné en Kelvin pour WiZ et en RGB pour iStrip+, qui ne
  connaît pas la température.

## Conséquences

- Corriger un protocole dans Home device manager d'abord, puis recopier.
  Quand le hub existera, le lanceur lui parlera en gRPC et ces copies
  disparaîtront.
- Nouvelles permissions Android : réseau (`INTERNET`) et Bluetooth
  (`BLUETOOTH`, `BLUETOOTH_ADMIN` jusqu'à Android 11, `BLUETOOTH_CONNECT`
  au-delà). Deux dépendances : `flutter_blue_plus` et `pointycastle`, aux
  mêmes versions que Home device manager.
- À vérifier sur le projecteur : que la puce Bluetooth (partagée avec la
  télécommande d'origine) se connecte au ruban, et que la diffusion UDP
  sort bien en Wi-Fi.
