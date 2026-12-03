import 'package:material_ui/material_ui.dart';

import '../donnees/catalogue.dart';
import '../ui/fond.dart';
import '../ui/theme.dart';
import '../ui/tuile.dart';

/// Onglet « Ambiance » : le fond animé de l'écran d'accueil et la teinte de
/// sa lueur. « Noir » éteint la lueur, pour les séances dans le noir complet.
class Ambiance extends StatelessWidget {
  const Ambiance({
    super.key,
    required this.teinte,
    required this.choisir,
    required this.fond,
    required this.choisirFond,
    this.lumieres,
  });

  final Teinte teinte;
  final ValueChanged<Teinte> choisir;
  final Fond fond;
  final ValueChanged<Fond> choisirFond;

  /// Section des vraies lampes, quand elle existe (jalon 4).
  final Widget? lumieres;

  @override
  Widget build(BuildContext context) {
    final titre = Theme.of(context).textTheme.bodyLarge;
    return SingleChildScrollView(
      clipBehavior: Clip.none,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ?lumieres,
          Text('Fond', style: titre),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              for (final f in Fond.values)
                _Choix(
                  libelle: f.nom,
                  choisi: f == fond,
                  onActive: () => choisirFond(f),
                  pastille: _apercu(f),
                ),
            ],
          ),
          const SizedBox(height: 24),
          Text('Lueur', style: titre),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              for (final t in teintes)
                _Choix(
                  libelle: t.nom,
                  choisi: t == teinte,
                  onActive: () => choisir(t),
                  pastille: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: t.couleur,
                      border: Border.all(color: Veilleuse.brume, width: 1),
                      boxShadow: [
                        BoxShadow(
                          color: t.couleur.withValues(alpha: 0.5),
                          blurRadius: 20,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  static Widget _apercu(Fond f) => Icon(
    switch (f) {
      Fond.lucioles => Icons.auto_awesome_rounded,
      Fond.braises => Icons.local_fire_department_rounded,
      Fond.calme => Icons.nights_stay_rounded,
    },
    size: 36,
    color: Veilleuse.lin,
  );
}

/// Une tuile de choix : pastille, nom, et une coche quand c'est le choix
/// en cours.
class _Choix extends StatelessWidget {
  const _Choix({
    required this.libelle,
    required this.choisi,
    required this.onActive,
    required this.pastille,
  });

  final String libelle;
  final bool choisi;
  final VoidCallback onActive;
  final Widget pastille;

  @override
  Widget build(BuildContext context) {
    return Tuile(
      libelle: libelle,
      largeur: 168,
      hauteur: 128,
      padding: const EdgeInsets.all(12),
      onActive: onActive,
      child: Stack(
        children: [
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                pastille,
                const SizedBox(height: 8),
                Text(libelle, style: Theme.of(context).textTheme.titleMedium),
              ],
            ),
          ),
          if (choisi)
            const Positioned(
              top: 0,
              right: 0,
              child: Icon(
                Icons.check_circle_rounded,
                size: 22,
                color: Veilleuse.ambre,
              ),
            ),
        ],
      ),
    );
  }
}
