import 'package:material_ui/material_ui.dart';

import '../lumieres/core/device.dart';
import '../lumieres/maison.dart';
import '../ui/theme.dart';
import '../ui/tuile.dart';

/// Section « Lumières » de l'onglet Ambiance : les scènes de la maison, puis
/// chaque lampe. Les ampoules WiZ se trouvent seules sur le réseau ; le
/// ruban iStrip+ arrive depuis Home device manager (télécommande).
class SectionLumieres extends StatelessWidget {
  const SectionLumieres({super.key, required this.maison});

  final Maison maison;

  @override
  Widget build(BuildContext context) {
    final textes = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: maison,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Lumières', style: textes.bodyLarge),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              for (final s in Scene.values)
                _TuileScene(
                  scene: s,
                  active: maison.scene == s,
                  onActive: () => maison.activer(s),
                ),
              Tuile(
                libelle: 'Chercher les ampoules',
                largeur: 168,
                hauteur: 72,
                fond: Colors.transparent,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                onActive: maison.chercherWiz,
                child: Row(
                  children: [
                    maison.recherche
                        ? const SizedBox.square(
                            dimension: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 3,
                              color: Veilleuse.ambre,
                            ),
                          )
                        : const Icon(
                            Icons.search_rounded,
                            size: 26,
                            color: Veilleuse.brume,
                          ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Chercher',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textes.titleMedium,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (maison.appareils.isEmpty)
            Text('Aucune lampe pour l\'instant.', style: textes.bodyLarge)
          else
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final d in maison.appareils)
                  _TuileLampe(
                    appareil: d,
                    allumee: maison.allumee(d),
                    injoignable: maison.injoignable(d),
                    onActive: () => maison.basculer(d),
                  ),
              ],
            ),
          const SizedBox(height: 28),
        ],
      ),
    );
  }
}

class _TuileScene extends StatelessWidget {
  const _TuileScene({
    required this.scene,
    required this.active,
    required this.onActive,
  });

  final Scene scene;
  final bool active;
  final VoidCallback onActive;

  @override
  Widget build(BuildContext context) {
    final eteint = scene == Scene.eteint;
    return Tuile(
      libelle: scene.nom,
      largeur: 168,
      hauteur: 72,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      onActive: onActive,
      child: Row(
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: eteint ? Veilleuse.ardoise : scene.couleur,
              border: Border.all(color: Veilleuse.brume),
              boxShadow: eteint
                  ? null
                  : [
                      BoxShadow(
                        color: scene.couleur.withValues(alpha: 0.6),
                        blurRadius: 14,
                      ),
                    ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              scene.nom,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          if (active)
            const Icon(
              Icons.check_circle_rounded,
              size: 20,
              color: Veilleuse.ambre,
            ),
        ],
      ),
    );
  }
}

class _TuileLampe extends StatelessWidget {
  const _TuileLampe({
    required this.appareil,
    required this.allumee,
    required this.injoignable,
    required this.onActive,
  });

  final Device appareil;
  final bool allumee;
  final bool injoignable;
  final VoidCallback onActive;

  @override
  Widget build(BuildContext context) {
    final icone = switch (appareil.protocol) {
      DeviceProtocol.wiz => Icons.lightbulb_rounded,
      DeviceProtocol.istrip => Icons.linear_scale_rounded,
    };
    return Tuile(
      libelle: appareil.name,
      largeur: 200,
      hauteur: 60,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      onActive: onActive,
      child: Row(
        children: [
          Icon(
            injoignable ? Icons.link_off_rounded : icone,
            size: 24,
            color: allumee ? Veilleuse.ambre : Veilleuse.brume,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              appareil.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ],
      ),
    );
  }
}
