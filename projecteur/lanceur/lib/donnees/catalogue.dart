import 'package:material_ui/material_ui.dart';

import '../systeme/systeme.dart';

/// Un service mis en avant dans « Regarder ». Plusieurs paquets possibles :
/// version TV d'abord, version mobile ensuite. [aInstaller] est le paquet
/// proposé dans le Play Store quand aucun n'est installé.
class Service {
  const Service(this.nom, this.paquets, {required this.aInstaller});

  final String nom;
  final List<String> paquets;
  final String aInstaller;
}

/// Services voulus par Marius (2026-12-02), dans cet ordre. Netflix : la
/// version téléphone seulement, la version TV (`com.netflix.ninja`) exige
/// Widevine L1 et ne marche pas sur ce projecteur (L3).
const services = <Service>[
  Service('Netflix', [
    'com.netflix.mediaclient',
  ], aInstaller: 'com.netflix.mediaclient'),
  Service('Canal+', [
    'com.canal.android.canal',
  ], aInstaller: 'com.canal.android.canal'),
  Service('YouTube', [
    'com.google.android.youtube.tv',
    'com.google.android.youtube',
  ], aInstaller: 'com.google.android.youtube.tv'),
  Service('Twitch', [
    'tv.twitch.android.app',
    'tv.twitch.android.viewer',
  ], aInstaller: 'tv.twitch.android.app'),
  Service('Deezer', ['deezer.android.app'], aInstaller: 'deezer.android.app'),
];

/// Applis installées mais inutilisables ici, jamais montrées : la version TV
/// de Netflix (Widevine L1 exigé) faisait un second « Netflix » dans les
/// autres applis (essai sur l'appareil du 2026-12-03).
const paquetsMasques = {'com.netflix.ninja'};

/// Range les applis : services présents (dans l'ordre ci-dessus), services
/// absents (à installer), puis le reste, applis TV d'abord, par nom.
({List<Appli> favoris, List<Service> manquants, List<Appli> autres}) ranger(
  List<Appli> applis,
) {
  applis = [
    for (final a in applis)
      if (!paquetsMasques.contains(a.paquet)) a,
  ];
  final parPaquet = {for (final a in applis) a.paquet: a};
  final enAvant = <Appli>[];
  final manquants = <Service>[];
  for (final s in services) {
    final a = s.paquets.map((p) => parPaquet[p]).nonNulls.firstOrNull;
    if (a == null) {
      manquants.add(s);
    } else {
      enAvant.add(a);
    }
  }
  final pris = {for (final a in enAvant) a.paquet};
  final autres =
      [
        for (final a in applis)
          if (!pris.contains(a.paquet)) a,
      ]..sort((a, b) {
        if (a.tv != b.tv) return a.tv ? -1 : 1;
        return a.nom.toLowerCase().compareTo(b.nom.toLowerCase());
      });
  return (favoris: enAvant, manquants: manquants, autres: autres);
}

/// Les services dans l'ordre du catalogue, chacun avec son appli installée
/// ou null s'il reste à installer : une seule rangée, mêmes tuiles.
List<({Service service, Appli? appli})> servicesEnAvant(List<Appli> applis) {
  final parPaquet = {
    for (final a in applis)
      if (!paquetsMasques.contains(a.paquet)) a.paquet: a,
  };
  return [
    for (final s in services)
      (
        service: s,
        appli: s.paquets.map((p) => parPaquet[p]).nonNulls.firstOrNull,
      ),
  ];
}

/// Fiche Play Store d'un paquet : l'appli Play Store d'abord, le site
/// ensuite (si le Play Store est désactivé ou absent).
List<Cible> ciblesInstaller(String paquet) => [
  Cible.lien('market://details?id=$paquet'),
  Cible.lien('https://play.google.com/store/apps/details?id=$paquet'),
];

/// Un raccourci de l'onglet Réglages : on essaie les cibles dans l'ordre,
/// la première qui s'ouvre gagne.
class Reglage {
  const Reglage(this.nom, this.icone, this.cibles, {this.panneau = false});

  final String nom;
  final IconData icone;
  final List<Cible> cibles;

  /// Vrai : le lanceur affiche lui-même un panneau au lieu d'ouvrir un écran.
  final bool panneau;
}

/// Écrans du fabricant, relevés par l'inventaire du 2026-12-01 (build
/// UI_Veng.projector.20240716). « Projection » des réglages du fabricant
/// porte le trapèze (à confirmer sur l'appareil) ; les variantes 2 et 3
/// existent sur d'autres lots du HY300 Pro. La mise au point tourne dans
/// `com.htc.closedialog` (ManualFocusService), sans écran connu : on essaie
/// l'écran Projection, qui la propose souvent, puis l'affichage.
const ciblesTrapeze = <Cible>[
  Cible.composant('com.htc.htcsettings/com.htc.activity.ProjectionActivity'),
  Cible.composant('com.htc.htcsettings/com.htc.activity.ProjectionActivity2'),
  Cible.composant('com.htc.htcsettings/com.htc.activity.ProjectionActivity3'),
];
const ciblesMiseAuPoint = <Cible>[
  Cible.composant('com.htc.htcsettings/com.htc.activity.ProjectionActivity'),
];

/// Entrée HDMI : lecteur d'entrée vidéo Allwinner, puis sélecteur de source.
const ciblesSources = <Cible>[
  Cible.composant('com.softwinner.vis/.VideoInputActivity'),
  Cible.composant('com.softwinner.awsource/.MainActivity'),
];

/// Recopie de l'écran du téléphone (Miracast), gardée par Marius.
const ciblesRecopie = <Cible>[
  Cible.paquet('com.softwinner.miracastReceiver'),
  Cible.action('android.settings.CAST_SETTINGS'),
];

const _affichage = Cible.action('android.settings.DISPLAY_SETTINGS');

/// Raccourcis de l'onglet Réglages : d'abord ce qui est propre au projecteur,
/// puis Android.
final reglages = <Reglage>[
  const Reglage('Trapèze', Icons.crop_free_rounded, [
    ...ciblesTrapeze,
    _affichage,
  ]),
  const Reglage('Netteté', Icons.center_focus_strong_rounded, [
    ...ciblesMiseAuPoint,
    _affichage,
  ]),
  const Reglage('HDMI', Icons.settings_input_hdmi_rounded, ciblesSources),
  const Reglage('Recopie', Icons.cast_rounded, ciblesRecopie),
  const Reglage('Wi-Fi', Icons.wifi_rounded, [
    Cible.action('android.settings.WIFI_SETTINGS'),
  ]),
  const Reglage('Bluetooth', Icons.bluetooth_rounded, [
    Cible.action('android.settings.BLUETOOTH_SETTINGS'),
  ]),
  const Reglage('Son', Icons.volume_up_rounded, [
    Cible.action('android.settings.SOUND_SETTINGS'),
  ]),
  const Reglage('Applis', Icons.apps_rounded, [
    Cible.action('android.settings.APPLICATION_SETTINGS'),
  ]),
  // Télécommande du téléphone (ADR 0027) : ce firmware n'a pas d'écran
  // Accessibilité (« No activity found », essai du 2026-12-03). Le lanceur
  // montre donc lui-même l'état du service et l'adresse à saisir sur le
  // téléphone ; adb/activer-telecommande.sh active ou coupe le service.
  const Reglage('Téléphone', Icons.phonelink_rounded, [], panneau: true),
  const Reglage('Tout', Icons.tune_rounded, [
    Cible.action('android.settings.SETTINGS'),
  ]),
];

/// Couleurs de halo de l'onglet Ambiance : la seule couleur forte de l'écran.
class Teinte {
  const Teinte(this.nom, this.couleur);

  final String nom;
  final Color couleur;
}

const teintes = <Teinte>[
  Teinte('Braise', Color(0xFFFFB46B)),
  Teinte('Lune', Color(0xFF8FB4FF)),
  Teinte('Mousse', Color(0xFF8FD6A8)),
  Teinte('Aube', Color(0xFFFF9AA8)),
  Teinte('Noir', Color(0xFF000000)),
];
