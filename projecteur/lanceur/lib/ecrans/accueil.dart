import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../donnees/catalogue.dart';
import '../lumieres/maison.dart';
import '../systeme/systeme.dart';
import '../ui/fond.dart';
import '../ui/theme.dart';
import '../ui/tuile.dart';
import 'ambiance.dart';
import 'lumieres.dart';
import 'regarder.dart';
import 'reglages.dart';

/// Les trois onglets voulus par Marius pour la télé, repris ici.
enum Onglet {
  regarder('Regarder', Icons.play_arrow_rounded),
  ambiance('Ambiance', Icons.wb_twilight_rounded),
  reglages('Réglages', Icons.tune_rounded);

  const Onglet(this.nom, this.icone);
  final String nom;
  final IconData icone;
}

/// Écran d'accueil : barre d'onglets en haut, contenu de l'onglet dessous.
/// L'onglet change dès qu'il reçoit le focus, comme sur les interfaces TV.
class Accueil extends StatefulWidget {
  const Accueil({
    super.key,
    required this.systeme,
    this.anime = true,
    this.maison,
  });

  final Systeme systeme;

  /// Lampes de la maison ; créées sur [systeme] si absentes.
  final Maison? maison;

  /// Faux dans les tests : le fond reste immobile.
  final bool anime;

  @override
  State<Accueil> createState() => _AccueilState();
}

class _AccueilState extends State<Accueil> {
  Onglet _onglet = Onglet.regarder;
  List<Appli>? _applis;
  Teinte _teinte = teintes.first;
  Fond _fond = Fond.lucioles;
  final _icones = <String, Future<Uint8List?>>{};
  final _focusOnglets = {for (final o in Onglet.values) o: FocusNode()};
  final _focusContenu = FocusNode(skipTraversal: true);
  late final AppLifecycleListener _cycle;
  late final Maison _maison =
      widget.maison ?? Maison(stockage: StockageSysteme(widget.systeme));

  @override
  void initState() {
    super.initState();
    _charger();
    _lireTeinte();
    _maison.charger();
    // Au retour d'une appli : la liste a pu changer (installation, retrait).
    // La télécommande a pu envoyer de nouvelles lampes pendant ce temps.
    _cycle = AppLifecycleListener(
      onResume: () {
        _charger();
        _maison.charger();
      },
    );
  }

  @override
  void dispose() {
    _cycle.dispose();
    if (widget.maison == null) _maison.dispose();
    for (final f in _focusOnglets.values) {
      f.dispose();
    }
    _focusContenu.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    final applis = await widget.systeme.applis();
    if (mounted) setState(() => _applis = applis);
  }

  Future<void> _lireTeinte() async {
    final nom = await widget.systeme.lirePref('teinte');
    final fond = await widget.systeme.lirePref('fond');
    final t = teintes.where((t) => t.nom == nom).firstOrNull;
    if (!mounted) return;
    setState(() {
      if (t != null) _teinte = t;
      _fond = Fond.depuisNom(fond);
    });
  }

  void _choisirFond(Fond f) {
    setState(() => _fond = f);
    widget.systeme.ecrirePref('fond', f.name);
  }

  void _choisirTeinte(Teinte t) {
    setState(() => _teinte = t);
    widget.systeme.ecrirePref('teinte', t.nom);
  }

  /// Fiche Play Store : première cible qui s'ouvre.
  Future<void> _installer(Service s) async {
    for (final c in ciblesInstaller(s.aInstaller)) {
      if (await widget.systeme.ouvrir(c)) return;
    }
  }

  Future<Uint8List?> _icone(String paquet) =>
      _icones.putIfAbsent(paquet, () => widget.systeme.icone(paquet));

  /// Retour : du contenu vers son onglet, puis vers « Regarder ». Jamais de
  /// sortie : on est l'écran d'accueil.
  void _retour() {
    final ongletActif = _focusOnglets[_onglet]!;
    if (!ongletActif.hasFocus) {
      ongletActif.requestFocus();
    } else if (_onglet != Onglet.regarder) {
      _focusOnglets[Onglet.regarder]!.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (_, _) => _retour(),
      child: Shortcuts(
        shortcuts: const {
          // Clavier de développement ; la touche Retour de la télécommande
          // arrive par PopScope.
          SingleActivator(LogicalKeyboardKey.escape): _RetourIntent(),
        },
        child: Actions(
          actions: {
            _RetourIntent: CallbackAction<_RetourIntent>(
              onInvoke: (_) {
                _retour();
                return null;
              },
            ),
          },
          child: Scaffold(
            body: Stack(
              children: [
                Positioned.fill(
                  child: FondAnime(
                    couleur: _teinte.couleur,
                    intensite: _teinte.couleur == Colors.black ? 0 : 1,
                    type: _fond,
                    anime: widget.anime,
                  ),
                ),
                Padding(
                  padding: Veilleuse.margeSure,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _barre(),
                      const SizedBox(height: 28),
                      Expanded(child: _contenu()),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Bas depuis la barre : toujours la première tuile de l'onglet, pas celle
  /// qui se trouve géométriquement sous l'onglet.
  KeyEventResult _toucheBarre(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent || e.logicalKey != LogicalKeyboardKey.arrowDown) {
      return KeyEventResult.ignored;
    }
    final premiere = _focusContenu.traversalDescendants.firstOrNull;
    if (premiere == null) return KeyEventResult.ignored;
    premiere.requestFocus();
    return KeyEventResult.handled;
  }

  Widget _barre() {
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _toucheBarre,
      child: Row(
        children: [
          for (final o in Onglet.values) ...[
            Tuile(
              focusNode: _focusOnglets[o],
              libelle: o.nom,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              onFocus: (f) {
                if (f && _onglet != o) setState(() => _onglet = o);
              },
              onActive: () => setState(() => _onglet = o),
              child: _EtiquetteOnglet(onglet: o, actif: o == _onglet),
            ),
            const SizedBox(width: 12),
          ],
          const Spacer(),
          const _Horloge(),
        ],
      ),
    );
  }

  /// Haut depuis la première rangée : vers l'onglet actif. Dans un onglet
  /// qui défile (Ambiance), Flutter ne sort pas seul du défilement tant
  /// qu'il n'est pas tout en haut ; on l'y aide.
  KeyEventResult _toucheContenu(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent || e.logicalKey != LogicalKeyboardKey.arrowUp) {
      return KeyEventResult.ignored;
    }
    final actuel = FocusManager.instance.primaryFocus;
    if (actuel == null) return KeyEventResult.ignored;
    final avant = actuel.rect.top;
    final bouge = actuel.focusInDirection(TraversalDirection.up);
    final nouveau = FocusManager.instance.primaryFocus;
    if (!bouge || (nouveau == actuel && actuel.rect.top >= avant)) {
      _focusOnglets[_onglet]!.requestFocus();
    }
    return KeyEventResult.handled;
  }

  Widget _contenu() {
    return Focus(
      focusNode: _focusContenu,
      canRequestFocus: false,
      onKeyEvent: _toucheContenu,
      child: FocusTraversalGroup(
        child: switch (_onglet) {
          Onglet.regarder => Regarder(
            applis: _applis,
            icone: _icone,
            lancer: widget.systeme.lancer,
            installer: _installer,
          ),
          Onglet.ambiance => Ambiance(
            teinte: _teinte,
            choisir: _choisirTeinte,
            fond: _fond,
            choisirFond: _choisirFond,
            lumieres: SectionLumieres(maison: _maison),
          ),
          Onglet.reglages => Reglages(systeme: widget.systeme),
        },
      ),
    );
  }
}

/// Nom d'un onglet ; l'onglet ouvert est souligné d'ambre, les autres en
/// retrait.
class _EtiquetteOnglet extends StatelessWidget {
  const _EtiquetteOnglet({required this.onglet, required this.actif});

  final Onglet onglet;
  final bool actif;

  @override
  Widget build(BuildContext context) {
    final couleur = actif ? Veilleuse.lin : Veilleuse.brume;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(onglet.icone, size: 22, color: couleur),
            const SizedBox(width: 8),
            Text(
              onglet.nom,
              style: Theme.of(context).textTheme.titleMedium!
                  .copyWith(color: couleur),
            ),
          ],
        ),
        const SizedBox(height: 6),
        AnimatedContainer(
          duration: Veilleuse.dureeFocus,
          height: 3,
          width: actif ? 28 : 0,
          decoration: BoxDecoration(
            color: Veilleuse.ambre,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ],
    );
  }
}

class _RetourIntent extends Intent {
  const _RetourIntent();
}

/// Heure en haut à droite, mise à jour à la minute.
class _Horloge extends StatefulWidget {
  const _Horloge();

  @override
  State<_Horloge> createState() => _HorlogeState();
}

class _HorlogeState extends State<_Horloge> {
  Timer? _minuteur;
  DateTime _maintenant = DateTime.now();

  @override
  void initState() {
    super.initState();
    _caler();
  }

  void _caler() {
    final prochaine = 60 - _maintenant.second;
    _minuteur = Timer(Duration(seconds: prochaine), () {
      if (!mounted) return;
      setState(() => _maintenant = DateTime.now());
      _caler();
    });
  }

  @override
  void dispose() {
    _minuteur?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final h = _maintenant.hour.toString().padLeft(2, '0');
    final m = _maintenant.minute.toString().padLeft(2, '0');
    return Text(
      '$h:$m',
      style: Theme.of(context).textTheme.titleLarge?.copyWith(
        fontFamily: Veilleuse.policeEtroite,
        fontWeight: FontWeight.w800,
      ),
    );
  }
}
