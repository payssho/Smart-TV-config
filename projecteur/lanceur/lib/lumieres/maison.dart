import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';

import 'core/device.dart';
import 'core/light_state.dart';
import 'drivers/istrip/istrip_driver.dart';
import 'drivers/light_driver.dart';
import 'drivers/wiz/wiz_driver.dart';
import 'drivers/wiz/wiz_transport.dart';

/// Une scène de la maison, appliquée d'un coup à toutes les lampes.
///
/// Le blanc est donné deux fois : en Kelvin pour les ampoules WiZ, en RGB
/// pour le ruban iStrip+ (qui ne connaît pas la température).
enum Scene {
  film(
    'Film',
    LightState(
      color: Rgb(255, 120, 40),
      whiteTemperature: 2200,
      brightness: 10,
    ),
  ),
  tamise(
    'Tamisé',
    LightState(
      color: Rgb(255, 169, 87),
      whiteTemperature: 2700,
      brightness: 40,
    ),
  ),
  lumiere(
    'Lumière',
    LightState(
      color: Rgb(255, 228, 206),
      whiteTemperature: 4000,
      brightness: 100,
    ),
  ),
  eteint('Éteindre', LightState(on: false));

  const Scene(this.nom, this.etat);
  final String nom;
  final LightState etat;

  /// Couleur de la lueur de l'écran pour cette scène.
  Color get couleur => switch (this) {
    Scene.eteint => const Color(0xFF000000),
    _ => Color.fromARGB(255, etat.color.r, etat.color.g, etat.color.b),
  };
}

/// Fabrique un driver pour un appareil (remplacée dans les tests).
typedef FabriqueDriver = LightDriver Function(Device appareil);

/// Lecture et écriture des réglages du lanceur.
abstract class Stockage {
  Future<String?> lire(String cle);
  Future<void> ecrire(String cle, String valeur);
}

/// Les lampes de la maison vues par le projecteur.
///
/// Le projecteur ne garde aucune connexion ouverte : chaque commande ouvre
/// le driver, envoie l'état complet et referme. Le ruban iStrip+ n'accepte
/// qu'une connexion BLE à la fois, il reste ainsi libre pour le téléphone.
class Maison extends ChangeNotifier {
  Maison({
    required this.stockage,
    FabriqueDriver? fabrique,
    Stream<WizBulbInfo> Function()? decouvrirWiz,
  }) : _fabrique = fabrique ?? _driverReel,
       _decouvrirWiz = decouvrirWiz ?? (() => WizTransport().discover());

  static const cle = 'lampes.v1';

  final Stockage stockage;
  final FabriqueDriver _fabrique;
  final Stream<WizBulbInfo> Function() _decouvrirWiz;

  List<Device> _appareils = const [];
  final _etats = <String, LightState>{};
  final _injoignables = <String>{};
  Scene? _scene;
  bool _recherche = false;

  List<Device> get appareils => _appareils;
  Scene? get scene => _scene;
  bool get recherche => _recherche;
  bool allumee(Device d) => _etats[d.id]?.on ?? false;
  bool injoignable(Device d) => _injoignables.contains(d.id);

  static LightDriver _driverReel(Device d) => switch (d.protocol) {
    DeviceProtocol.wiz => WizDriver(d.address),
    DeviceProtocol.istrip => IStripDriver(d.address),
  };

  Future<void> charger() async {
    final brut = await stockage.lire(cle);
    if (brut == null) return;
    try {
      _appareils = [
        for (final e in jsonDecode(brut) as List<dynamic>)
          Device.fromJson((e as Map).cast<String, dynamic>()),
      ];
    } on Object {
      _appareils = const [];
    }
    notifyListeners();
  }

  /// Remplace la liste (envoyée depuis Home device manager).
  Future<void> remplacer(List<Device> appareils) async {
    _appareils = List.unmodifiable(appareils);
    _etats.removeWhere((id, _) => !_appareils.any((d) => d.id == id));
    await _sauver();
    notifyListeners();
  }

  /// Cherche les ampoules WiZ du réseau et ajoute les nouvelles.
  Future<int> chercherWiz() async {
    if (_recherche) return 0;
    _recherche = true;
    notifyListeners();
    var nouvelles = 0;
    try {
      await for (final b in _decouvrirWiz()) {
        final id = Device.idFor(DeviceProtocol.wiz, b.ip);
        if (_appareils.any((d) => d.id == id)) continue;
        final n = _appareils
            .where((d) => d.protocol == DeviceProtocol.wiz)
            .length;
        _appareils = [
          ..._appareils,
          Device(
            protocol: DeviceProtocol.wiz,
            address: b.ip,
            name: 'Ampoule ${n + 1}',
          ),
        ];
        nouvelles++;
      }
    } on Object {
      // Réseau absent : rien de trouvé.
    } finally {
      _recherche = false;
      await _sauver();
      notifyListeners();
    }
    return nouvelles;
  }

  /// Applique une scène à toutes les lampes, en parallèle.
  Future<void> activer(Scene s) async {
    _scene = s;
    notifyListeners();
    await Future.wait([for (final d in _appareils) _appliquer(d, s.etat)]);
    notifyListeners();
  }

  /// Allume ou éteint une lampe (allumée : scène en cours, ou Tamisé).
  Future<void> basculer(Device d) async {
    final cible = allumee(d)
        ? const LightState(on: false)
        : (_scene == null || _scene == Scene.eteint ? Scene.tamise : _scene!)
              .etat;
    await _appliquer(d, cible);
    notifyListeners();
  }

  Future<void> _appliquer(Device d, LightState etat) async {
    final driver = _fabrique(d);
    try {
      await driver.connect();
      await driver.apply(etat);
      _etats[d.id] = etat;
      _injoignables.remove(d.id);
    } on Object catch (e) {
      debugPrint('lampe ${d.name} : $e');
      _injoignables.add(d.id);
    } finally {
      unawaited(driver.dispose().catchError((_) {}));
    }
  }

  Future<void> _sauver() => stockage.ecrire(
    cle,
    jsonEncode([for (final d in _appareils) d.toJson()]),
  );
}
