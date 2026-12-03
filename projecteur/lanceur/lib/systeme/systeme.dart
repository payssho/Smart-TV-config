import 'package:flutter/services.dart';

import '../lumieres/maison.dart';

/// Une appli lançable du projecteur.
class Appli {
  const Appli({required this.paquet, required this.nom, this.tv = false});

  final String paquet;
  final String nom;

  /// Prévue pour la TV (catégorie Leanback) : pilotable à la télécommande.
  final bool tv;
}

/// Écran à ouvrir : par action Android, par composant explicite
/// (« paquet/.Activite ») pour les écrans du fabricant, par lien (fiche
/// Play Store), ou par paquet (appli lancée normalement).
class Cible {
  const Cible.action(String this.action)
    : composant = null,
      lien = null,
      paquet = null;
  const Cible.composant(String this.composant)
    : action = null,
      lien = null,
      paquet = null;
  const Cible.lien(String this.lien)
    : action = null,
      composant = null,
      paquet = null;
  const Cible.paquet(String this.paquet)
    : action = null,
      composant = null,
      lien = null;

  final String? action;
  final String? composant;
  final String? lien;
  final String? paquet;

  @override
  String toString() => action ?? composant ?? lien ?? paquet!;
}

/// Mémoire vive, en octets.
class Memoire {
  const Memoire({required this.disponible, required this.totale});

  final int disponible;
  final int totale;
}

/// État de la télécommande du téléphone (ADR 0027).
class EtatTelephone {
  const EtatTelephone({required this.actif, this.adresse});

  /// Service d'accessibilité activé.
  final bool actif;

  /// Adresse IPv4 du projecteur sur le réseau local, si connue.
  final String? adresse;
}

/// Ce que le lanceur demande à Android. Une version factice sert aux tests.
abstract class Systeme {
  Future<List<Appli>> applis();
  Future<Uint8List?> icone(String paquet);
  Future<bool> lancer(String paquet);
  Future<bool> ouvrir(Cible cible);
  Future<Memoire?> memoire();
  Future<EtatTelephone?> telephone();
  Future<String?> lirePref(String cle);
  Future<void> ecrirePref(String cle, String valeur);
}

/// Implémentation réelle : canal vers `MainActivity.kt`.
class SystemeAndroid implements Systeme {
  static const _canal = MethodChannel('veilleuse/systeme');

  @override
  Future<List<Appli>> applis() async {
    final brut = await _canal.invokeListMethod<Map<Object?, Object?>>('applis');
    return [
      for (final a in brut ?? const <Map<Object?, Object?>>[])
        Appli(
          paquet: a['paquet']! as String,
          nom: a['nom']! as String,
          tv: a['tv'] as bool? ?? false,
        ),
    ];
  }

  @override
  Future<Uint8List?> icone(String paquet) =>
      _canal.invokeMethod<Uint8List>('icone', {'paquet': paquet});

  @override
  Future<bool> lancer(String paquet) async =>
      await _canal.invokeMethod<bool>('lancer', {'paquet': paquet}) ?? false;

  @override
  Future<bool> ouvrir(Cible cible) async {
    final paquet = cible.paquet;
    if (paquet != null) return lancer(paquet);
    return await _canal.invokeMethod<bool>('ouvrir', {
          'action': cible.action,
          'composant': cible.composant,
          'lien': cible.lien,
        }) ??
        false;
  }

  @override
  Future<Memoire?> memoire() async {
    final m = await _canal.invokeMapMethod<String, int>('memoire');
    if (m == null) return null;
    return Memoire(disponible: m['disponible']!, totale: m['totale']!);
  }

  @override
  Future<EtatTelephone?> telephone() async {
    final m = await _canal.invokeMapMethod<String, Object?>('telephone');
    if (m == null) return null;
    return EtatTelephone(
      actif: m['actif'] as bool? ?? false,
      adresse: m['adresse'] as String?,
    );
  }

  @override
  Future<String?> lirePref(String cle) =>
      _canal.invokeMethod<String>('lirePref', {'cle': cle});

  @override
  Future<void> ecrirePref(String cle, String valeur) =>
      _canal.invokeMethod<void>('ecrirePref', {'cle': cle, 'valeur': valeur});
}

/// Les réglages du lanceur servent aussi de stockage aux lampes.
class StockageSysteme implements Stockage {
  const StockageSysteme(this.systeme);

  final Systeme systeme;

  @override
  Future<String?> lire(String cle) => systeme.lirePref(cle);

  @override
  Future<void> ecrire(String cle, String valeur) =>
      systeme.ecrirePref(cle, valeur);
}
