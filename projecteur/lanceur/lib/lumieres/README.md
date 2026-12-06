# Lumières

`core/` et `drivers/` sont copiés tels quels depuis
`payssho/Home-device-manager` (`app/lib/`, commit `4bbdf7f`) : mêmes
protocoles WiZ (UDP) et iStrip+ (BLE), mêmes vecteurs de test. Corriger un
protocole dans Home device manager d'abord, puis recopier ici (ADR 0026).

`maison.dart` est propre au lanceur : liste des lampes, scènes, recherche
des ampoules WiZ.
