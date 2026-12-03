import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../donnees/catalogue.dart';
import '../systeme/systeme.dart';
import '../ui/logos.dart';
import '../ui/theme.dart';
import '../ui/tuile.dart';

/// Onglet « Regarder » : les cinq services en une rangée de grandes marques
/// posées sur le fond (installés ou à installer, même tuile), puis les
/// autres applis en icônes. Le focus démarre sur la première marque.
class Regarder extends StatelessWidget {
  const Regarder({
    super.key,
    required this.applis,
    required this.icone,
    required this.lancer,
    required this.installer,
  });

  /// null tant que la liste n'est pas arrivée.
  final List<Appli>? applis;
  final Future<Uint8List?> Function(String paquet) icone;
  final Future<bool> Function(String paquet) lancer;

  /// Ouvre la fiche Play Store d'un service absent.
  final void Function(Service service) installer;

  @override
  Widget build(BuildContext context) {
    final liste = applis;
    if (liste == null) return const SizedBox.shrink();
    final enAvant = servicesEnAvant(liste);
    final (favoris: _, manquants: _, :autres) = ranger(liste);
    return SingleChildScrollView(
      clipBehavior: Clip.none,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              for (final (i, (:service, :appli)) in enAvant.indexed)
                _TuileService(
                  service: service,
                  installe: appli != null,
                  autofocus: i == 0,
                  onActive: appli != null
                      ? () => lancer(appli.paquet)
                      : () => installer(service),
                ),
            ],
          ),
          if (autres.isNotEmpty) ...[
            const SizedBox(height: 40),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final a in autres)
                  _TuileAppli(appli: a, icone: icone(a.paquet), lancer: lancer),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Un service : sa marque en grand, son nom dessous. Absent, la marque est
/// estompée et un « + » précède le nom ; OK ouvre alors le Play Store.
class _TuileService extends StatelessWidget {
  const _TuileService({
    required this.service,
    required this.installe,
    required this.onActive,
    this.autofocus = false,
  });

  final Service service;
  final bool installe;
  final VoidCallback onActive;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final marque = Marque.depuisNom(service.nom);
    final style = Theme.of(context).textTheme.titleMedium!;
    return Tuile(
      libelle: installe ? service.nom : 'Installer ${service.nom}',
      autofocus: autofocus,
      largeur: 200,
      hauteur: 176,
      padding: const EdgeInsets.fromLTRB(12, 26, 12, 18),
      onActive: onActive,
      child: Column(
        children: [
          Expanded(
            child: Opacity(
              opacity: installe ? 1 : 0.38,
              child: marque == null
                  ? const SizedBox.shrink()
                  : LogoMarque(marque, taille: 84),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (!installe) ...[
                const Icon(Icons.add_rounded, size: 22, color: Veilleuse.brume),
                const SizedBox(width: 4),
              ],
              Text(
                service.nom,
                style: installe
                    ? style
                    : style.copyWith(color: Veilleuse.brume),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Une autre appli : son icône Android, arrondie, et son nom.
class _TuileAppli extends StatelessWidget {
  const _TuileAppli({
    required this.appli,
    required this.icone,
    required this.lancer,
  });

  static const _cote = 64.0;

  final Appli appli;
  final Future<Uint8List?> icone;
  final Future<bool> Function(String paquet) lancer;

  @override
  Widget build(BuildContext context) {
    return Tuile(
      libelle: appli.nom,
      largeur: 136,
      hauteur: 146,
      padding: const EdgeInsets.fromLTRB(8, 14, 8, 10),
      onActive: () => lancer(appli.paquet),
      child: Column(
        children: [
          SizedBox.square(
            dimension: _cote,
            child: FutureBuilder<Uint8List?>(
              future: icone,
              builder: (context, instantane) {
                final octets = instantane.data;
                if (octets == null) {
                  // Pas d'icône (ou pas encore) : l'initiale, sobrement.
                  return Center(
                    child: Text(
                      appli.nom.characters.first.toUpperCase(),
                      style: Theme.of(context).textTheme.titleLarge!
                          .copyWith(color: Veilleuse.brume),
                    ),
                  );
                }
                return ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.memory(
                    octets,
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                    // Décodée à la taille affichée, pas plus.
                    cacheWidth: (_cote * 2).round(),
                    semanticLabel: appli.nom,
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          Text(
            appli.nom,
            textAlign: TextAlign.center,
            // Un nom d'un seul mot (« MiracastReceiver ») ne se coupe pas au
            // milieu : une ligne, avec points de suspension.
            maxLines: appli.nom.trim().contains(' ') ? 2 : 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyLarge!
                .copyWith(fontSize: 16, height: 1.15, color: Veilleuse.lin),
          ),
        ],
      ),
    );
  }
}
