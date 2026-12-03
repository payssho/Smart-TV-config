import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Fond animé de l'écran d'accueil, repris de l'interface télé
/// (`ui/lib/ui/fond.dart`) en version allégée pour 1 Go de RAM.
enum Fond {
  lucioles('Lucioles'),
  braises('Braises'),
  calme('Nuit calme');

  const Fond(this.nom);
  final String nom;

  static Fond depuisNom(String? nom) =>
      values.where((f) => f.name == nom).firstOrNull ?? lucioles;
}

/// La pièce dans la pénombre : une lueur de la couleur d'ambiance, et selon
/// le choix des lucioles, des braises ou rien.
///
/// Économe : peu de particules, une boucle de deux minutes sans couture,
/// arrêt complet quand le lanceur n'est plus à l'écran (une appli de vidéo
/// est devant) ou quand [anime] est faux (tests, animations réduites).
class FondAnime extends StatefulWidget {
  const FondAnime({
    super.key,
    required this.couleur,
    required this.type,
    this.intensite = 1,
    this.anime = true,
  });

  final Color couleur;
  final Fond type;

  /// De 0 (halo éteint) à 1.
  final double intensite;
  final bool anime;

  @override
  State<FondAnime> createState() => _FondAnimeState();
}

class _FondAnimeState extends State<FondAnime>
    with SingleTickerProviderStateMixin {
  late final AnimationController _temps = AnimationController(
    vsync: this,
    duration: const Duration(minutes: 2),
    value: 0.3,
  );
  late final AppLifecycleListener _cycle;
  bool _visible = true;

  @override
  void initState() {
    super.initState();
    _cycle = AppLifecycleListener(
      onStateChange: (etat) {
        _visible = etat == AppLifecycleState.resumed;
        _caler();
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _caler();
  }

  @override
  void didUpdateWidget(FondAnime ancien) {
    super.didUpdateWidget(ancien);
    _caler();
  }

  /// Tourne seulement si c'est utile : visible, animé, et un fond qui bouge.
  void _caler() {
    final reduit = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final tourne =
        _visible && widget.anime && !reduit && widget.type != Fond.calme;
    if (tourne && !_temps.isAnimating) {
      _temps.repeat();
    } else if (!tourne && _temps.isAnimating) {
      _temps.stop();
    }
  }

  @override
  void dispose() {
    _cycle.dispose();
    _temps.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: PeintreFond(
          couleur: widget.couleur,
          intensite: widget.intensite,
          temps: _temps,
          type: widget.type,
        ),
        size: Size.infinite,
      ),
    );
  }
}

/// Peintre du fond, exposé pour les tests.
class PeintreFond extends CustomPainter {
  PeintreFond({
    required this.couleur,
    required this.intensite,
    required this.temps,
    required this.type,
  }) : super(repaint: temps);

  final Color couleur;
  final double intensite;
  final Animation<double> temps;
  final Fond type;

  static const _tour = 2 * math.pi;
  static const _luciole = Color(0xFFE6F08A);

  /// Peu de particules : 1 Go de RAM, et un fond qui reste en retrait.
  static final List<_Particule> _lucioles = _semer(7, 9);
  static final List<_Particule> _braises = _semer(11, 14);

  static List<_Particule> _semer(int graine, int nombre) {
    final h = math.Random(graine);
    return List.generate(nombre, (_) {
      return _Particule(
        x: h.nextDouble(),
        y: h.nextDouble(),
        profondeur: h.nextDouble(),
        // Nombres entiers de cycles par boucle : aucune saute à la reprise.
        cyclesX: 1 + h.nextInt(3),
        cyclesY: 1 + h.nextInt(3),
        cyclesLueur: 3 + h.nextInt(6),
        phase: h.nextDouble() * _tour,
        ampX: 0.02 + h.nextDouble() * 0.06,
        ampY: 0.015 + h.nextDouble() * 0.04,
      );
    });
  }

  @override
  void paint(Canvas canvas, Size taille) {
    final t = temps.value;
    final ecran = Offset.zero & taille;
    canvas.drawRect(
      ecran,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0C0F18), Veilleuse.nuit, Color(0xFF121726)],
        ).createShader(ecran),
    );
    if (intensite > 0) _lueur(canvas, taille, t);
    switch (type) {
      case Fond.lucioles:
        _dessinerLucioles(canvas, taille, t);
      case Fond.braises:
        _dessinerBraises(canvas, taille, t);
      case Fond.calme:
        break;
    }
  }

  /// Une lueur basse et large, sous l'horizon, qui respire très lentement :
  /// elle teinte la pièce sans tache derrière les tuiles du haut.
  void _lueur(Canvas canvas, Size taille, double t) {
    final souffle = 0.5 + 0.5 * math.sin(t * _tour * 4);
    final rayon = taille.longestSide * (0.75 + 0.03 * souffle);
    final centre = Offset(taille.width * 0.5, taille.height * 1.35);
    final a = (0.16 + 0.03 * souffle) * intensite;
    canvas.drawRect(
      Offset.zero & taille,
      Paint()
        ..shader = RadialGradient(
          colors: [
            couleur.withValues(alpha: a),
            couleur.withValues(alpha: a * 0.3),
            couleur.withValues(alpha: 0),
          ],
          stops: const [0, 0.45, 1],
        ).createShader(Rect.fromCircle(center: centre, radius: rayon)),
    );
  }

  void _dessinerLucioles(Canvas canvas, Size taille, double t) {
    final teinte = Color.lerp(_luciole, couleur, 0.25)!;
    final pinceau = Paint();
    for (final p in _lucioles) {
      final x =
          p.x +
          p.ampX * math.sin(t * _tour * p.cyclesX + p.phase) +
          p.ampX * 0.4 * math.sin(t * _tour * p.cyclesY * 2 + p.phase * 1.7);
      final y =
          0.35 +
          p.y * 0.6 +
          p.ampY * math.sin(t * _tour * p.cyclesY + p.phase * 0.6) +
          p.ampY * 0.5 * math.cos(t * _tour * p.cyclesX * 3 + p.phase);
      final onde = math.max(0.0, math.sin(t * _tour * p.cyclesLueur + p.phase));
      final lueur = 0.22 + 0.78 * math.pow(onde, 3).toDouble();
      final proche = 0.55 + 0.45 * p.profondeur;
      final c = Offset(x * taille.width, y * taille.height);
      final rayon = (8 + 16 * proche) * (0.6 + 0.4 * lueur);
      pinceau.shader = RadialGradient(
        colors: [
          teinte.withValues(alpha: 0.6 * lueur * proche),
          teinte.withValues(alpha: 0.2 * lueur * proche),
          teinte.withValues(alpha: 0),
        ],
        stops: const [0, 0.35, 1],
      ).createShader(Rect.fromCircle(center: c, radius: rayon));
      canvas.drawCircle(c, rayon, pinceau);
      pinceau.shader = null;
      pinceau.color = Color.lerp(
        teinte,
        Colors.white,
        0.6,
      )!.withValues(alpha: (0.25 + 0.75 * lueur) * proche);
      canvas.drawCircle(c, 1.5 + 1.5 * proche, pinceau);
    }
  }

  void _dessinerBraises(Canvas canvas, Size taille, double t) {
    const braise = Color(0xFFFF8A3D);
    final ecran = Offset.zero & taille;
    final vacille =
        0.75 +
        0.12 * math.sin(t * _tour * 37) +
        0.08 * math.sin(t * _tour * 61 + 1);
    canvas.drawRect(
      ecran,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, 1.25),
          radius: 0.9,
          colors: [
            braise.withValues(alpha: 0.3 * vacille),
            braise.withValues(alpha: 0),
          ],
        ).createShader(ecran),
    );
    final pinceau = Paint();
    for (final p in _braises) {
      final montee = (p.y + t * p.cyclesY * 2) % 1.0;
      final y = 1.02 - montee * 0.9;
      final x = p.x + p.ampX * math.sin(t * _tour * p.cyclesX * 4 + p.phase);
      final vie = math.sin(montee * math.pi);
      final scintille =
          0.6 + 0.4 * math.sin(t * _tour * p.cyclesLueur * 6 + p.phase);
      pinceau.color = Color.lerp(
        braise,
        const Color(0xFFFFD27A),
        p.profondeur,
      )!.withValues(alpha: 0.8 * vie * scintille);
      canvas.drawCircle(
        Offset(x * taille.width, y * taille.height),
        1 + 1.6 * p.profondeur,
        pinceau,
      );
    }
  }

  @override
  bool shouldRepaint(PeintreFond ancien) =>
      ancien.couleur != couleur ||
      ancien.intensite != intensite ||
      ancien.type != type ||
      ancien.temps != temps;
}

class _Particule {
  const _Particule({
    required this.x,
    required this.y,
    required this.profondeur,
    required this.cyclesX,
    required this.cyclesY,
    required this.cyclesLueur,
    required this.phase,
    required this.ampX,
    required this.ampY,
  });

  final double x, y, profondeur, phase, ampX, ampY;
  final int cyclesX, cyclesY, cyclesLueur;
}
