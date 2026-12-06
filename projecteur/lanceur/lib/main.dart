import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'ecrans/accueil.dart';
import 'systeme/systeme.dart';
import 'ui/echelle.dart';
import 'ui/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Cache d'images réduit (100 Mo par défaut) : quelques bannières en 720p
  // tiennent largement dans 16 Mo, et le projecteur n'a que 954 Mo.
  PaintingBinding.instance.imageCache.maximumSizeBytes = 16 << 20;
  // Plein écran, sans barres système : c'est l'écran d'accueil du projecteur.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(LanceurApp(systeme: SystemeAndroid()));
}

class LanceurApp extends StatelessWidget {
  const LanceurApp({super.key, required this.systeme, this.anime = true});

  final Systeme systeme;

  /// Faux dans les tests : le fond animé reste immobile.
  final bool anime;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Veilleuse',
      debugShowCheckedModeBanner: false,
      theme: Veilleuse.theme(),
      builder: (context, enfant) => Echelle(child: enfant!),
      home: Accueil(systeme: systeme, anime: anime),
    );
  }
}
