import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lanceur/donnees/catalogue.dart';
import 'package:lanceur/main.dart';
import 'package:lanceur/systeme/systeme.dart';

/// Projecteur factice : retient ce que le lanceur lui demande.
class SystemeFactice implements Systeme {
  SystemeFactice({this.liste = const [], this.ciblesOuvrables = const {}});

  final List<Appli> liste;

  /// Cibles qui s'ouvrent ; les autres échouent comme sur un vrai firmware.
  final Set<String> ciblesOuvrables;
  final lances = <String>[];
  final essais = <String>[];
  final prefs = <String, String>{};

  @override
  Future<List<Appli>> applis() async => liste;

  @override
  Future<Uint8List?> icone(String paquet) async => null;

  @override
  Future<bool> lancer(String paquet) async {
    lances.add(paquet);
    return true;
  }

  @override
  Future<bool> ouvrir(Cible cible) async {
    essais.add(cible.toString());
    return ciblesOuvrables.contains(cible.toString());
  }

  @override
  Future<Memoire?> memoire() async =>
      const Memoire(disponible: 412 * 1024 * 1024, totale: 1024 * 1024 * 1024);

  @override
  Future<EtatTelephone?> telephone() async =>
      const EtatTelephone(actif: true, adresse: '192.168.1.46');

  @override
  Future<String?> lirePref(String cle) async => prefs[cle];

  @override
  Future<void> ecrirePref(String cle, String valeur) async =>
      prefs[cle] = valeur;
}

const applisProjecteur = [
  Appli(paquet: 'com.exemple.navigateur', nom: 'Navigateur'),
  Appli(paquet: 'com.google.android.youtube.tv', nom: 'YouTube', tv: true),
  Appli(paquet: 'com.exemple.lecteur', nom: 'Lecteur', tv: true),
  Appli(paquet: 'com.netflix.mediaclient', nom: 'Netflix'),
  Appli(paquet: 'deezer.android.app', nom: 'Deezer'),
  Appli(paquet: 'com.canal.android.canal', nom: 'CANAL+', tv: true),
];

Future<SystemeFactice> demarrer(
  WidgetTester tester, {
  Set<String> ciblesOuvrables = const {},
}) async {
  tester.view.physicalSize = const Size(1280, 720);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final systeme = SystemeFactice(
    liste: applisProjecteur,
    ciblesOuvrables: ciblesOuvrables,
  );
  await tester.pumpWidget(LanceurApp(systeme: systeme, anime: false));
  await tester.pumpAndSettle();
  return systeme;
}

Future<void> touche(WidgetTester tester, LogicalKeyboardKey t) async {
  await tester.sendKeyEvent(t);
  await tester.pumpAndSettle();
}

String? libelleFocus() {
  final e = FocusManager.instance.primaryFocus?.context;
  String? libelle;
  e?.visitAncestorElements((a) {
    final w = a.widget;
    if (w is Semantics && w.properties.label != null) {
      libelle = w.properties.label;
      return false;
    }
    return true;
  });
  return libelle;
}

void main() {
  group('ranger', () {
    test('met les favoris dans l\'ordre prévu, puis les applis TV', () {
      final (:favoris, :manquants, :autres) = ranger(applisProjecteur);
      expect(favoris.map((a) => a.nom), [
        'Netflix',
        'CANAL+',
        'YouTube',
        'Deezer',
      ]);
      expect(manquants.map((s) => s.nom), ['Twitch']);
      expect(autres.map((a) => a.nom), ['Lecteur', 'Navigateur']);
    });

    test('cache Netflix TV, qui ne marche pas en Widevine L3', () {
      final (:favoris, manquants: _, :autres) = ranger(const [
        Appli(paquet: 'com.netflix.ninja', nom: 'Netflix', tv: true),
        Appli(paquet: 'com.netflix.mediaclient', nom: 'Netflix'),
      ]);
      expect(favoris.single.paquet, 'com.netflix.mediaclient');
      expect(autres, isEmpty);
    });

    test('préfère la version TV d\'un service quand les deux existent', () {
      final (:favoris, manquants: _, autres: _) = ranger(const [
        Appli(paquet: 'com.google.android.youtube', nom: 'YouTube mobile'),
        Appli(paquet: 'com.google.android.youtube.tv', nom: 'YouTube TV'),
      ]);
      expect(favoris.single.nom, 'YouTube TV');
    });
  });

  testWidgets('le focus démarre sur Netflix et OK le lance', (tester) async {
    final systeme = await demarrer(tester);
    expect(libelleFocus(), 'Netflix');
    await touche(tester, LogicalKeyboardKey.select);
    expect(systeme.lances, ['com.netflix.mediaclient']);
  });

  testWidgets('la croix mène à Ambiance, fond et lueur sont gardés', (
    tester,
  ) async {
    final systeme = await demarrer(tester);
    await touche(tester, LogicalKeyboardKey.arrowUp);
    expect(libelleFocus(), 'Regarder');
    await touche(tester, LogicalKeyboardKey.arrowRight);
    expect(libelleFocus(), 'Ambiance');
    expect(find.text('Lune'), findsOneWidget);
    await touche(tester, LogicalKeyboardKey.arrowDown);
    expect(libelleFocus(), 'Film');
    await touche(tester, LogicalKeyboardKey.arrowDown);
    expect(libelleFocus(), 'Lucioles');
    await touche(tester, LogicalKeyboardKey.arrowRight);
    expect(libelleFocus(), 'Braises');
    await touche(tester, LogicalKeyboardKey.enter);
    expect(systeme.prefs['fond'], 'braises');
    await touche(tester, LogicalKeyboardKey.arrowDown);
    await touche(tester, LogicalKeyboardKey.arrowLeft);
    expect(libelleFocus(), 'Braise');
    await touche(tester, LogicalKeyboardKey.arrowRight);
    expect(libelleFocus(), 'Lune');
    await touche(tester, LogicalKeyboardKey.enter);
    expect(systeme.prefs['teinte'], 'Lune');
    // Remonter jusqu'aux onglets, même après avoir défilé.
    for (var i = 0; i < 4; i++) {
      await touche(tester, LogicalKeyboardKey.arrowUp);
    }
    expect(libelleFocus(), 'Ambiance');
  });

  testWidgets('une appli absente s\'installe depuis le Play Store', (
    tester,
  ) async {
    final systeme = await demarrer(tester);
    // Même rangée que les autres services, dans l'ordre du catalogue.
    for (var i = 0; i < 3; i++) {
      await touche(tester, LogicalKeyboardKey.arrowRight);
    }
    expect(libelleFocus(), 'Installer Twitch');
    await touche(tester, LogicalKeyboardKey.select);
    expect(systeme.essais, [
      'market://details?id=tv.twitch.android.app',
      'https://play.google.com/store/apps/details?id=tv.twitch.android.app',
    ]);
  });

  testWidgets('Trapèze retombe sur les réglages d\'affichage', (tester) async {
    final systeme = await demarrer(
      tester,
      ciblesOuvrables: {'android.settings.DISPLAY_SETTINGS'},
    );
    await touche(tester, LogicalKeyboardKey.arrowUp);
    await touche(tester, LogicalKeyboardKey.arrowRight);
    await touche(tester, LogicalKeyboardKey.arrowRight);
    expect(libelleFocus(), 'Réglages');
    expect(find.text('Mémoire libre : 412 Mo sur 1024 Mo'), findsOneWidget);
    await touche(tester, LogicalKeyboardKey.arrowDown);
    expect(libelleFocus(), 'Trapèze');
    await touche(tester, LogicalKeyboardKey.select);
    expect(systeme.essais, [
      'com.htc.htcsettings/com.htc.activity.ProjectionActivity',
      'com.htc.htcsettings/com.htc.activity.ProjectionActivity2',
      'com.htc.htcsettings/com.htc.activity.ProjectionActivity3',
      'android.settings.DISPLAY_SETTINGS',
    ]);
  });

  testWidgets('HDMI ouvre l\'entrée vidéo du fabricant', (tester) async {
    final systeme = await demarrer(
      tester,
      ciblesOuvrables: {'com.softwinner.vis/.VideoInputActivity'},
    );
    await touche(tester, LogicalKeyboardKey.arrowUp);
    await touche(tester, LogicalKeyboardKey.arrowRight);
    await touche(tester, LogicalKeyboardKey.arrowRight);
    await touche(tester, LogicalKeyboardKey.arrowDown);
    await touche(tester, LogicalKeyboardKey.arrowRight);
    await touche(tester, LogicalKeyboardKey.arrowRight);
    expect(libelleFocus(), 'HDMI');
    await touche(tester, LogicalKeyboardKey.select);
    expect(systeme.essais, ['com.softwinner.vis/.VideoInputActivity']);
  });

  testWidgets('Retour remonte aux onglets sans jamais quitter', (tester) async {
    await demarrer(tester);
    // Touche Retour de la télécommande : Android la transmet en « popRoute ».
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(libelleFocus(), 'Regarder');
    await touche(tester, LogicalKeyboardKey.arrowRight);
    await touche(tester, LogicalKeyboardKey.arrowRight);
    expect(libelleFocus(), 'Réglages');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(libelleFocus(), 'Regarder');
    expect(find.text('Netflix'), findsOneWidget);
  });

  testWidgets('Téléphone montre l\'état de la télécommande et l\'adresse', (
    tester,
  ) async {
    final systeme = await demarrer(tester);
    await touche(tester, LogicalKeyboardKey.arrowUp);
    await touche(tester, LogicalKeyboardKey.arrowRight);
    await touche(tester, LogicalKeyboardKey.arrowRight);
    await touche(tester, LogicalKeyboardKey.arrowDown);
    await touche(tester, LogicalKeyboardKey.arrowDown);
    await touche(tester, LogicalKeyboardKey.arrowRight);
    await touche(tester, LogicalKeyboardKey.arrowRight);
    expect(libelleFocus(), 'Téléphone');
    await touche(tester, LogicalKeyboardKey.select);
    expect(systeme.essais, isEmpty);
    expect(find.textContaining('Active.'), findsOneWidget);
    expect(find.text('Adresse : 192.168.1.46'), findsOneWidget);
    // Retour de la télécommande ferme le panneau, le focus reste sur la tuile.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.textContaining('Adresse'), findsNothing);
    expect(libelleFocus(), 'Téléphone');
  });
}
