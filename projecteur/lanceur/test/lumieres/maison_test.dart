import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lanceur/lumieres/core/device.dart';
import 'package:lanceur/lumieres/core/light_state.dart';
import 'package:lanceur/lumieres/drivers/light_driver.dart';
import 'package:lanceur/lumieres/drivers/wiz/wiz_transport.dart';
import 'package:lanceur/lumieres/maison.dart';

class StockageMemoire implements Stockage {
  final valeurs = <String, String>{};

  @override
  Future<String?> lire(String cle) async => valeurs[cle];

  @override
  Future<void> ecrire(String cle, String valeur) async => valeurs[cle] = valeur;
}

/// Lampe factice : retient les états reçus, ou échoue si elle est absente.
class DriverFactice implements LightDriver {
  DriverFactice(this.appareil, this.journal, {this.absente = false});

  final Device appareil;
  final List<(String, LightState)> journal;
  final bool absente;
  bool ferme = false;

  @override
  List<LightEffect> get effects => const [];

  @override
  Stream<LightState> get reportedStates => const Stream.empty();

  @override
  Future<void> connect() async {
    if (absente) throw LightDriverException('${appareil.name} absente');
  }

  @override
  Future<LightState?> readState() async => null;

  @override
  Future<void> apply(LightState state) async =>
      journal.add((appareil.name, state));

  @override
  Future<void> dispose() async => ferme = true;
}

const ruban = Device(
  protocol: DeviceProtocol.istrip,
  address: 'AA:BB:CC:DD:EE:FF',
  name: 'Ruban',
);
const salon = Device(
  protocol: DeviceProtocol.wiz,
  address: '192.168.1.20',
  name: 'Salon',
);

void main() {
  late StockageMemoire stockage;
  late List<(String, LightState)> journal;
  late Set<String> absentes;

  Maison creer({Stream<WizBulbInfo> Function()? decouvrir}) => Maison(
    stockage: stockage,
    fabrique: (d) =>
        DriverFactice(d, journal, absente: absentes.contains(d.name)),
    decouvrirWiz: decouvrir ?? () => const Stream.empty(),
  );

  setUp(() {
    stockage = StockageMemoire();
    journal = [];
    absentes = {};
  });

  test('une scène part vers toutes les lampes, état complet', () async {
    final maison = creer();
    await maison.remplacer([salon, ruban]);
    await maison.activer(Scene.film);
    expect(journal.map((e) => e.$1), unorderedEquals(['Salon', 'Ruban']));
    final etat = journal.first.$2;
    expect(etat.brightness, 10);
    expect(etat.whiteTemperature, 2200);
    expect(maison.scene, Scene.film);
    expect(maison.allumee(salon), isTrue);
  });

  test('une lampe absente est signalée sans bloquer les autres', () async {
    absentes = {'Ruban'};
    final maison = creer();
    await maison.remplacer([salon, ruban]);
    await maison.activer(Scene.lumiere);
    expect(journal.map((e) => e.$1), ['Salon']);
    expect(maison.injoignable(ruban), isTrue);
    expect(maison.injoignable(salon), isFalse);
  });

  test('basculer éteint une lampe allumée et rallume en Tamisé', () async {
    final maison = creer();
    await maison.remplacer([salon]);
    await maison.basculer(salon);
    expect(journal.last.$2, Scene.tamise.etat);
    await maison.basculer(salon);
    expect(journal.last.$2.on, isFalse);
  });

  test('la liste envoyée par le téléphone est gardée', () async {
    await creer().remplacer([ruban]);
    final relue = creer();
    await relue.charger();
    expect(relue.appareils, [ruban]);
    expect(jsonDecode(stockage.valeurs[Maison.cle]!), hasLength(1));
  });

  test('la recherche ajoute les nouvelles ampoules WiZ seulement', () async {
    final maison = creer(
      decouvrir: () => Stream.fromIterable(const [
        WizBulbInfo(ip: '192.168.1.20', mac: 'a1'),
        WizBulbInfo(ip: '192.168.1.21', mac: 'a2'),
      ]),
    );
    await maison.remplacer([salon]);
    expect(await maison.chercherWiz(), 1);
    expect(maison.appareils.map((d) => d.address), [
      '192.168.1.20',
      '192.168.1.21',
    ]);
    expect(maison.appareils.last.name, 'Ampoule 2');
    expect(maison.recherche, isFalse);
  });
}
